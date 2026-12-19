import { ClothingItem, formatWarmth } from '../model/ClothingModels';
import { OCCASION_OPTIONS, OutfitSelection, SavedOutfit } from '../model/OutfitModels';
import { ThermalPreference } from '../model/WeatherModels';
import { resolveSelectionItems } from '../engine/OutfitRecommender';

interface ThermalPrefOption {
  pref: ThermalPreference;
  title: string;
  desc: string;
}

const THERMAL_PREF_OPTIONS: ThermalPrefOption[] = [
  { pref: ThermalPreference.FEEL_COLD, title: '偏怕冷', desc: '目标保暖 +2.0' },
  { pref: ThermalPreference.STANDARD, title: '标准体感', desc: '基准推荐 0' },
  { pref: ThermalPreference.FEEL_WARM, title: '偏怕热', desc: '目标保暖 -2.0' }
];

/**
 * Tab 4：已保存穿搭库 + 离线设置与本地数据管理页
 */
@Component
export struct OutfitsAndSettingsView {
  @Prop items: ClothingItem[] = [];
  @Prop savedOutfits: SavedOutfit[] = [];
  @Prop offlineOnlyMode: boolean = false;
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop isRdbPersistent: boolean = true;
  @Prop cachedWeatherCities: number = 0;

  onLoadOutfitToBuilder: (selection: OutfitSelection) => void = () => {};
  onWearSavedOutfit: (outfit: SavedOutfit) => void = () => {};
  onDeleteSavedOutfit: (outfitId: string) => void = () => {};
  onToggleOfflineOnly: (enabled: boolean) => void = () => {};
  onChangeThermalPreference: (pref: ThermalPreference) => void = () => {};
  onExportOfflineBackup: () => void = () => {};
  onImportOfflineBackup: () => void = () => {};
  onSeedDemoData: () => void = () => {};

  @State occasionFilter: string = '全部';

  private getFilteredOutfits(): SavedOutfit[] {
    if (this.occasionFilter === '全部') {
      return this.savedOutfits;
    }
    const result: SavedOutfit[] = [];
    for (let i = 0; i < this.savedOutfits.length; i++) {
      if (this.savedOutfits[i].occasion === this.occasionFilter) {
        result.push(this.savedOutfits[i]);
      }
    }
    return result;
  }

  private getOutfitItemNames(outfit: SavedOutfit): string[] {
    const resolved: ClothingItem[] = resolveSelectionItems(outfit.selection, this.items);
    const names: string[] = [];
    for (let i = 0; i < resolved.length; i++) {
      names.push(`${resolved[i].name} (${formatWarmth(resolved[i].warmthValue)})`);
    }
    return names;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('穿搭方案与离线设置')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .width('100%')

        // 1. 已保存搭配库
        Column({ space: 10 }) {
          Row() {
            Text(`已收藏穿搭方案 (${this.savedOutfits.length})`)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              Text('全部')
                .fontSize(12)
                .fontColor(this.occasionFilter === '全部' ? '#FFFFFF' : '#4E4A44')
                .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                .backgroundColor(this.occasionFilter === '全部' ? '#2F2C28' : '#FFFFFF')
                .borderRadius(14)
                .border({ width: 1, color: this.occasionFilter === '全部' ? '#2F2C28' : '#ECE7DF' })
                .onClick(() => {
                  this.occasionFilter = '全部';
                })

              ForEach(OCCASION_OPTIONS, (occ: string) => {
                Text(occ)
                  .fontSize(12)
                  .fontColor(this.occasionFilter === occ ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                  .backgroundColor(this.occasionFilter === occ ? '#C86D51' : '#FFFFFF')
                  .borderRadius(14)
                  .border({ width: 1, color: this.occasionFilter === occ ? '#C86D51' : '#ECE7DF' })
                  .onClick(() => {
                    this.occasionFilter = occ;
                  })
              }, (occ: string) => occ)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .width('100%')

          if (this.getFilteredOutfits().length === 0) {
            Column({ space: 6 }) {
              Text('暂无保存的穿搭方案')
                .fontSize(14)
                .fontColor('#7D7870')
              Text('在「搭配台」挑选满意衣物后点击保存，即可建立个人离线灵感库')
                .fontSize(12)
                .fontColor('#9C968C')
            }
            .width('100%')
            .padding(24)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
          } else {
            ForEach(this.getFilteredOutfits(), (outfit: SavedOutfit) => {
              this.SavedOutfitCard(outfit)
            }, (outfit: SavedOutfit) => `${outfit.id}_${outfit.wearCount}_${outfit.updatedAt}_${this.getOutfitItemNames(outfit).join('|')}`)
          }
        }
        .width('100%')

        // 2. 离线与个人温感偏好设置
        Column({ space: 14 }) {
          Text('离线模式与温感校准')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
            .width('100%')

          // 纯离线开关
          Row() {
            Column({ space: 3 }) {
              Text('纯离线运行模式')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
              Text('开启后完全禁止网络请求，仅使用本地 SQLite 缓存与手动调温')
                .fontSize(11)
                .fontColor('#7D7870')
                .lineHeight(16)
            }
            .layoutWeight(1)
            .margin({ right: 10 })
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.offlineOnlyMode })
              .selectedColor('#2B7A67')
              .onChange((isOn: boolean) => this.onToggleOfflineOnly(isOn))
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Divider().color('#F2EEE7')

          // 个人体感偏好
          Column({ space: 8 }) {
            Text('个人怕冷 / 怕热体感偏好')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1F1D1A')
              .width('100%')
            Text('影响天气目标保暖值的自动偏移量，立即作用于所有推荐与搭配评估')
              .fontSize(11)
              .fontColor('#7D7870')
              .width('100%')

            Row({ space: 8 }) {
              ForEach(THERMAL_PREF_OPTIONS, (opt: ThermalPrefOption) => {
                Column({ space: 2 }) {
                  Text(opt.title)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.thermalPreference === opt.pref ? '#FFFFFF' : '#1F1D1A')
                  Text(opt.desc)
                    .fontSize(10)
                    .fontColor(this.thermalPreference === opt.pref ? '#FFE7DB' : '#8A847B')
                }
                .layoutWeight(1)
                .padding({ top: 10, bottom: 10 })
                .backgroundColor(this.thermalPreference === opt.pref ? '#C86D51' : '#F6F4EF')
                .borderRadius(12)
                .onClick(() => this.onChangeThermalPreference(opt.pref))
              }, (opt: ThermalPrefOption) => opt.pref)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        // 3. 本地离线数据管理与诊断
        Column({ space: 12 }) {
          Row() {
            Text('本地离线数据库状态')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
            Text(this.isRdbPersistent ? 'SQLite 已就绪' : '预览内存模式')
              .fontSize(11)
              .fontColor(this.isRdbPersistent ? '#2B7A67' : '#B87224')
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor(this.isRdbPersistent ? '#E6F5F0' : '#FDF3E4')
              .borderRadius(10)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            this.StatMiniBox('入库衣物', `${this.items.length} 件`)
            this.StatMiniBox('穿搭方案', `${this.savedOutfits.length} 套`)
            this.StatMiniBox('离线城市缓存', `${this.cachedWeatherCities} 城`)
          }
          .width('100%')

          Row({ space: 8 }) {
            Button('导出本地备份', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontColor('#3D3A35')
              .backgroundColor('#F2EFE9')
              .borderRadius(12)
              .onClick(() => this.onExportOfflineBackup())

            Button('从备份恢复', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontColor('#3D3A35')
              .backgroundColor('#F2EFE9')
              .borderRadius(12)
              .onClick(() => this.onImportOfflineBackup())
          }
          .width('100%')

          Button('补充内置 20 件四季示例衣物（便于演示）', { type: ButtonType.Normal })
            .width('100%')
            .height(38)
            .fontSize(12)
            .fontColor('#C86D51')
            .backgroundColor('#FCECE7')
            .borderRadius(12)
            .onClick(() => this.onSeedDemoData())
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        Blank().height(20)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .backgroundColor('#F6F5F1')
    .scrollBar(BarState.Off)
  }

  @Builder
  StatMiniBox(label: string, value: string) {
    Column({ space: 2 }) {
      Text(value)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1F1D1A')
      Text(label)
        .fontSize(10)
        .fontColor('#8A847B')
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .backgroundColor('#FAF8F4')
    .borderRadius(12)
  }

  @Builder
  SavedOutfitCard(outfit: SavedOutfit) {
    Column({ space: 8 }) {
      Row() {
        Row({ space: 6 }) {
          Text(outfit.name)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Text(outfit.occasion)
            .fontSize(10)
            .fontColor('#C86D51')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#FCECE7')
            .borderRadius(8)
            .flexShrink(0)
        }
        .layoutWeight(1)
        .margin({ right: 8 })
        .alignItems(VerticalAlign.Center)

        Text(`🔥 ${formatWarmth(outfit.totalWarmth)}`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#C86D51')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Text(`适宜气温 ${outfit.suitableTempMin}°C ~ ${outfit.suitableTempMax}°C · 已穿 ${outfit.wearCount} 次`)
        .fontSize(11)
        .fontColor('#7D7870')
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.getOutfitItemNames(outfit), (label: string, idx: number) => {
          Text(label)
            .fontSize(11)
            .fontColor('#4E4A44')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .margin({ right: 6, bottom: 6 })
            .backgroundColor('#F5F2EB')
            .borderRadius(8)
        }, (label: string, idx: number) => `${outfit.id}_item_${idx}_${label}`)
      }
      .width('100%')

      if (outfit.notes.length > 0) {
        Text(outfit.notes)
          .fontSize(11)
          .fontColor('#8A847B')
          .width('100%')
      }

      Row({ space: 8 }) {
        Button('载入搭配台', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#3D3A35')
          .backgroundColor('#F2EFE9')
          .borderRadius(10)
          .onClick(() => this.onLoadOutfitToBuilder(outfit.selection))

        Button('今日穿这套', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(10)
          .onClick(() => this.onWearSavedOutfit(outfit))

        Button('删除', { type: ButtonType.Normal })
          .height(34)
          .fontSize(12)
          .fontColor('#C4473A')
          .backgroundColor('#FDECEB')
          .borderRadius(10)
          .padding({ left: 12, right: 12 })
          .onClick(() => this.onDeleteSavedOutfit(outfit.id))
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .border({ width: 1, color: '#ECE7DF' })
  }
}
