import {
  ClothingCategory,
  ClothingItem,
  formatWarmth,
  getCategoryMeta,
  getColorMeta,
  LaundryStatus
} from '../model/ClothingModels';
import {
  cloneOutfitSelection,
  getSelectionSlotId,
  OutfitSelection,
  OutfitThermalEvaluation,
  setSelectionSlotId
} from '../model/OutfitModels';
import { ThermalPreference, WeatherInfo } from '../model/WeatherModels';
import { evaluateOutfitForWeather } from '../engine/WarmthCalculator';
import { resolveSelectionItems } from '../engine/OutfitRecommender';
import { GarmentVisualCard } from './GarmentVisualCard';

/**
 * 搭配台可视化衣物选择器弹窗：
 * - 展示当前槽位所有可选衣物，并实时预览“换上该件衣物后的整套总保暖值与体感状态”
 * - 支持按保暖度排序、选择“留空（不穿）”、以及快捷跳转入库该分类新衣物
 */
@Component
export struct ClothingPickerSheet {
  @Prop category: ClothingCategory = ClothingCategory.TOP;
  @Prop allItems: ClothingItem[] = [];
  @Prop currentSelection: OutfitSelection = new OutfitSelection();
  @Prop weather: WeatherInfo = new WeatherInfo();
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop @Watch('resetFilters') sessionId: number = 0;
  onSelect: (itemId: string) => void = () => {};
  onQuickAdd: (category: ClothingCategory) => void = () => {};
  onClose: () => void = () => {};

  @State sortByWarmthDesc: boolean = true;
  @State hideWashing: boolean = false;

  resetFilters(): void {
    this.hideWashing = false;
  }

  private getCategoryItems(): ClothingItem[] {
    const filtered: ClothingItem[] = [];
    for (let i = 0; i < this.allItems.length; i++) {
      const it: ClothingItem = this.allItems[i];
      if (it.category === this.category) {
        if (this.hideWashing && it.laundryStatus === LaundryStatus.WASHING) {
          continue;
        }
        filtered.push(it);
      }
    }
    filtered.sort((a: ClothingItem, b: ClothingItem) => {
      return this.sortByWarmthDesc ? b.warmthValue - a.warmthValue : a.warmthValue - b.warmthValue;
    });
    return filtered;
  }

  private previewEvaluation(candidateId: string): OutfitThermalEvaluation {
    const nextSel: OutfitSelection = cloneOutfitSelection(this.currentSelection);
    setSelectionSlotId(nextSel, this.category, candidateId);
    const items: ClothingItem[] = resolveSelectionItems(nextSel, this.allItems);
    return evaluateOutfitForWeather(items, this.weather, this.thermalPreference);
  }

  build() {
    Column() {
      // 标题行
      Row() {
        Row({ space: 6 }) {
          Text(getCategoryMeta(this.category).iconText).fontSize(18)
          Text(`选择${getCategoryMeta(this.category).label}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Button('+ 入库此品类')
            .fontSize(12)
            .fontColor('#C86D51')
            .backgroundColor('#FCECE7')
            .borderRadius(14)
            .height(30)
            .padding({ left: 10, right: 10 })
            .onClick(() => this.onQuickAdd(this.category))
          Button('关闭')
            .fontSize(14)
            .fontColor('#6E6A63')
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onClose())
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 14, bottom: 8 })

      // 排序与过滤栏
      Row() {
        Row({ space: 8 }) {
          Text(this.sortByWarmthDesc ? '🔥 保暖从高到低' : '❄️ 保暖从低到高')
            .fontSize(12)
            .fontColor('#3D3A35')
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .border({ width: 1, color: '#E8E3DA' })
            .onClick(() => {
              this.sortByWarmthDesc = !this.sortByWarmthDesc;
            })

          Text(this.hideWashing ? '仅看可穿' : '含待洗衣物')
            .fontSize(12)
            .fontColor(this.hideWashing ? '#FFFFFF' : '#3D3A35')
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.hideWashing ? '#2B7A67' : '#FFFFFF')
            .borderRadius(12)
            .border({ width: 1, color: this.hideWashing ? '#2B7A67' : '#E8E3DA' })
            .onClick(() => {
              this.hideWashing = !this.hideWashing;
            })
        }

        Text(`共 ${this.getCategoryItems().length} 件`)
          .fontSize(12)
          .fontColor('#8A847B')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, bottom: 10 })

      Scroll() {
        Column({ space: 10 }) {
          // 留空（该部位不穿）选项（单次计算保暖预览）
          this.EmptySlotCard(this.previewEvaluation(''))

          // 衣物列表
          if (this.getCategoryItems().length === 0) {
            Column({ space: 8 }) {
              Text(this.hideWashing ? '该分类暂无可穿衣物（可切换为“含待洗衣物”查看）' : '该分类暂无衣物')
                .fontSize(13)
                .fontColor('#7D7870')
                .textAlign(TextAlign.Center)
              Button(`立即入库一件${getCategoryMeta(this.category).label}`)
                .fontSize(13)
                .fontColor('#FFFFFF')
                .backgroundColor('#C86D51')
                .borderRadius(19)
                .height(38)
                .padding({ left: 18, right: 18 })
                .onClick(() => this.onQuickAdd(this.category))
            }
            .width('100%')
            .padding(28)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
          } else {
            ForEach(this.getCategoryItems(), (item: ClothingItem) => {
              this.CandidateItemCard(item, this.previewEvaluation(item.id))
            }, (item: ClothingItem) => `${item.id}_${item.updatedAt}_${item.warmthValue}_${item.laundryStatus}_${getSelectionSlotId(this.currentSelection, this.category) === item.id ? 1 : 0}_${this.weather.updatedAt}_${this.thermalPreference}`)
          }

          Blank().height(16)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
  }

  @Builder
  EmptySlotCard(emptyEval: OutfitThermalEvaluation) {
    Row({ space: 8 }) {
      Row({ space: 10 }) {
        Text('⊘')
          .fontSize(18)
          .fontColor('#8A847B')
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor('#F2EFE9')
          .borderRadius(10)
        Column({ space: 2 }) {
          Text(`不穿${getCategoryMeta(this.category).label}（留空）`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3D3A35')
          Text(`选后总保暖 ${formatWarmth(emptyEval.totalWarmth)} · ${emptyEval.comfortTitle}`)
            .fontSize(11)
            .fontColor('#7D7870')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)

      if (getSelectionSlotId(this.currentSelection, this.category).length === 0) {
        Text('已选')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#C86D51')
      }
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(14)
    .border({
      width: getSelectionSlotId(this.currentSelection, this.category).length === 0 ? 1.5 : 1,
      color: getSelectionSlotId(this.currentSelection, this.category).length === 0 ? '#C86D51' : '#ECE7DF'
    })
    .onClick(() => this.onSelect(''))
  }

  @Builder
  CandidateItemCard(item: ClothingItem, evalResult: OutfitThermalEvaluation) {
    Row({ space: 12 }) {
      Column() {
        GarmentVisualCard({ item: item, cardHeight: 76, compact: true })
      }
      .width(76)

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(item.name)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1F1D1A')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (getSelectionSlotId(this.currentSelection, this.category) === item.id) {
            Text('当前')
              .fontSize(10)
              .fontColor('#FFFFFF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#C86D51')
              .borderRadius(8)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Text(`${getColorMeta(item.color).label} · ${item.material}`)
            .fontSize(11)
            .fontColor('#7D7870')
            .margin({ right: 6, bottom: 2 })
          if (item.isWindproof) {
            Text('防风')
              .fontSize(10)
              .fontColor('#37645C')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .margin({ right: 4, bottom: 2 })
              .backgroundColor('#EAF5F3')
              .borderRadius(6)
          }
          if (item.isWaterproof) {
            Text('防水')
              .fontSize(10)
              .fontColor('#35506B')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .margin({ right: 4, bottom: 2 })
              .backgroundColor('#EAF2FA')
              .borderRadius(6)
          }
          if (item.laundryStatus === LaundryStatus.WASHING) {
            Text('待洗')
              .fontSize(10)
              .fontColor('#B87224')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .margin({ right: 4, bottom: 2 })
              .backgroundColor('#FDF3E4')
              .borderRadius(6)
          }
        }
        .width('100%')

        // 选后总保暖值实时预测条（单次计算结果复用）
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Text(`换此件后总保暖 ${formatWarmth(evalResult.totalWarmth)}`)
            .fontSize(11)
            .fontColor('#57534C')
            .margin({ right: 6 })
          Text(evalResult.comfortTitle)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(evalResult.comfortColor)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(evalResult.comfortBg)
            .borderRadius(8)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#FFFFFF')
    .borderRadius(14)
    .border({
      width: getSelectionSlotId(this.currentSelection, this.category) === item.id ? 1.5 : 1,
      color: getSelectionSlotId(this.currentSelection, this.category) === item.id ? '#C86D51' : '#ECE7DF'
    })
    .onClick(() => this.onSelect(item.id))
  }
}
