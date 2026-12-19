import {
  ClothingCategory,
  ClothingItem,
  formatWarmth,
  getCategoryMeta,
  getColorMeta
} from '../model/ClothingModels';
import {
  getSelectionSlotId,
  isCategoryLocked,
  OutfitLockState,
  OutfitSelection
} from '../model/OutfitModels';
import {
  getBodyStyleMeta,
  getStageBackdropMeta,
  UserAvatarProfile
} from '../model/AvatarModels';
import { ImageStorageService } from '../service/ImageStorageService';

interface UpperLayerTab {
  category: ClothingCategory;
  icon: string;
  label: string;
}

const UPPER_LAYER_TABS: UpperLayerTab[] = [
  { category: ClothingCategory.OUTERWEAR, icon: '🧥', label: '外套' },
  { category: ClothingCategory.TOP, icon: '👕', label: '上装' },
  { category: ClothingCategory.INNER, icon: '🧶', label: '内搭' }
];

/**
 * 交互式真人头像试衣镜组件：
 * - 顶部展示自动抠出的用户真人头像（支持点击随时更换/微调大小与位置）
 * - 上身（外套/上装/内搭）、下装、鞋履、配饰全区支持「左右滑动换装 + 两侧快切箭头 + 点击打开可视化选择器」
 * - 自动抠出的透明 PNG 衣物直接去背景悬浮叠穿在人台轮廓上，无嵌套 onClick 冒泡、横向手势不干扰纵向滚动
 */
@Component
export struct VirtualTryOnStage {
  @Prop items: ClothingItem[] = [];
  @Prop selection: OutfitSelection = new OutfitSelection();
  @Prop locks: OutfitLockState = new OutfitLockState();
  @Prop avatarProfile: UserAvatarProfile = new UserAvatarProfile();

  onCycleSlot: (category: ClothingCategory, step: number) => void = () => {};
  onOpenSlotPicker: (category: ClothingCategory) => void = () => {};
  onOpenAvatarStudio: () => void = () => {};

  @State activeUpperSlot: ClothingCategory = ClothingCategory.TOP;
  @State upperDragX: number = 0;
  @State bottomDragX: number = 0;
  @State shoesDragX: number = 0;
  @State accessoryDragX: number = 0;
  private lastSwipeTime: number = 0;

  private findItemById(itemId: string): ClothingItem | null {
    if (itemId.length === 0) {
      return null;
    }
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === itemId) {
        return this.items[i];
      }
    }
    return null;
  }

  private getSlotItem(category: ClothingCategory): ClothingItem | null {
    return this.findItemById(getSelectionSlotId(this.selection, category));
  }

  private getSlotPositionText(category: ClothingCategory): string {
    const poolIds: string[] = [''];
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].category === category) {
        poolIds.push(this.items[i].id);
      }
    }
    const curId: string = getSelectionSlotId(this.selection, category);
    const idx: number = poolIds.indexOf(curId);
    if (poolIds.length <= 1) {
      return '0件';
    }
    if (idx <= 0) {
      return `留空/${poolIds.length - 1}件`;
    }
    return `${idx}/${poolIds.length - 1}`;
  }

  private getResolvedUri(path: string): string {
    if (path.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(path);
  }

  private getSecondaryUpperItem(): ClothingItem | null {
    if (this.activeUpperSlot === ClothingCategory.OUTERWEAR) {
      return this.getSlotItem(ClothingCategory.TOP);
    }
    if (this.activeUpperSlot === ClothingCategory.TOP) {
      return this.getSlotItem(ClothingCategory.OUTERWEAR);
    }
    return this.getSlotItem(ClothingCategory.TOP);
  }

  private getOtherActiveUpperLabels(): string {
    const labels: string[] = [];
    for (let i = 0; i < UPPER_LAYER_TABS.length; i++) {
      const tab: UpperLayerTab = UPPER_LAYER_TABS[i];
      if (tab.category === this.activeUpperSlot) {
        continue;
      }
      if (getSelectionSlotId(this.selection, tab.category).length > 0) {
        labels.push(`${tab.icon}${tab.label}`);
      }
    }
    return labels.join(' · ');
  }

  private finishSwipe(category: ClothingCategory, offsetX: number): void {
    if (Math.abs(offsetX) >= 14) {
      this.lastSwipeTime = Date.now();
    }
    if (offsetX <= -28) {
      this.onCycleSlot(category, 1);
    } else if (offsetX >= 28) {
      this.onCycleSlot(category, -1);
    }
  }

  private handleSlotTap(category: ClothingCategory): void {
    if (Date.now() - this.lastSwipeTime < 260) {
      return;
    }
    this.onOpenSlotPicker(category);
  }

  build() {
    Column({ space: 10 }) {
      // 1. 试衣镜顶栏：提示与真人头像入口（兄弟元素，无外层点击嵌套）
      Row() {
        Row({ space: 5 }) {
          Text('🪞')
            .fontSize(14)
          Text('真人试衣镜 · 左右滑动或点击换装')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#3D3A35')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .margin({ right: 8 })
        .alignItems(VerticalAlign.Center)

        Text(this.avatarProfile.faceCutoutPath.length > 0 ? '👩 调头像' : '📷 传头像抠脸')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#C86D51')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor('#FFFFFFDD')
          .borderRadius(99)
          .border({ width: 1, color: '#EAD8CE' })
          .onClick(() => this.onOpenAvatarStudio())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .zIndex(3)

      // 2. 头部真人抠脸展示区（独立定高舞台，点击打开真人头像工作台，防止缩放/偏移遮挡上下栏）
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          if (this.getResolvedUri(this.avatarProfile.faceCutoutPath).length > 0) {
            Image(this.getResolvedUri(this.avatarProfile.faceCutoutPath))
              .width(Math.round(76 * this.avatarProfile.faceScale))
              .height(Math.round(90 * this.avatarProfile.faceScale))
              .objectFit(ImageFit.Contain)
              .translate({ x: 0, y: Math.round(this.avatarProfile.faceOffsetY * 0.65) })
          } else {
            Column({ space: 2 }) {
              Text('👩')
                .fontSize(30)
              Text('点击抠脸上传')
                .fontSize(9)
                .fontColor('#8A847B')
            }
            .width(74)
            .height(82)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#FFFFFFCC')
            .borderRadius(40)
            .border({ width: 1.2, color: '#D7CFC2', style: BorderStyle.Dashed })
          }
        }
        .width('100%')
        .height(104)
        .clip(true)
        .zIndex(2)

        // 柔和颈部连接轮廓
        Column()
          .width(20)
          .height(10)
          .backgroundColor('#E5DACB')
          .borderRadius(5)
          .margin({ top: -4 })
      }
      .width('100%')
      .backgroundColor(Color.Transparent)
      .alignItems(HorizontalAlign.Center)
      .onClick(() => this.onOpenAvatarStudio())

      // 3. 上身叠穿切换标签（决定当前左右滑动切换外套 / 上装 / 内搭）
      Row({ space: 6 }) {
        ForEach(UPPER_LAYER_TABS, (tab: UpperLayerTab) => {
          Row({ space: 3 }) {
            Text(tab.icon).fontSize(11)
            Text(tab.label)
              .fontSize(11)
              .fontWeight(this.activeUpperSlot === tab.category ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.activeUpperSlot === tab.category ? '#FFFFFF' : '#4E4A44')
            if (getSelectionSlotId(this.selection, tab.category).length > 0) {
              Text('•')
                .fontSize(11)
                .fontColor(this.activeUpperSlot === tab.category ? '#FFDCD0' : '#C86D51')
            }
            if (isCategoryLocked(this.locks, tab.category)) {
              Text('🔒').fontSize(9)
            }
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ top: 6, bottom: 6 })
          .backgroundColor(this.activeUpperSlot === tab.category ? '#2F2C28' : '#FFFFFFCC')
          .borderRadius(10)
          .border({
            width: 1,
            color: this.activeUpperSlot === tab.category ? '#2F2C28' : '#E8E0D4'
          })
          .onClick(() => {
            this.activeUpperSlot = tab.category;
          })
        }, (tab: UpperLayerTab) => `${tab.category}_${this.activeUpperSlot === tab.category ? 1 : 0}_${getSelectionSlotId(this.selection, tab.category)}_${isCategoryLocked(this.locks, tab.category)}`)
      }
      .width('100%')
      .zIndex(3)

      // 4. 上身主换装带（左右滑动 + 两侧箭头 + 点击打开图选）
      Row({ space: 6 }) {
        Button('‹', { type: ButtonType.Normal })
          .width(32)
          .height(58)
          .fontSize(20)
          .fontColor('#4E4A44')
          .backgroundColor('#FFFFFFCC')
          .borderRadius(10)
          .padding(0)
          .onClick(() => this.onCycleSlot(this.activeUpperSlot, -1))

        this.UpperGarmentSwipeSlot(this.getSlotItem(this.activeUpperSlot), this.getSecondaryUpperItem())

        Button('›', { type: ButtonType.Normal })
          .width(32)
          .height(58)
          .fontSize(20)
          .fontColor('#4E4A44')
          .backgroundColor('#FFFFFFCC')
          .borderRadius(10)
          .padding(0)
          .onClick(() => this.onCycleSlot(this.activeUpperSlot, 1))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 5. 下装换装带（左右滑动 + 两侧箭头 + 点击打开图选）
      Row({ space: 6 }) {
        Button('‹', { type: ButtonType.Normal })
          .width(32)
          .height(52)
          .fontSize(20)
          .fontColor('#4E4A44')
          .backgroundColor('#FFFFFFCC')
          .borderRadius(10)
          .padding(0)
          .onClick(() => this.onCycleSlot(ClothingCategory.BOTTOM, -1))

        this.BottomGarmentSwipeSlot(this.getSlotItem(ClothingCategory.BOTTOM))

        Button('›', { type: ButtonType.Normal })
          .width(32)
          .height(52)
          .fontSize(20)
          .fontColor('#4E4A44')
          .backgroundColor('#FFFFFFCC')
          .borderRadius(10)
          .padding(0)
          .onClick(() => this.onCycleSlot(ClothingCategory.BOTTOM, 1))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 6. 鞋履 & 配饰双栏滑动换装带
      Row({ space: 8 }) {
        this.MiniSwipeSlotCard(
          ClothingCategory.SHOES,
          this.getSlotItem(ClothingCategory.SHOES),
          this.shoesDragX
        )
        this.MiniSwipeSlotCard(
          ClothingCategory.ACCESSORY,
          this.getSlotItem(ClothingCategory.ACCESSORY),
          this.accessoryDragX
        )
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(20)
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: [
        [getStageBackdropMeta(this.avatarProfile.backdrop).bgStart, 0.0],
        [getStageBackdropMeta(this.avatarProfile.backdrop).bgEnd, 1.0]
      ]
    })
    .border({ width: 1, color: '#EAE2D6' })
  }

  @Builder
  UpperGarmentSwipeSlot(heroItem: ClothingItem | null, companionItem: ClothingItem | null) {
    Stack({ alignContent: Alignment.Bottom }) {
      // 柔和上半身人台底影
      Column()
        .width(getBodyStyleMeta(this.avatarProfile.bodyStyle).shoulderWidth)
        .height(getBodyStyleMeta(this.avatarProfile.bodyStyle).torsoHeight)
        .backgroundColor('#FFFFFF66')
        .borderRadius({ topLeft: 32, topRight: 32, bottomLeft: 18, bottomRight: 18 })
        .border({ width: 1, color: '#E8DFD2' })
        .margin({ bottom: 18 })

      // 叠穿伴随层（例如选外套时隐约露出内层上装，增强分层试穿观感）
      if (companionItem !== null && this.getResolvedUri(companionItem.imagePath).length > 0) {
        Image(this.getResolvedUri(companionItem.imagePath))
          .width(88)
          .height(98)
          .objectFit(companionItem.isCutout ? ImageFit.Contain : ImageFit.Cover)
          .borderRadius(companionItem.isCutout ? 0 : 12)
          .opacity(0.38)
          .translate({
            x: this.activeUpperSlot === ClothingCategory.OUTERWEAR ? -46 : 46,
            y: -22
          })
      }

      // 主展示衣物（支持抠图透明 PNG 悬浮试穿）
      if (heroItem !== null) {
        Column() {
          if (this.getResolvedUri(heroItem.imagePath).length > 0) {
            Image(this.getResolvedUri(heroItem.imagePath))
              .width(heroItem.isCutout ? '92%' : 108)
              .height(114)
              .objectFit(heroItem.isCutout ? ImageFit.Contain : ImageFit.Cover)
              .borderRadius(heroItem.isCutout ? 0 : 14)
          } else {
            this.StylizedGarmentSilhouette(heroItem, 114, 102)
          }
        }
        .width('100%')
        .height(120)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .margin({ bottom: 22 })
        .translate({ x: this.upperDragX, y: 0 })
      } else {
        Column({ space: 4 }) {
          Text(getCategoryMeta(this.activeUpperSlot).iconText)
            .fontSize(26)
            .opacity(0.45)
          Text(`← 滑动或点击选择${getCategoryMeta(this.activeUpperSlot).label} →`)
            .fontSize(11)
            .fontColor('#8A847B')
        }
        .width('86%')
        .height(104)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#FFFFFFA8')
        .borderRadius(16)
        .border({ width: 1, color: '#DDD5C8', style: BorderStyle.Dashed })
        .margin({ bottom: 24 })
        .translate({ x: this.upperDragX, y: 0 })
      }

      // 顶部被动叠穿状态提示（让用户在任意层都能一眼看到已叠穿的其他上身层）
      if (this.getOtherActiveUpperLabels().length > 0) {
        Text(`已叠穿 ${this.getOtherActiveUpperLabels()}`)
          .fontSize(9)
          .fontColor('#6E6A63')
          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
          .backgroundColor('#FFFFFFCC')
          .borderRadius(8)
          .position({ x: 4, y: 2 })
      }

      // 底部单品名称、保暖值与位置胶囊
      Row({ space: 6 }) {
        Text(heroItem !== null ? heroItem.name : `未选${getCategoryMeta(this.activeUpperSlot).label}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1F1D1A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        if (heroItem !== null) {
          Text(`🔥${formatWarmth(heroItem.warmthValue)}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#C86D51')
            .flexShrink(0)
        }
        Text(this.getSlotPositionText(this.activeUpperSlot))
          .fontSize(10)
          .fontColor('#8A847B')
          .flexShrink(0)
      }
      .constraintSize({ maxWidth: '94%' })
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#FFFFFFEB')
      .borderRadius(99)
      .border({ width: 0.8, color: '#EAE2D6' })
    }
    .layoutWeight(1)
    .height(148)
    .backgroundColor(Color.Transparent)
    .clip(true)
    .onClick(() => this.handleSlotTap(this.activeUpperSlot))
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 16 })
        .onActionUpdate((event: GestureEvent) => {
          this.upperDragX = Math.max(-42, Math.min(42, event.offsetX * 0.45));
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(this.activeUpperSlot, event.offsetX);
          this.upperDragX = 0;
        })
        .onActionCancel(() => {
          this.upperDragX = 0;
        })
    )
  }

  @Builder
  BottomGarmentSwipeSlot(bottomItem: ClothingItem | null) {
    Stack({ alignContent: Alignment.Bottom }) {
      if (bottomItem !== null) {
        Column() {
          if (this.getResolvedUri(bottomItem.imagePath).length > 0) {
            Image(this.getResolvedUri(bottomItem.imagePath))
              .width(bottomItem.isCutout ? '88%' : 102)
              .height(98)
              .objectFit(bottomItem.isCutout ? ImageFit.Contain : ImageFit.Cover)
              .borderRadius(bottomItem.isCutout ? 0 : 12)
          } else {
            this.StylizedGarmentSilhouette(bottomItem, 96, 94)
          }
        }
        .width('100%')
        .height(104)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .margin({ bottom: 20 })
        .translate({ x: this.bottomDragX, y: 0 })
      } else {
        Column({ space: 3 }) {
          Text('👖').fontSize(22).opacity(0.45)
          Text('← 滑动或点击选择下装 →')
            .fontSize(11)
            .fontColor('#8A847B')
        }
        .width('86%')
        .height(88)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#FFFFFFA8')
        .borderRadius(14)
        .border({ width: 1, color: '#DDD5C8', style: BorderStyle.Dashed })
        .margin({ bottom: 22 })
        .translate({ x: this.bottomDragX, y: 0 })
      }

      Row({ space: 6 }) {
        Text(bottomItem !== null ? bottomItem.name : '未选下装')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1F1D1A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        if (bottomItem !== null) {
          Text(`🔥${formatWarmth(bottomItem.warmthValue)}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#C86D51')
            .flexShrink(0)
        }
        Text(this.getSlotPositionText(ClothingCategory.BOTTOM))
          .fontSize(10)
          .fontColor('#8A847B')
          .flexShrink(0)
      }
      .constraintSize({ maxWidth: '94%' })
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#FFFFFFEB')
      .borderRadius(99)
      .border({ width: 0.8, color: '#EAE2D6' })
    }
    .layoutWeight(1)
    .height(126)
    .backgroundColor(Color.Transparent)
    .clip(true)
    .onClick(() => this.handleSlotTap(ClothingCategory.BOTTOM))
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 16 })
        .onActionUpdate((event: GestureEvent) => {
          this.bottomDragX = Math.max(-42, Math.min(42, event.offsetX * 0.45));
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(ClothingCategory.BOTTOM, event.offsetX);
          this.bottomDragX = 0;
        })
        .onActionCancel(() => {
          this.bottomDragX = 0;
        })
    )
  }

  @Builder
  MiniSwipeSlotCard(category: ClothingCategory, item: ClothingItem | null, dragOffset: number) {
    Column({ space: 5 }) {
      // 头部标题 + 独立小切款箭头（兄弟关系，无嵌套冒泡）
      Row() {
        Text(`${getCategoryMeta(category).iconText} ${getCategoryMeta(category).label}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#4E4A44')
          .layoutWeight(1)
        Row({ space: 4 }) {
          Text('‹')
            .fontSize(15)
            .fontColor('#4E4A44')
            .width(26)
            .height(24)
            .textAlign(TextAlign.Center)
            .backgroundColor('#F4F0E8')
            .borderRadius(7)
            .onClick(() => this.onCycleSlot(category, -1))
          Text('›')
            .fontSize(15)
            .fontColor('#4E4A44')
            .width(26)
            .height(24)
            .textAlign(TextAlign.Center)
            .backgroundColor('#F4F0E8')
            .borderRadius(7)
            .onClick(() => this.onCycleSlot(category, 1))
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 可左右滑动 + 点击选择内容区
      Row({ space: 6 }) {
        if (item !== null && this.getResolvedUri(item.imagePath).length > 0) {
          Image(this.getResolvedUri(item.imagePath))
            .width(42)
            .height(42)
            .objectFit(item.isCutout ? ImageFit.Contain : ImageFit.Cover)
            .borderRadius(item.isCutout ? 0 : 8)
        } else {
          Column() {
            Text(getCategoryMeta(category).iconText)
              .fontSize(18)
              .opacity(item !== null ? 1.0 : 0.45)
          }
          .width(40)
          .height(40)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(item !== null ? getColorMeta(item.color).lightHex : '#F6F3EC')
          .borderRadius(10)
        }

        Column({ space: 2 }) {
          Text(item !== null ? item.name : `滑/点选${getCategoryMeta(category).label}`)
            .fontSize(11)
            .fontWeight(item !== null ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(item !== null ? '#1F1D1A' : '#8A847B')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item !== null ? `🔥 ${formatWarmth(item.warmthValue)} · ${this.getSlotPositionText(category)}` : this.getSlotPositionText(category))
            .fontSize(10)
            .fontColor('#8A847B')
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .backgroundColor(Color.Transparent)
      .alignItems(VerticalAlign.Center)
      .translate({ x: dragOffset, y: 0 })
      .onClick(() => this.handleSlotTap(category))
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal, distance: 16 })
          .onActionUpdate((event: GestureEvent) => {
            const clamped: number = Math.max(-28, Math.min(28, event.offsetX * 0.4));
            if (category === ClothingCategory.SHOES) {
              this.shoesDragX = clamped;
            } else {
              this.accessoryDragX = clamped;
            }
          })
          .onActionEnd((event: GestureEvent) => {
            this.finishSwipe(category, event.offsetX);
            if (category === ClothingCategory.SHOES) {
              this.shoesDragX = 0;
            } else {
              this.accessoryDragX = 0;
            }
          })
          .onActionCancel(() => {
            if (category === ClothingCategory.SHOES) {
              this.shoesDragX = 0;
            } else {
              this.accessoryDragX = 0;
            }
          })
      )
    }
    .layoutWeight(1)
    .padding(9)
    .clip(true)
    .backgroundColor('#FFFFFFDD')
    .borderRadius(14)
    .border({ width: 1, color: '#EAE2D6' })
  }

  @Builder
  StylizedGarmentSilhouette(item: ClothingItem, boxWidth: number, boxHeight: number) {
    Column({ space: 4 }) {
      Text(getCategoryMeta(item.category).iconText)
        .fontSize(32)
      Row({ space: 4 }) {
        Row()
          .width(8)
          .height(8)
          .borderRadius(4)
          .backgroundColor(getColorMeta(item.color).hex)
          .border({ width: 1, color: '#00000022' })
        Text(`${getColorMeta(item.color).label} · ${item.material}`)
          .fontSize(10)
          .fontColor('#4E4A44')
          .maxLines(1)
      }
      .padding({ left: 7, right: 7, top: 2, bottom: 2 })
      .backgroundColor('#FFFFFFDD')
      .borderRadius(99)
    }
    .width(boxWidth)
    .height(boxHeight)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(18)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [
        [getColorMeta(item.color).lightHex, 0.0],
        ['#FFFFFF', 1.0]
      ]
    })
    .border({ width: 1, color: '#E8DFD2' })
    .shadow({ radius: 10, color: '#1F1D1A10', offsetY: 3 })
  }
}
