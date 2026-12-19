import {
  ClothingItem,
  formatWarmth,
  getCategoryMeta
} from '../model/ClothingModels';
import {
  OutfitSelection,
  RecommendedOutfit,
  ThermalComfortLevel
} from '../model/OutfitModels';
import {
  DailyForecast,
  getThermalPreferenceLabel,
  getWeatherConditionMeta,
  getWeatherSourceLabel,
  ThermalPreference,
  WeatherConditionMeta,
  WeatherInfo
} from '../model/WeatherModels';
import { calculateTargetWarmth, getDiurnalSwing } from '../engine/WarmthCalculator';
import { buildWeatherForForecastDay, recommendOutfits } from '../engine/OutfitRecommender';
import { UserAvatarProfile } from '../model/AvatarModels';
import { ImageStorageService } from '../service/ImageStorageService';
import { GarmentVisualCard } from '../components/GarmentVisualCard';

/**
 * Tab 1：今日天气与智能保暖穿搭推荐页
 */
@Component
export struct RecommendView {
  @Prop items: ClothingItem[] = [];
  @Prop baseWeather: WeatherInfo = new WeatherInfo();
  @Prop selectedDayIndex: number = 0;
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop offlineOnlyMode: boolean = false;
  @Prop isRefreshingWeather: boolean = false;
  @Prop weatherNotice: string = '';
  @Prop avatarProfile: UserAvatarProfile = new UserAvatarProfile();

  onSelectForecastDay: (index: number) => void = () => {};
  onRefreshWeather: () => void = () => {};
  onOpenCityPicker: () => void = () => {};
  onOpenOfflineWeather: () => void = () => {};
  onOpenAvatarStudio: () => void = () => {};
  onApplyToBuilder: (selection: OutfitSelection) => void = () => {};
  onWearOutfit: (selection: OutfitSelection) => void = () => {};
  onGoAddClothing: () => void = () => {};

  private getAvatarUri(): string {
    if (this.avatarProfile.faceCutoutPath.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(this.avatarProfile.faceCutoutPath);
  }

  private getActiveWeather(): WeatherInfo {
    return buildWeatherForForecastDay(this.baseWeather, this.selectedDayIndex);
  }

  private getRecommendations(): RecommendedOutfit[] {
    return recommendOutfits(this.items, this.getActiveWeather(), this.thermalPreference, 4);
  }

  private formatDayTitle(day: DailyForecast, index: number): string {
    if (index === 0) {
      return '今天';
    }
    if (index === 1) {
      return '明天';
    }
    if (index === 2) {
      return '后天';
    }
    if (day.date.length >= 10) {
      return day.date.substring(5, 10);
    }
    return `第${index + 1}天`;
  }

  private getComfortColor(level: ThermalComfortLevel): string {
    if (level === ThermalComfortLevel.IDEAL) {
      return '#2B7A67';
    }
    if (level === ThermalComfortLevel.TOO_COLD || level === ThermalComfortLevel.SLIGHTLY_COOL) {
      return '#2F5E94';
    }
    return '#C45B3A';
  }

  private getComfortBg(level: ThermalComfortLevel): string {
    if (level === ThermalComfortLevel.IDEAL) {
      return '#E6F5F0';
    }
    if (level === ThermalComfortLevel.TOO_COLD || level === ThermalComfortLevel.SLIGHTLY_COOL) {
      return '#E6F0FA';
    }
    return '#FCECE7';
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 顶部标题栏 + 真人头像快捷入口
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.getAvatarUri().length > 0) {
              Image(this.getAvatarUri())
                .width(38)
                .height(38)
                .objectFit(ImageFit.Contain)
            } else {
              Text('👩')
                .fontSize(20)
            }
          }
          .width(42)
          .height(42)
          .backgroundColor('#FFFFFF')
          .borderRadius(21)
          .border({ width: 1.2, color: this.getAvatarUri().length > 0 ? '#C86D51' : '#E6DFD3' })
          .onClick(() => this.onOpenAvatarStudio())

          Column({ space: 2 }) {
            Text('暖衣阁')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
            Text(`按天气保暖值智能推荐 · ${getThermalPreferenceLabel(this.thermalPreference)}`)
              .fontSize(12)
              .fontColor('#7D7870')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text(this.offlineOnlyMode ? '离线锁定' : getWeatherSourceLabel(this.getActiveWeather().source))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.offlineOnlyMode ? '#4A6B62' : '#C86D51')
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.offlineOnlyMode ? '#E8F3F0' : '#FCECE7')
            .borderRadius(99)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)

        // 天气主卡片（随天气动态渐变）
        this.WeatherHeroCard(this.getActiveWeather())

        // 7 天离线缓存预报切换栏
        if (this.baseWeather.dailyForecasts.length > 0) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('未来 7 天离线预报（点击预演）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#3D3A35')
              if (this.weatherNotice.length > 0) {
                Text(this.weatherNotice)
                  .fontSize(10)
                  .fontColor('#8A847B')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .textAlign(TextAlign.End)
                  .layoutWeight(1)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.baseWeather.dailyForecasts, (day: DailyForecast, idx: number) => {
                  Column({ space: 4 }) {
                    Text(this.formatDayTitle(day, idx))
                      .fontSize(11)
                      .fontWeight(this.selectedDayIndex === idx ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.selectedDayIndex === idx ? '#FFFFFF' : '#4E4A44')
                    Text(getWeatherConditionMeta(day.condition).iconText)
                      .fontSize(18)
                    Text(`${day.tempMin}°/${day.tempMax}°`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.selectedDayIndex === idx ? '#FFFFFF' : '#1F1D1A')
                  }
                  .width(68)
                  .padding({ top: 9, bottom: 9 })
                  .backgroundColor(this.selectedDayIndex === idx ? '#C86D51' : '#FFFFFF')
                  .borderRadius(14)
                  .border({ width: 1, color: this.selectedDayIndex === idx ? '#C86D51' : '#ECE7DF' })
                  .onClick(() => this.onSelectForecastDay(idx))
                }, (day: DailyForecast, idx: number) => `${day.date}_${day.tempMin}_${day.tempMax}_${day.condition}_${idx}`)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .align(Alignment.Start)
            .width('100%')
          }
          .width('100%')
        }

        // 推荐搭配区块（单次计算，避免 build 中重复执行推荐算法）
        this.RecommendationListSection(this.getRecommendations())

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
  RecommendationListSection(recs: RecommendedOutfit[]) {
    Column({ space: 12 }) {
      Row() {
        Row({ space: 6 }) {
          Text('今日温感推荐方案')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
          Text(`目标 🔥${formatWarmth(calculateTargetWarmth(this.getActiveWeather(), this.thermalPreference))}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#C86D51')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor('#FCECE7')
            .borderRadius(99)
        }
        .layoutWeight(1)
        .margin({ right: 6 })

        Text(`共 ${recs.length} 套`)
          .fontSize(12)
          .fontColor('#8A847B')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .margin({ top: 4 })

      if (this.items.length === 0) {
        Column({ space: 10 }) {
          Text('🧥')
            .fontSize(42)
          Text('衣柜还是空的')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
          Text('先入库几件衣物并设定保温度数值，即可立即获取精准天气穿搭推荐')
            .fontSize(13)
            .fontColor('#7D7870')
            .textAlign(TextAlign.Center)
          Button('+ 立即入库第一件衣物')
            .fontSize(14)
            .fontColor('#FFFFFF')
            .backgroundColor('#C86D51')
            .borderRadius(18)
            .height(40)
            .padding({ left: 20, right: 20 })
            .margin({ top: 4 })
            .onClick(() => this.onGoAddClothing())
        }
        .width('100%')
        .padding(28)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
      } else {
        ForEach(recs, (rec: RecommendedOutfit, idx: number) => {
          this.RecommendationCard(rec, idx)
        }, (rec: RecommendedOutfit, idx: number) => `${rec.selection.signature()}_${rec.totalWarmth}_${rec.targetWarmth}_${rec.matchScore}_${rec.comfortLevel}_${idx}`)
      }
    }
    .width('100%')
  }

  @Builder
  WeatherHeroCard(weather: WeatherInfo) {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Row({ space: 5 }) {
          Text('📍')
            .fontSize(13)
          Text(weather.cityName)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Text('▾')
            .fontSize(12)
            .fontColor('#FFFFFFCC')
        }
        .constraintSize({ maxWidth: '44%' })
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor('#FFFFFF24')
        .borderRadius(99)
        .onClick(() => this.onOpenCityPicker())

        Row({ space: 6 }) {
          Button(this.isRefreshingWeather ? '更新中...' : '🔄 刷新')
            .fontSize(11)
            .fontColor('#FFFFFF')
            .backgroundColor('#FFFFFF24')
            .borderRadius(14)
            .height(30)
            .padding({ left: 10, right: 10 })
            .onClick(() => this.onRefreshWeather())

          Button('🎚️ 离线调温')
            .fontSize(11)
            .fontColor('#1F1D1A')
            .backgroundColor('#FFFFFFEE')
            .borderRadius(14)
            .height(30)
            .padding({ left: 10, right: 10 })
            .onClick(() => this.onOpenOfflineWeather())
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Text(getWeatherConditionMeta(weather.condition).iconText)
            .fontSize(40)
          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(`${Math.round(weather.currentTemp)}°C`)
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
              Text(weather.conditionText)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFFEE')
                .maxLines(1)
                .margin({ top: 8 })
            }
            Text(`体感 ${Math.round(weather.feelsLikeTemp)}°C · ${Math.round(weather.tempMin)}°~${Math.round(weather.tempMax)}°C`)
              .fontSize(11)
              .fontColor('#FFFFFFD8')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Column({ space: 3 }) {
          Text('建议保暖值')
            .fontSize(10)
            .fontColor('#FFFFFFCC')
          Text(`🔥 ${formatWarmth(calculateTargetWarmth(weather, this.thermalPreference))}`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text(`温差 ${getDiurnalSwing(weather)}°C`)
            .fontSize(10)
            .fontColor('#FFFFFFCC')
        }
        .padding({ left: 11, right: 11, top: 8, bottom: 8 })
        .backgroundColor('#00000026')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Row() {
        Text(`💨 风速 ${Math.round(weather.windSpeedKmh)} km/h`)
          .fontSize(11)
          .fontColor('#FFFFFFDD')
        Text(`💧 降水 ${Math.round(weather.precipProb)}%`)
          .fontSize(11)
          .fontColor('#FFFFFFDD')
        Text(`🌡 湿度 ${Math.round(weather.humidity)}%`)
          .fontSize(11)
          .fontColor('#FFFFFFDD')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [
        [this.getWeatherMeta(weather).gradientStart, 0.0],
        [this.getWeatherMeta(weather).gradientEnd, 1.0]
      ]
    })
    .shadow({ radius: 14, color: '#1F1D1A18', offsetY: 6 })
  }

  private getWeatherMeta(weather: WeatherInfo): WeatherConditionMeta {
    return getWeatherConditionMeta(weather.condition);
  }

  @Builder
  RecommendationCard(rec: RecommendedOutfit, idx: number) {
    Column({ space: 10 }) {
      // 头部：方案序号 + 契合分 + 舒适度状态
      Row() {
        Row({ space: 8 }) {
          Text(idx === 0 ? '👑 最佳推荐' : `方案 ${idx + 1}`)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
          Text(`${rec.matchScore}% 契合`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .backgroundColor(idx === 0 ? '#C86D51' : '#57534C')
            .borderRadius(99)
        }

        Text(rec.comfortTitle)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getComfortColor(rec.comfortLevel))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.getComfortBg(rec.comfortLevel))
          .borderRadius(10)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      // 标签行（Flex 自动折行，防止窄屏裁切）
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        ForEach(rec.tags, (tag: string, tIdx: number) => {
          Text(tag)
            .fontSize(10)
            .fontColor('#5E5A53')
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .margin({ right: 6, bottom: 4 })
            .backgroundColor('#F4F1EA')
            .borderRadius(8)
        }, (tag: string, tIdx: number) => `${idx}_tag_${tIdx}_${tag}`)

        Text(`适宜 ${rec.suitableTempMin}°C ~ ${rec.suitableTempMax}°C`)
          .fontSize(10)
          .fontColor('#8A847B')
          .margin({ bottom: 4 })
      }
      .width('100%')

      // 横向衣物单品缩略图预览（左对齐）
      Scroll() {
        Row({ space: 8 }) {
          ForEach(rec.items, (item: ClothingItem) => {
            Column({ space: 4 }) {
              GarmentVisualCard({ item: item, cardHeight: 80, compact: true })
              Text(item.name)
                .fontSize(11)
                .fontColor('#2E2B26')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(getCategoryMeta(item.category).label)
                .fontSize(10)
                .fontColor('#8A847B')
            }
            .width(84)
            .alignItems(HorizontalAlign.Start)
          }, (item: ClothingItem) => `${idx}_${item.id}_${item.updatedAt}_${item.warmthValue}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')

      // 保暖值对比进度条
      Column({ space: 4 }) {
        Row() {
          Text(`搭配总保暖值 🔥 ${formatWarmth(rec.totalWarmth)}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3D3A35')
          Text(`目标 ${formatWarmth(rec.targetWarmth)}`)
            .fontSize(11)
            .fontColor('#8A847B')
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)

        Progress({
          value: Math.min(rec.totalWarmth, 30),
          total: Math.max(rec.targetWarmth * 1.25, rec.totalWarmth, 10),
          type: ProgressType.Linear
        })
          .width('100%')
          .height(6)
          .color(this.getComfortColor(rec.comfortLevel))
          .backgroundColor('#EFECE6')
          .borderRadius(4)
      }
      .width('100%')

      // 推荐理由
      Column({ space: 3 }) {
        ForEach(rec.reasons, (reason: string, rIdx: number) => {
          Text(`• ${reason}`)
            .fontSize(11)
            .fontColor('#6E6A63')
            .lineHeight(16)
            .width('100%')
        }, (reason: string, rIdx: number) => `${idx}_reason_${rIdx}_${reason}`)
      }
      .width('100%')
      .padding(10)
      .backgroundColor('#FAF8F4')
      .borderRadius(12)

      // 操作按钮行
      Row({ space: 10 }) {
        Button('🪞 去试衣镜搭配', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .fontColor('#3D3A35')
          .backgroundColor('#F2EFE9')
          .borderRadius(12)
          .onClick(() => this.onApplyToBuilder(rec.selection))

        Button('今日穿这套', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(12)
          .onClick(() => this.onWearOutfit(rec.selection))
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
    .border({ width: 1, color: idx === 0 ? '#EEDAD0' : '#ECE7DF' })
    .shadow({ radius: 10, color: '#1F1D1A0A', offsetY: 3 })
  }
}
