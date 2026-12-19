import {
  CATEGORY_META_LIST,
  CategoryMeta,
  clampWarmthValue,
  ClothingCategory,
  ClothingColor,
  ClothingItem,
  COLOR_META_LIST,
  ColorMeta,
  formatWarmth,
  getCategoryMeta,
  getSubTypePresetsForCategory,
  getWarmthLevelInfo,
  LaundryStatus,
  MATERIAL_PRESETS,
  SEASON_META_LIST,
  SeasonMeta,
  SeasonTag,
  SubTypePreset,
  WarmthLevelInfo
} from '../model/ClothingModels';
import { promptAction } from '@kit.ArkUI';
import { ImageStorageService } from '../service/ImageStorageService';
import { CutoutOutcome, CutoutService } from '../service/CutoutService';

interface WarmthQuickChip {
  label: string;
  value: number;
}

const WARMTH_QUICK_CHIPS: WarmthQuickChip[] = [
  { label: '轻薄 1.5', value: 1.5 },
  { label: '适中 4.0', value: 4.0 },
  { label: '锁温 7.0', value: 7.0 },
  { label: '极寒 12.0', value: 12.0 }
];

/**
 * 衣物入库与编辑表单组件：
 * - 上传/拍摄衣物后自动离线抠出衣物主体（透明背景 PNG）存入本地沙箱，支持一键切换原图或调节容差重抠
 * - 支持按品类快速套用保暖值预设，也支持 0.5 步进滑块与微调按钮精确设置保温度数值
 */
@Component
export struct AddEditClothingSheet {
  @Prop editItem: ClothingItem | null = null;
  @Prop initialCategory: ClothingCategory = ClothingCategory.TOP;
  @Prop @Watch('syncFormState') sessionId: number = 0;
  onSave: (item: ClothingItem) => void = () => {};
  onDelete: (itemId: string) => void = () => {};
  onCancel: () => void = () => {};

  @State itemName: string = '';
  @State category: ClothingCategory = ClothingCategory.TOP;
  @State subType: string = '';
  @State warmthValue: number = 3.5;
  @State color: ClothingColor = ClothingColor.WHITE;
  @State season: SeasonTag = SeasonTag.ALL;
  @State material: string = '纯棉';
  @State isWindproof: boolean = false;
  @State isWaterproof: boolean = false;
  @State imagePath: string = '';
  @State rawImagePath: string = '';
  @State cutoutImagePath: string = '';
  @State isCutout: boolean = false;
  @State cutoutTolerance: number = 36;
  @State cutoutStatusTip: string = '';
  @State brand: string = '';
  @State notes: string = '';
  @State laundryStatus: LaundryStatus = LaundryStatus.CLEAN;
  @State isFavorite: boolean = false;
  @State isPickingPhoto: boolean = false;
  @State errorTip: string = '';

  aboutToAppear(): void {
    this.syncFormState();
  }

  syncFormState(): void {
    this.errorTip = '';
    this.cutoutStatusTip = '';
    this.cutoutTolerance = 36;
    if (this.editItem !== null) {
      this.itemName = this.editItem.name;
      this.category = this.editItem.category;
      this.subType = this.editItem.subType;
      this.warmthValue = clampWarmthValue(this.editItem.warmthValue);
      this.color = this.editItem.color;
      this.season = this.editItem.season;
      this.material = this.editItem.material;
      this.isWindproof = this.editItem.isWindproof;
      this.isWaterproof = this.editItem.isWaterproof;
      this.imagePath = this.editItem.imagePath;
      this.rawImagePath = this.editItem.rawImagePath.length > 0
        ? this.editItem.rawImagePath
        : (this.editItem.isCutout ? '' : this.editItem.imagePath);
      this.cutoutImagePath = this.editItem.isCutout ? this.editItem.imagePath : '';
      this.isCutout = this.editItem.isCutout;
      this.brand = this.editItem.brand;
      this.notes = this.editItem.notes;
      this.laundryStatus = this.editItem.laundryStatus;
      this.isFavorite = this.editItem.isFavorite;
    } else {
      this.itemName = '';
      this.category = this.initialCategory;
      this.subType = '';
      const meta: CategoryMeta = getCategoryMeta(this.initialCategory);
      this.warmthValue = meta.defaultWarmth;
      this.color = ClothingColor.WHITE;
      this.season = SeasonTag.ALL;
      this.material = '纯棉';
      this.isWindproof = false;
      this.isWaterproof = false;
      this.imagePath = '';
      this.rawImagePath = '';
      this.cutoutImagePath = '';
      this.isCutout = false;
      this.brand = '';
      this.notes = '';
      this.laundryStatus = LaundryStatus.CLEAN;
      this.isFavorite = false;
    }
  }

  private cleanupSessionTempPath(candidatePath: string): void {
    if (candidatePath.length === 0) {
      return;
    }
    if (this.editItem !== null && (candidatePath === this.editItem.imagePath || candidatePath === this.editItem.rawImagePath)) {
      return;
    }
    ImageStorageService.getInstance().deleteClothingImage(candidatePath);
  }

  private async handlePickImage(): Promise<void> {
    if (this.isPickingPhoto) {
      return;
    }
    this.isPickingPhoto = true;
    this.cutoutStatusTip = '正在导入照片并自动离线抠出衣物主体...';
    const outcome: CutoutOutcome = await CutoutService.getInstance().pickAndCutoutGarment(this.cutoutTolerance);
    this.isPickingPhoto = false;
    if (outcome.rawPath.length === 0) {
      this.cutoutStatusTip = '';
      return;
    }
    const prevRaw: string = this.rawImagePath;
    const prevCutout: string = this.cutoutImagePath;
    this.rawImagePath = outcome.rawPath;
    if (outcome.success && outcome.outputPath.length > 0) {
      this.cutoutImagePath = outcome.outputPath;
      this.imagePath = outcome.outputPath;
      this.isCutout = true;
    } else {
      this.cutoutImagePath = '';
      this.imagePath = outcome.rawPath;
      this.isCutout = false;
    }
    if (prevRaw !== this.rawImagePath && prevRaw !== this.cutoutImagePath) {
      this.cleanupSessionTempPath(prevRaw);
    }
    if (prevCutout !== this.rawImagePath && prevCutout !== this.cutoutImagePath) {
      this.cleanupSessionTempPath(prevCutout);
    }
    this.cutoutStatusTip = outcome.message;
  }

  private async handleReCutout(forceLocal: boolean): Promise<void> {
    if (this.isPickingPhoto) {
      return;
    }
    const sourceRaw: string = this.rawImagePath.length > 0 ? this.rawImagePath : this.imagePath;
    if (sourceRaw.length === 0) {
      return;
    }
    this.isPickingPhoto = true;
    this.cutoutStatusTip = forceLocal
      ? `正在按容差 ${this.cutoutTolerance} 重新去背景抠图...`
      : '正在端侧离线重新自动抠图...';
    const outcome: CutoutOutcome = await CutoutService.getInstance().extractGarmentCutout(
      sourceRaw,
      this.cutoutTolerance,
      forceLocal
    );
    this.isPickingPhoto = false;
    if (outcome.success && outcome.outputPath.length > 0) {
      const prevCutout: string = this.cutoutImagePath;
      this.rawImagePath = sourceRaw;
      this.cutoutImagePath = outcome.outputPath;
      this.imagePath = outcome.outputPath;
      this.isCutout = true;
      if (prevCutout !== this.cutoutImagePath && prevCutout !== this.rawImagePath) {
        this.cleanupSessionTempPath(prevCutout);
      }
    }
    this.cutoutStatusTip = outcome.message;
  }

  private switchCutoutMode(useCutout: boolean): void {
    if (useCutout && this.cutoutImagePath.length > 0) {
      this.imagePath = this.cutoutImagePath;
      this.isCutout = true;
    } else if (!useCutout && this.rawImagePath.length > 0) {
      this.imagePath = this.rawImagePath;
      this.isCutout = false;
    }
  }

  private adjustTolerance(delta: number): void {
    this.cutoutTolerance = Math.round(Math.max(16, Math.min(72, this.cutoutTolerance + delta)));
  }

  private applySubTypePreset(preset: SubTypePreset): void {
    this.subType = preset.name;
    this.warmthValue = clampWarmthValue(preset.defaultWarmth);
    this.material = preset.defaultMaterial;
    this.isWindproof = preset.defaultWindproof;
    this.isWaterproof = preset.defaultWaterproof;
    this.season = preset.defaultSeason;
    if (this.itemName.trim().length === 0) {
      this.itemName = preset.name;
    }
  }

  private adjustWarmth(delta: number): void {
    this.warmthValue = clampWarmthValue(this.warmthValue + delta);
  }

  private async confirmDeleteItem(): Promise<void> {
    if (this.editItem === null) {
      return;
    }
    const targetId: string = this.editItem.id;
    const targetName: string = this.editItem.name;
    try {
      const res: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: '确认删除衣物',
        message: `确定要将「${targetName}」从离线衣柜中永久删除吗？相关抠图文件也将一并清理。`,
        buttons: [
          { text: '取消', color: '#6E6A63' },
          { text: '确认删除', color: '#C4473A' }
        ]
      });
      if (res.index === 1) {
        this.onDelete(targetId);
      }
    } catch (_err) {
      // 用户点空白关闭或预览环境不支持弹窗时不误删
    }
  }

  private handleSave(): void {
    const trimmedName: string = this.itemName.trim();
    if (trimmedName.length === 0) {
      this.errorTip = '请填写衣物名称（例如：卡其色防风风衣）';
      return;
    }
    this.errorTip = '';
    const now: number = Date.now();
    const item = new ClothingItem();
    item.id = this.editItem !== null ? this.editItem.id : `item_${now}_${Math.floor(Math.random() * 10000)}`;
    item.name = trimmedName;
    item.category = this.category;
    item.subType = this.subType.length > 0 ? this.subType : getCategoryMeta(this.category).label;
    item.warmthValue = clampWarmthValue(this.warmthValue);
    item.color = this.color;
    item.season = this.season;
    item.material = this.material;
    item.isWindproof = this.isWindproof;
    item.isWaterproof = this.isWaterproof;
    item.imagePath = this.imagePath;
    item.rawImagePath = this.rawImagePath;
    item.isCutout = this.isCutout && this.imagePath.length > 0;
    item.brand = this.brand.trim();
    item.notes = this.notes.trim();
    item.laundryStatus = this.laundryStatus;
    item.isFavorite = this.isFavorite;
    item.wearCount = this.editItem !== null ? this.editItem.wearCount : 0;
    item.lastWornAt = this.editItem !== null ? this.editItem.lastWornAt : 0;
    item.createdAt = this.editItem !== null ? this.editItem.createdAt : now;
    item.updatedAt = now;
    this.onSave(item);
  }

  private getResolvedImageUri(): string {
    if (this.imagePath.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(this.imagePath);
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Button('取消')
          .fontSize(14)
          .fontColor('#6E6A63')
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onCancel())

        Text(this.editItem !== null ? '编辑衣物详情' : '新衣物入库')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)

        Button(this.editItem !== null ? '保存修改' : '保存入库')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(18)
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick(() => this.handleSave())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 12, bottom: 10 })
      .border({ width: { bottom: 0.5 }, color: '#ECE8E1' })

      Scroll() {
        Column({ space: 16 }) {
          if (this.errorTip.length > 0) {
            Text(this.errorTip)
              .fontSize(13)
              .fontColor('#C4473A')
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor('#FDECEB')
              .borderRadius(10)
          }

          // 1. 照片采集与自动离线抠图卡片
          Column({ space: 10 }) {
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.TopStart }) {
                if (this.getResolvedImageUri().length > 0) {
                  Column() {
                    Image(this.getResolvedImageUri())
                      .width('100%')
                      .height('100%')
                      .objectFit(this.isCutout ? ImageFit.Contain : ImageFit.Cover)
                      .borderRadius(12)
                  }
                  .width(102)
                  .height(102)
                  .padding(this.isCutout ? 6 : 0)
                  .borderRadius(14)
                  .linearGradient({
                    direction: GradientDirection.Bottom,
                    colors: [['#FDFBF7', 0.0], ['#EFE9DF', 1.0]]
                  })
                  .border({ width: 1, color: '#E6DFD3' })
                } else {
                  Column({ space: 4 }) {
                    Text(getCategoryMeta(this.category).iconText)
                      .fontSize(32)
                    Text('上传并自动抠图')
                      .fontSize(10)
                      .fontColor('#8A847B')
                  }
                  .width(102)
                  .height(102)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor('#F3EFE7')
                  .borderRadius(14)
                  .border({ width: 1, color: '#E6DFD3' })
                }

                if (this.isCutout && this.getResolvedImageUri().length > 0) {
                  Text('✨ 抠图')
                    .fontSize(9)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#2B7A67')
                    .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                    .backgroundColor('#E6F5F0EE')
                    .borderRadius(7)
                    .margin({ top: 5, left: 5 })
                }
              }
              .onClick(() => {
                this.handlePickImage();
              })

              Column({ space: 7 }) {
                Text('衣物照片 · 自动离线抠图')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#1F1D1A')
                Text('上传后自动识别衣物主体并抠除背景，以透明 PNG 存入离线衣柜，试衣搭配更逼真')
                  .fontSize(11)
                  .fontColor('#7D7870')
                  .lineHeight(16)
                Row({ space: 8 }) {
                  Button(this.isPickingPhoto ? '自动抠图中...' : '📷 拍照 / 选图', { type: ButtonType.Normal })
                    .layoutWeight(1)
                    .fontSize(12)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#2F2C28')
                    .borderRadius(11)
                    .height(34)
                    .padding({ left: 8, right: 8 })
                    .enabled(!this.isPickingPhoto)
                    .onClick(() => {
                      this.handlePickImage();
                    })
                  if (this.imagePath.length > 0) {
                    Button('清除', { type: ButtonType.Normal })
                      .fontSize(12)
                      .fontColor('#6E6A63')
                      .backgroundColor('#EFECE6')
                      .borderRadius(11)
                      .height(34)
                      .padding({ left: 10, right: 10 })
                      .enabled(!this.isPickingPhoto)
                      .onClick(() => {
                        this.imagePath = '';
                        this.rawImagePath = '';
                        this.cutoutImagePath = '';
                        this.isCutout = false;
                        this.cutoutStatusTip = '';
                      })
                  }
                }
                .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            if (this.cutoutStatusTip.length > 0) {
              Text(this.cutoutStatusTip)
                .fontSize(11)
                .fontColor(this.isPickingPhoto ? '#C86D51' : '#2B7A67')
                .width('100%')
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.isPickingPhoto ? '#FCECE7' : '#EBF6F2')
                .borderRadius(9)
            }

            // 抠图/原图切换与容差微调控制栏
            if (this.imagePath.length > 0 || this.rawImagePath.length > 0) {
              Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                if (this.cutoutImagePath.length > 0) {
                  Text('✨ 透明抠图')
                    .fontSize(11)
                    .fontWeight(this.isCutout ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.isCutout ? '#FFFFFF' : '#4E4A44')
                    .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                    .margin({ right: 6, bottom: 6 })
                    .backgroundColor(this.isCutout ? '#2B7A67' : '#F4F1EA')
                    .borderRadius(10)
                    .onClick(() => this.switchCutoutMode(true))
                }
                if (this.rawImagePath.length > 0) {
                  Text('📷 保留原图')
                    .fontSize(11)
                    .fontWeight(!this.isCutout ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(!this.isCutout ? '#FFFFFF' : '#4E4A44')
                    .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                    .margin({ right: 6, bottom: 6 })
                    .backgroundColor(!this.isCutout ? '#2F2C28' : '#F4F1EA')
                    .borderRadius(10)
                    .onClick(() => this.switchCutoutMode(false))
                }
                Text('✨ AI 重抠')
                  .fontSize(11)
                  .fontColor('#C86D51')
                  .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                  .margin({ right: 6, bottom: 6 })
                  .backgroundColor('#FCECE7')
                  .borderRadius(10)
                  .opacity(this.isPickingPhoto ? 0.45 : 1.0)
                  .onClick(() => {
                    this.handleReCutout(false);
                  })

                Row({ space: 4 }) {
                  Text('去纯底')
                    .fontSize(10)
                    .fontColor('#7D7870')
                  Text('－')
                    .fontSize(11)
                    .fontColor('#3D3A35')
                    .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                    .backgroundColor('#EFECE6')
                    .borderRadius(6)
                    .onClick(() => this.adjustTolerance(-6))
                  Text(`${this.cutoutTolerance}`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#3D3A35')
                  Text('＋')
                    .fontSize(11)
                    .fontColor('#3D3A35')
                    .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                    .backgroundColor('#EFECE6')
                    .borderRadius(6)
                    .onClick(() => this.adjustTolerance(6))
                  Text('应用')
                    .fontSize(10)
                    .fontColor('#2B7A67')
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .backgroundColor('#E6F5F0')
                    .borderRadius(6)
                    .opacity(this.isPickingPhoto ? 0.45 : 1.0)
                    .onClick(() => {
                      this.handleReCutout(true);
                    })
                }
                .margin({ bottom: 6 })
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 2. 基础信息：名称 + 分类 + 款式快选
          Column({ space: 12 }) {
            Text('衣物名称 *')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')
            TextInput({ text: this.itemName, placeholder: '例如：燕麦色双面羊毛呢大衣' })
              .height(42)
              .fontSize(14)
              .backgroundColor('#F7F5F0')
              .borderRadius(10)
              .onChange((val: string) => {
                this.itemName = val;
              })

            Text('选择衣物分类（对应搭配台选择器）')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')
              .margin({ top: 4 })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(CATEGORY_META_LIST, (meta: CategoryMeta) => {
                Row({ space: 4 }) {
                  Text(meta.iconText).fontSize(13)
                  Text(meta.label)
                    .fontSize(13)
                    .fontColor(this.category === meta.category ? '#FFFFFF' : '#3D3A35')
                    .fontWeight(this.category === meta.category ? FontWeight.Medium : FontWeight.Normal)
                }
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.category === meta.category ? '#C86D51' : '#F4F1EA')
                .borderRadius(18)
                .onClick(() => {
                  if (this.category !== meta.category) {
                    this.category = meta.category;
                    this.subType = '';
                    if (this.editItem === null) {
                      this.warmthValue = meta.defaultWarmth;
                    }
                  }
                })
              }, (meta: CategoryMeta) => meta.category)
            }
            .width('100%')

            Text('款式快捷模板（点击自动估算初始保温度）')
              .fontSize(12)
              .fontColor('#7D7870')
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(getSubTypePresetsForCategory(this.category), (preset: SubTypePreset) => {
                Row({ space: 4 }) {
                  Text(preset.name)
                    .fontSize(12)
                    .fontColor(this.subType === preset.name ? '#C86D51' : '#4E4A44')
                  Text(`${formatWarmth(preset.defaultWarmth)}`)
                    .fontSize(11)
                    .fontColor('#8C867D')
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.subType === preset.name ? '#FCECE7' : '#F7F5F0')
                .border({
                  width: 1,
                  color: this.subType === preset.name ? '#C86D51' : '#ECE7DF'
                })
                .borderRadius(12)
                .onClick(() => {
                  this.applySubTypePreset(preset);
                })
              }, (preset: SubTypePreset) => `${preset.category}_${preset.name}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 3. 保温度数值设定核心卡片
          Column({ space: 10 }) {
            Row() {
              Column({ space: 2 }) {
                Text('保温度数值（核心推荐依据）')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1F1D1A')
                Text(this.getWarmthInfo().desc)
                  .fontSize(11)
                  .fontColor('#7D7870')
                  .lineHeight(16)
              }
              .layoutWeight(1)
              .margin({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Row({ space: 4 }) {
                Text('🔥')
                  .fontSize(16)
                Text(formatWarmth(this.warmthValue))
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.getWarmthInfo().badgeColor)
              }
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(this.getWarmthInfo().badgeBg)
              .borderRadius(12)
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)

            Row({ space: 8 }) {
              Button('-0.5', { type: ButtonType.Normal })
                .fontSize(12)
                .fontColor('#3D3A35')
                .backgroundColor('#F2EFE9')
                .borderRadius(10)
                .height(34)
                .padding({ left: 10, right: 10 })
                .onClick(() => this.adjustWarmth(-0.5))

              Slider({
                value: this.warmthValue,
                min: 0.5,
                max: 15.0,
                step: 0.5,
                style: SliderStyle.OutSet
              })
                .layoutWeight(1)
                .selectedColor('#C86D51')
                .trackColor('#EAE5DC')
                .blockColor('#FFFFFF')
                .onChange((val: number) => {
                  this.warmthValue = clampWarmthValue(val);
                })

              Button('+0.5', { type: ButtonType.Normal })
                .fontSize(12)
                .fontColor('#3D3A35')
                .backgroundColor('#F2EFE9')
                .borderRadius(10)
                .height(34)
                .padding({ left: 10, right: 10 })
                .onClick(() => this.adjustWarmth(0.5))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 6 }) {
              Text(`档位：${this.getWarmthInfo().label}`)
                .fontSize(11)
                .fontColor(this.getWarmthInfo().badgeColor)
                .fontWeight(FontWeight.Medium)
              Text(`· 单件约抵御 ${(this.warmthValue * 1.15).toFixed(1)}°C 降温`)
                .fontSize(11)
                .fontColor('#7D7870')
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
              ForEach(WARMTH_QUICK_CHIPS, (chip: WarmthQuickChip) => {
                Text(chip.label)
                  .fontSize(11)
                  .fontColor(Math.abs(this.warmthValue - chip.value) < 0.1 ? '#FFFFFF' : '#57534C')
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .margin({ bottom: 6 })
                  .backgroundColor(Math.abs(this.warmthValue - chip.value) < 0.1 ? '#2F2C28' : '#F4F1EA')
                  .borderRadius(12)
                  .onClick(() => {
                    this.warmthValue = chip.value;
                  })
              }, (chip: WarmthQuickChip) => chip.label)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .border({ width: 1, color: '#F0E4DC' })

          // 4. 色彩与季节面料
          Column({ space: 12 }) {
            Text('主色系（用于色彩和谐度评分）')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(COLOR_META_LIST, (cm: ColorMeta) => {
                Row({ space: 5 }) {
                  Row()
                    .width(14)
                    .height(14)
                    .borderRadius(7)
                    .backgroundColor(cm.hex)
                    .border({ width: 1, color: '#00000026' })
                  Text(cm.label)
                    .fontSize(12)
                    .fontColor(this.color === cm.color ? '#C86D51' : '#4E4A44')
                    .fontWeight(this.color === cm.color ? FontWeight.Medium : FontWeight.Normal)
                }
                .padding({ left: 9, right: 10, top: 6, bottom: 6 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.color === cm.color ? '#FCECE7' : '#F7F5F0')
                .border({ width: 1, color: this.color === cm.color ? '#C86D51' : '#ECE7DF' })
                .borderRadius(14)
                .onClick(() => {
                  this.color = cm.color;
                })
              }, (cm: ColorMeta) => `${cm.color}_${this.color === cm.color ? 1 : 0}`)
            }
            .width('100%')

            Text('适用季节')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(SEASON_META_LIST, (sm: SeasonMeta) => {
                Text(sm.label)
                  .fontSize(12)
                  .fontColor(this.season === sm.season ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .margin({ right: 8, bottom: 8 })
                  .backgroundColor(this.season === sm.season ? '#C86D51' : '#F4F1EA')
                  .borderRadius(14)
                  .onClick(() => {
                    this.season = sm.season;
                  })
              }, (sm: SeasonMeta) => sm.season)
            }
            .width('100%')

            Text('主要面料')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(MATERIAL_PRESETS, (mat: string) => {
                Text(mat)
                  .fontSize(12)
                  .fontColor(this.material === mat ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .margin({ right: 8, bottom: 8 })
                  .backgroundColor(this.material === mat ? '#4A6B62' : '#F4F1EA')
                  .borderRadius(12)
                  .onClick(() => {
                    this.material = mat;
                  })
              }, (mat: string) => mat)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 5. 防护特性与衣物状态
          Column({ space: 10 }) {
            Row() {
              Column({ space: 2 }) {
                Text('防风特性')
                  .fontSize(14)
                  .fontColor('#1F1D1A')
                Text('大风天气优先推荐防风单品')
                  .fontSize(11)
                  .fontColor('#8A847B')
              }
              .layoutWeight(1)
              .margin({ right: 10 })
              .alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.isWindproof })
                .selectedColor('#C86D51')
                .onChange((isOn: boolean) => {
                  this.isWindproof = isOn;
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)

            Divider().color('#F2EEE7')

            Row() {
              Column({ space: 2 }) {
                Text('防雨 / 防泼水')
                  .fontSize(14)
                  .fontColor('#1F1D1A')
                Text('雨雪天气优先推荐防雨外套与鞋履')
                  .fontSize(11)
                  .fontColor('#8A847B')
              }
              .layoutWeight(1)
              .margin({ right: 10 })
              .alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.isWaterproof })
                .selectedColor('#C86D51')
                .onChange((isOn: boolean) => {
                  this.isWaterproof = isOn;
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)

            Divider().color('#F2EEE7')

            Row() {
              Column({ space: 2 }) {
                Text('加入常穿收藏')
                  .fontSize(14)
                  .fontColor('#1F1D1A')
                Text('推荐算法会适度提升收藏单品权重')
                  .fontSize(11)
                  .fontColor('#8A847B')
              }
              .layoutWeight(1)
              .margin({ right: 10 })
              .alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.isFavorite })
                .selectedColor('#C86D51')
                .onChange((isOn: boolean) => {
                  this.isFavorite = isOn;
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)

            Divider().color('#F2EEE7')

            Row() {
              Text('洗护状态')
                .fontSize(14)
                .fontColor('#1F1D1A')
                .margin({ right: 8 })
              Row({ space: 8 }) {
                Text('✓ 可穿')
                  .fontSize(12)
                  .fontColor(this.laundryStatus === LaundryStatus.CLEAN ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.laundryStatus === LaundryStatus.CLEAN ? '#2B7A67' : '#F2EFE9')
                  .borderRadius(12)
                  .onClick(() => {
                    this.laundryStatus = LaundryStatus.CLEAN;
                  })
                Text('待洗（暂跳过）')
                  .fontSize(12)
                  .fontColor(this.laundryStatus === LaundryStatus.WASHING ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.laundryStatus === LaundryStatus.WASHING ? '#B87224' : '#F2EFE9')
                  .borderRadius(12)
                  .onClick(() => {
                    this.laundryStatus = LaundryStatus.WASHING;
                  })
              }
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 6. 品牌与备注
          Column({ space: 10 }) {
            TextInput({ text: this.brand, placeholder: '品牌（选填，如 Uniqlo / COS）' })
              .height(40)
              .fontSize(14)
              .backgroundColor('#F7F5F0')
              .borderRadius(10)
              .onChange((val: string) => {
                this.brand = val;
              })

            TextInput({ text: this.notes, placeholder: '穿搭备注（选填，如 宽松版型、适合内搭）' })
              .height(40)
              .fontSize(14)
              .backgroundColor('#F7F5F0')
              .borderRadius(10)
              .onChange((val: string) => {
                this.notes = val;
              })
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          if (this.editItem !== null) {
            Button('删除这件衣物', { type: ButtonType.Normal })
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor('#C4473A')
              .backgroundColor('#FDECEB')
              .borderRadius(14)
              .onClick(() => {
                this.confirmDeleteItem();
              })
          }

          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 20 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
  }

  private getWarmthInfo(): WarmthLevelInfo {
    return getWarmthLevelInfo(this.warmthValue);
  }
}
