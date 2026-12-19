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
import { ImageStorageService } from '../service/ImageStorageService';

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
 * - 支持系统相册/拍照离线入库（复制到应用沙箱）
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
      this.brand = '';
      this.notes = '';
      this.laundryStatus = LaundryStatus.CLEAN;
      this.isFavorite = false;
    }
  }

  private async handlePickImage(): Promise<void> {
    if (this.isPickingPhoto) {
      return;
    }
    this.isPickingPhoto = true;
    const savedPath: string = await ImageStorageService.getInstance().pickAndPersistClothingImage();
    this.isPickingPhoto = false;
    if (savedPath.length > 0) {
      this.imagePath = savedPath;
    }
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

          // 1. 照片采集（本地沙箱离线存储；点击预览框或按钮均可触发选图）
          Row({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.getResolvedImageUri().length > 0) {
                Image(this.getResolvedImageUri())
                  .width(96)
                  .height(96)
                  .objectFit(ImageFit.Cover)
                  .borderRadius(14)
              } else {
                Column({ space: 4 }) {
                  Text(getCategoryMeta(this.category).iconText)
                    .fontSize(32)
                  Text('点此拍照/选图')
                    .fontSize(10)
                    .fontColor('#8A847B')
                }
                .width(96)
                .height(96)
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#F3EFE7')
                .borderRadius(14)
                .border({ width: 1, color: '#E6DFD3' })
              }
            }
            .onClick(() => {
              this.handlePickImage();
            })

            Column({ space: 8 }) {
              Text('衣物实拍照片（离线保存）')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
              Text('选中后自动拷贝到应用离线沙箱，无网或删除相册原图仍可展示')
                .fontSize(11)
                .fontColor('#7D7870')
                .lineHeight(16)
              Row({ space: 8 }) {
                Button(this.isPickingPhoto ? '打开相册中...' : '📷 拍照 / 选图')
                  .fontSize(12)
                  .fontColor('#FFFFFF')
                  .backgroundColor('#2F2C28')
                  .borderRadius(14)
                  .height(32)
                  .padding({ left: 12, right: 12 })
                  .onClick(() => {
                    this.handlePickImage();
                  })
                if (this.imagePath.length > 0) {
                  Button('清除')
                    .fontSize(12)
                    .fontColor('#6E6A63')
                    .backgroundColor('#EFECE6')
                    .borderRadius(14)
                    .height(32)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => {
                      this.imagePath = '';
                    })
                }
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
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
                  Circle({ width: 14, height: 14 })
                    .fill(cm.hex)
                    .stroke('#00000026')
                    .strokeWidth(1)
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
              }, (cm: ColorMeta) => cm.color)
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
                if (this.editItem !== null) {
                  this.onDelete(this.editItem.id);
                }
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
