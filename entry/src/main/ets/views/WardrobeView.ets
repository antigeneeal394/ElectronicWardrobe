import {
  CATEGORY_META_LIST,
  CategoryMeta,
  ClothingCategory,
  ClothingItem,
  formatWarmth,
  getCategoryMeta,
  getColorMeta,
  getSeasonLabel,
  LaundryStatus
} from '../model/ClothingModels';
import { GarmentVisualCard } from '../components/GarmentVisualCard';

enum WardrobeSortMode {
  LATEST = 'latest',
  WARMTH_DESC = 'warmth_desc',
  WARMTH_ASC = 'warmth_asc',
  MOST_WORN = 'most_worn'
}

interface SortChip {
  mode: WardrobeSortMode;
  label: string;
}

const SORT_CHIPS: SortChip[] = [
  { mode: WardrobeSortMode.LATEST, label: '最新入库' },
  { mode: WardrobeSortMode.WARMTH_DESC, label: '保暖 ↓' },
  { mode: WardrobeSortMode.WARMTH_ASC, label: '保暖 ↑' },
  { mode: WardrobeSortMode.MOST_WORN, label: '常穿优先' }
];

/**
 * Tab 3：我的离线电子衣柜管理页
 * - 衣物入库、编辑、搜索、分类筛选、保暖值排序、洗护状态快速切换、一键加入搭配台
 */
@Component
export struct WardrobeView {
  @Prop items: ClothingItem[] = [];
  onOpenAdd: (category: ClothingCategory) => void = () => {};
  onOpenEdit: (item: ClothingItem) => void = () => {};
  onToggleLaundry: (item: ClothingItem) => void = () => {};
  onToggleFavorite: (item: ClothingItem) => void = () => {};
  onQuickSelectForOutfit: (item: ClothingItem) => void = () => {};

  @State selectedCategoryFilter: string = 'all';
  @State searchKeyword: string = '';
  @State sortMode: WardrobeSortMode = WardrobeSortMode.LATEST;
  @State onlyFavorites: boolean = false;
  @State onlyClean: boolean = false;
  @State onlyCutout: boolean = false;

  private getFilteredItems(): ClothingItem[] {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    const list: ClothingItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const it: ClothingItem = this.items[i];
      if (this.selectedCategoryFilter !== 'all' && it.category !== this.selectedCategoryFilter) {
        continue;
      }
      if (this.onlyFavorites && !it.isFavorite) {
        continue;
      }
      if (this.onlyClean && it.laundryStatus !== LaundryStatus.CLEAN) {
        continue;
      }
      if (this.onlyCutout && (!it.isCutout || it.imagePath.length === 0)) {
        continue;
      }
      if (kw.length > 0) {
        const hay: string = `${it.name} ${it.subType} ${it.brand} ${it.material} ${it.notes}`.toLowerCase();
        if (!hay.includes(kw)) {
          continue;
        }
      }
      list.push(it);
    }

    list.sort((a: ClothingItem, b: ClothingItem) => {
      if (this.sortMode === WardrobeSortMode.WARMTH_DESC) {
        return b.warmthValue - a.warmthValue;
      }
      if (this.sortMode === WardrobeSortMode.WARMTH_ASC) {
        return a.warmthValue - b.warmthValue;
      }
      if (this.sortMode === WardrobeSortMode.MOST_WORN) {
        return b.wearCount - a.wearCount;
      }
      return b.updatedAt - a.updatedAt;
    });
    return list;
  }

  private hasActiveFilters(): boolean {
    return this.selectedCategoryFilter !== 'all' ||
      this.searchKeyword.trim().length > 0 ||
      this.onlyFavorites ||
      this.onlyClean ||
      this.onlyCutout;
  }

  private resetFilters(): void {
    this.selectedCategoryFilter = 'all';
    this.searchKeyword = '';
    this.onlyFavorites = false;
    this.onlyClean = false;
    this.onlyCutout = false;
  }

  private getCleanCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].laundryStatus === LaundryStatus.CLEAN) {
        count += 1;
      }
    }
    return count;
  }

  private getAverageWarmth(): string {
    if (this.items.length === 0) {
      return '0.0';
    }
    let sum: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      sum += this.items[i].warmthValue;
    }
    return formatWarmth(sum / this.items.length);
  }

  private getTargetAddCategory(): ClothingCategory {
    for (let i = 0; i < CATEGORY_META_LIST.length; i++) {
      if (CATEGORY_META_LIST[i].category === this.selectedCategoryFilter) {
        return CATEGORY_META_LIST[i].category;
      }
    }
    return ClothingCategory.TOP;
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // 顶部标题与总览统计
        Column({ space: 10 }) {
          Row() {
            Column({ space: 2 }) {
              Text('我的衣柜')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F1D1A')
              Text(`共 ${this.items.length} 件 · 可穿 ${this.getCleanCount()} 件 · 均保暖值 🔥${this.getAverageWarmth()}`)
                .fontSize(12)
                .fontColor('#7D7870')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .margin({ right: 8 })
            .alignItems(HorizontalAlign.Start)

            Button('+ 衣物入库')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#C86D51')
              .borderRadius(18)
              .height(34)
              .padding({ left: 14, right: 14 })
              .onClick(() => this.onOpenAdd(this.getTargetAddCategory()))
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)

          // 搜索栏
          TextInput({ text: this.searchKeyword, placeholder: '搜索衣物名称、材质、品牌、备注...' })
            .height(40)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .border({ width: 1, color: '#ECE7DF' })
            .onChange((val: string) => {
              this.searchKeyword = val;
            })

          // 分类筛选栏
          Scroll() {
            Row({ space: 8 }) {
              Text(`全部 (${this.items.length})`)
                .fontSize(12)
                .fontWeight(this.selectedCategoryFilter === 'all' ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.selectedCategoryFilter === 'all' ? '#FFFFFF' : '#4E4A44')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.selectedCategoryFilter === 'all' ? '#2F2C28' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: 1, color: this.selectedCategoryFilter === 'all' ? '#2F2C28' : '#ECE7DF' })
                .onClick(() => {
                  this.selectedCategoryFilter = 'all';
                })

              ForEach(CATEGORY_META_LIST, (meta: CategoryMeta) => {
                Row({ space: 4 }) {
                  Text(meta.iconText).fontSize(12)
                  Text(meta.label)
                    .fontSize(12)
                    .fontWeight(this.selectedCategoryFilter === meta.category ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.selectedCategoryFilter === meta.category ? '#FFFFFF' : '#4E4A44')
                }
                .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                .backgroundColor(this.selectedCategoryFilter === meta.category ? '#C86D51' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: 1, color: this.selectedCategoryFilter === meta.category ? '#C86D51' : '#ECE7DF' })
                .onClick(() => {
                  this.selectedCategoryFilter = meta.category;
                })
              }, (meta: CategoryMeta) => `${meta.category}_${this.selectedCategoryFilter === meta.category ? 1 : 0}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .width('100%')

          // 排序与快捷状态筛选栏（支持窄屏自动折行）
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(SORT_CHIPS, (chip: SortChip) => {
              Text(chip.label)
                .fontSize(11)
                .fontColor(this.sortMode === chip.mode ? '#C86D51' : '#7D7870')
                .fontWeight(this.sortMode === chip.mode ? FontWeight.Medium : FontWeight.Normal)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .margin({ right: 6, bottom: 5 })
                .backgroundColor(this.sortMode === chip.mode ? '#FCECE7' : '#EFECE6')
                .borderRadius(10)
                .onClick(() => {
                  this.sortMode = chip.mode;
                })
            }, (chip: SortChip) => `${chip.mode}_${this.sortMode === chip.mode ? 1 : 0}`)

            Text('★ 收藏')
              .fontSize(11)
              .fontColor(this.onlyFavorites ? '#FFFFFF' : '#7D7870')
              .padding({ left: 9, right: 9, top: 5, bottom: 5 })
              .margin({ right: 6, bottom: 5 })
              .backgroundColor(this.onlyFavorites ? '#D88B28' : '#FFFFFF')
              .border({ width: 1, color: this.onlyFavorites ? '#D88B28' : '#E8E3DA' })
              .borderRadius(10)
              .onClick(() => {
                this.onlyFavorites = !this.onlyFavorites;
              })

            Text('✓ 可穿')
              .fontSize(11)
              .fontColor(this.onlyClean ? '#FFFFFF' : '#7D7870')
              .padding({ left: 9, right: 9, top: 5, bottom: 5 })
              .margin({ right: 6, bottom: 5 })
              .backgroundColor(this.onlyClean ? '#2B7A67' : '#FFFFFF')
              .border({ width: 1, color: this.onlyClean ? '#2B7A67' : '#E8E3DA' })
              .borderRadius(10)
              .onClick(() => {
                this.onlyClean = !this.onlyClean;
              })

            Text('✨ 已抠图')
              .fontSize(11)
              .fontColor(this.onlyCutout ? '#FFFFFF' : '#7D7870')
              .padding({ left: 9, right: 9, top: 5, bottom: 5 })
              .margin({ right: 6, bottom: 5 })
              .backgroundColor(this.onlyCutout ? '#4A6B62' : '#FFFFFF')
              .border({ width: 1, color: this.onlyCutout ? '#4A6B62' : '#E8E3DA' })
              .borderRadius(10)
              .onClick(() => {
                this.onlyCutout = !this.onlyCutout;
              })
          }
          .width('100%')
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 6 })

        // 双列衣物卡片列表（顶部对齐，避免少量衣物时悬浮居中）
        Scroll() {
          Column() {
            if (this.getFilteredItems().length === 0) {
              Column({ space: 10 }) {
                Text('🧺').fontSize(38)
                Text('未找到符合条件的衣物')
                  .fontSize(14)
                  .fontColor('#7D7870')
                Row({ space: 10 }) {
                  if (this.hasActiveFilters()) {
                    Button('清除筛选', { type: ButtonType.Normal })
                      .fontSize(13)
                      .fontColor('#4E4A44')
                      .backgroundColor('#EFECE6')
                      .borderRadius(19)
                      .height(38)
                      .padding({ left: 16, right: 16 })
                      .onClick(() => {
                        this.resetFilters();
                      })
                  }
                  Button('+ 添加新衣物', { type: ButtonType.Normal })
                    .fontSize(13)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#C86D51')
                    .borderRadius(19)
                    .height(38)
                    .padding({ left: 18, right: 18 })
                    .onClick(() => this.onOpenAdd(this.getTargetAddCategory()))
                }
              }
              .width('100%')
              .padding(32)
              .backgroundColor('#FFFFFF')
              .borderRadius(18)
            } else {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(this.getFilteredItems(), (item: ClothingItem) => {
                  this.WardrobeItemCard(item)
                }, (item: ClothingItem) => `${item.id}_${item.updatedAt}_${item.laundryStatus}_${item.isFavorite}_${item.wearCount}_${item.isCutout ? 1 : 0}`)
              }
              .width('100%')
            }
            Blank().height(88)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4 })
        }
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')

      // 悬浮入库按钮（zIndex 置顶，确保不被列表遮挡）
      Button('+ 入库')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .backgroundColor('#C86D51')
        .borderRadius(24)
        .height(46)
        .padding({ left: 18, right: 18 })
        .shadow({ radius: 14, color: '#C86D5155', offsetY: 5 })
        .margin({ right: 18, bottom: 18 })
        .zIndex(2)
        .onClick(() => this.onOpenAdd(this.getTargetAddCategory()))
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
  }

  /**
   * 单件衣物卡片：严格分离“点击编辑区”与“收藏 / 洗护 / 加入搭配”交互热区，
   * 杜绝 ArkUI 嵌套 onClick 事件冒泡误触编辑弹窗。
   */
  @Builder
  WardrobeItemCard(item: ClothingItem) {
    Column({ space: 6 }) {
      // 上半部分图片预览区（独立点击打开编辑详情）
      Column() {
        GarmentVisualCard({ item: item, cardHeight: 112, compact: false })
      }
      .width('100%')
      .onClick(() => this.onOpenEdit(item))

      // 标题行：左侧标题点击编辑，右侧星标独立切换收藏（无父级 onClick 嵌套）
      Row({ space: 4 }) {
        Text(item.name)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .onClick(() => this.onOpenEdit(item))

        Text(item.isFavorite ? '★' : '☆')
          .fontSize(16)
          .fontColor(item.isFavorite ? '#D88B28' : '#BDB7AD')
          .width(26)
          .height(26)
          .textAlign(TextAlign.Center)
          .borderRadius(13)
          .backgroundColor(item.isFavorite ? '#FFF6E6' : Color.Transparent)
          .onClick(() => this.onToggleFavorite(item))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(`${getCategoryMeta(item.category).label} · ${getColorMeta(item.color).label} · ${getSeasonLabel(item.season)}`)
        .fontSize(10)
        .fontColor('#8A847B')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .onClick(() => this.onOpenEdit(item))

      // 功能特性小标签（独立点击切换洗护状态，不触发外层编辑）
      Flex({ wrap: FlexWrap.Wrap }) {
        Text(item.laundryStatus === LaundryStatus.CLEAN ? '✓ 可穿' : '⏳ 待洗')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(item.laundryStatus === LaundryStatus.CLEAN ? '#2B7A67' : '#B87224')
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .margin({ right: 4, bottom: 4 })
          .backgroundColor(item.laundryStatus === LaundryStatus.CLEAN ? '#E6F5F0' : '#FDF3E4')
          .borderRadius(6)
          .onClick(() => this.onToggleLaundry(item))

        if (item.isCutout && item.imagePath.length > 0) {
          Text('✨ 已抠图')
            .fontSize(10)
            .fontColor('#8A543E')
            .padding({ left: 5, right: 5, top: 3, bottom: 3 })
            .margin({ right: 4, bottom: 4 })
            .backgroundColor('#FCECE7')
            .borderRadius(6)
            .onClick(() => this.onOpenEdit(item))
        }
        if (item.isWindproof) {
          Text('防风')
            .fontSize(10)
            .fontColor('#37645C')
            .padding({ left: 5, right: 5, top: 3, bottom: 3 })
            .margin({ right: 4, bottom: 4 })
            .backgroundColor('#EAF5F3')
            .borderRadius(6)
            .onClick(() => this.onOpenEdit(item))
        }
        if (item.isWaterproof) {
          Text('防水')
            .fontSize(10)
            .fontColor('#35506B')
            .padding({ left: 5, right: 5, top: 3, bottom: 3 })
            .margin({ right: 4, bottom: 4 })
            .backgroundColor('#EAF2FA')
            .borderRadius(6)
            .onClick(() => this.onOpenEdit(item))
        }
      }
      .width('100%')

      // 底部操作行（无父级 onClick 嵌套，点击「+ 去搭配」精准响应）
      Row() {
        Text(`已穿 ${item.wearCount} 次`)
          .fontSize(10)
          .fontColor('#9C968C')
          .onClick(() => this.onOpenEdit(item))

        Text('+ 去搭配')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#C86D51')
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor('#FCECE7')
          .borderRadius(10)
          .onClick(() => this.onQuickSelectForOutfit(item))
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
    }
    .width('48.4%')
    .padding(10)
    .margin({ bottom: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .border({ width: 1, color: '#ECE7DF' })
  }
}
