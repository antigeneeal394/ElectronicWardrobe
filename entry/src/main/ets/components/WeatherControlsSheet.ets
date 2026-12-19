import {
  buildOfflineSyntheticForecasts,
  CityPreset,
  formatDateKey,
  getWeatherConditionMeta,
  OFFLINE_CITY_CATALOG,
  OFFLINE_WEATHER_PRESETS,
  OfflineWeatherPreset,
  ThermalPreference,
  WEATHER_CONDITION_LIST,
  WeatherCondition,
  WeatherConditionMeta,
  WeatherInfo,
  WeatherSource
} from '../model/WeatherModels';
import { formatWarmth } from '../model/ClothingModels';
import { calculateTargetWarmth } from '../engine/WarmthCalculator';

/**
 * 离线城市选择器（内置 34 个常用城市坐标，完全离线可切换）
 */
@Component
export struct CityPickerSheet {
  @Prop currentCityName: string = '北京';
  @Prop offlineOnlyMode: boolean = false;
  @Prop @Watch('resetSearch') sessionId: number = 0;
  onSelectCity: (city: CityPreset) => void = () => {};
  onDetectGpsCity: () => void = () => {};
  onClose: () => void = () => {};

  @State keyword: string = '';

  resetSearch(): void {
    this.keyword = '';
  }

  private getFilteredCities(): CityPreset[] {
    const kw: string = this.keyword.trim();
    if (kw.length === 0) {
      return OFFLINE_CITY_CATALOG;
    }
    const result: CityPreset[] = [];
    for (let i = 0; i < OFFLINE_CITY_CATALOG.length; i++) {
      const city: CityPreset = OFFLINE_CITY_CATALOG[i];
      if (city.name.includes(kw) || city.province.includes(kw)) {
        result.push(city);
      }
    }
    return result;
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('选择城市（内置离线坐标库）')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .layoutWeight(1)
        Button('关闭')
          .fontSize(14)
          .fontColor('#6E6A63')
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onClose())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 14 })

      Row({ space: 8 }) {
        TextInput({ text: this.keyword, placeholder: '搜索城市或省份，如 杭州 / 成都' })
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .onChange((val: string) => {
            this.keyword = val;
          })

        Button('📍 定位', { type: ButtonType.Normal })
          .height(40)
          .fontSize(13)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(12)
          .padding({ left: 12, right: 12 })
          .onClick(() => this.onDetectGpsCity())
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      if (this.offlineOnlyMode) {
        Text('当前处于纯离线模式：切换城市将优先读取该城市的本地缓存天气')
          .fontSize(11)
          .fontColor('#7D7870')
          .width('100%')
          .padding({ left: 16, right: 16 })
      }

      if (this.getFilteredCities().length === 0) {
        Column({ space: 6 }) {
          Text('未找到匹配城市')
            .fontSize(14)
            .fontColor('#7D7870')
          Text('可清空搜索词浏览 34 个内置城市，或使用「离线调温」自由设定气温')
            .fontSize(11)
            .fontColor('#9C968C')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)
        .padding(32)
      } else {
        Grid() {
          ForEach(this.getFilteredCities(), (city: CityPreset) => {
            GridItem() {
              Column({ space: 2 }) {
                Text(city.name)
                  .fontSize(14)
                  .fontWeight(this.currentCityName === city.name ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.currentCityName === city.name ? '#FFFFFF' : '#1F1D1A')
                  .maxLines(1)
                Text(city.province)
                  .fontSize(10)
                  .fontColor(this.currentCityName === city.name ? '#FFE9DF' : '#8A847B')
                  .maxLines(1)
              }
              .width('100%')
              .padding({ top: 10, bottom: 10 })
              .backgroundColor(this.currentCityName === city.name ? '#C86D51' : '#FFFFFF')
              .borderRadius(12)
              .border({ width: 1, color: this.currentCityName === city.name ? '#C86D51' : '#ECE7DF' })
              .onClick(() => this.onSelectCity(city))
            }
          }, (city: CityPreset) => city.name)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(10)
        .rowsGap(10)
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 20 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
  }
}

/**
 * 离线天气模拟器与手动调温器：
 * 无网络时可通过一键情景或滑块自由设定气温、温差、风速与天气状况，实时刷新穿搭推荐
 */
@Component
export struct OfflineWeatherSheet {
  @Prop currentWeather: WeatherInfo = new WeatherInfo();
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop @Watch('syncWeatherState') sessionId: number = 0;
  onApplyWeather: (weather: WeatherInfo) => void = () => {};
  onClose: () => void = () => {};

  @State temp: number = 14;
  @State tempSwing: number = 8;
  @State windSpeedKmh: number = 15;
  @State condition: WeatherCondition = WeatherCondition.PARTLY_CLOUDY;

  aboutToAppear(): void {
    this.syncWeatherState();
  }

  syncWeatherState(): void {
    this.temp = Math.round(this.currentWeather.currentTemp);
    const swing: number = Math.max(2, Math.min(16, Math.round(this.currentWeather.tempMax - this.currentWeather.tempMin)));
    this.tempSwing = swing;
    this.windSpeedKmh = Math.max(0, Math.min(45, Math.round(this.currentWeather.windSpeedKmh)));
    this.condition = this.currentWeather.condition;
  }

  private buildPreviewWeather(source: WeatherSource): WeatherInfo {
    const w = new WeatherInfo();
    w.cityName = this.currentWeather.cityName;
    w.latitude = this.currentWeather.latitude;
    w.longitude = this.currentWeather.longitude;
    w.currentTemp = Math.round(this.temp);
    w.feelsLikeTemp = this.windSpeedKmh >= 20 ? Math.round(this.temp - 2) : Math.round(this.temp);
    const halfSwing: number = Math.round(this.tempSwing / 2.0);
    w.tempMin = Math.round(this.temp - halfSwing);
    w.tempMax = Math.round(this.temp + halfSwing);
    w.windSpeedKmh = Math.round(this.windSpeedKmh);
    w.humidity = (this.condition === WeatherCondition.RAINY || this.condition === WeatherCondition.HEAVY_RAIN) ? 85 : 50;
    w.precipProb = this.condition === WeatherCondition.HEAVY_RAIN
      ? 95
      : (this.condition === WeatherCondition.RAINY || this.condition === WeatherCondition.SNOWY ? 80 : 10);
    w.condition = this.condition;
    w.conditionText = getWeatherConditionMeta(this.condition).label;
    w.source = source;
    w.updatedAt = Date.now();
    w.forecastDate = formatDateKey(new Date());
    w.dailyForecasts = buildOfflineSyntheticForecasts(w);
    return w;
  }

  private applyPreset(preset: OfflineWeatherPreset): void {
    this.temp = preset.temp;
    this.tempSwing = Math.max(2, Math.min(16, preset.tempMax - preset.tempMin));
    this.windSpeedKmh = preset.windSpeedKmh;
    this.condition = preset.condition;
  }

  private getPreviewTargetWarmth(): number {
    const preview: WeatherInfo = this.buildPreviewWeather(WeatherSource.MANUAL_OFFLINE);
    return calculateTargetWarmth(preview, this.thermalPreference);
  }

  build() {
    Column() {
      Row() {
        Text('离线调温与情景模拟')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .layoutWeight(1)
        Button('关闭')
          .fontSize(14)
          .fontColor('#6E6A63')
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onClose())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 14, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          // 实时目标保暖值预览横幅
          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text(`${getWeatherConditionMeta(this.condition).iconText} ${this.temp}°C · ${getWeatherConditionMeta(this.condition).label}`)
                .fontSize(17)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .maxLines(1)
              Text(`区间 ${Math.round(this.temp - this.tempSwing / 2)}°~${Math.round(this.temp + this.tempSwing / 2)}°C · 风速 ${this.windSpeedKmh}km/h`)
                .fontSize(11)
                .fontColor('#FFFFFFCC')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 2 }) {
              Text('目标保暖值')
                .fontSize(10)
                .fontColor('#FFFFFFCC')
              Text(`🔥 ${formatWarmth(this.getPreviewTargetWarmth())}`)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
            }
            .padding({ left: 11, right: 11, top: 8, bottom: 8 })
            .backgroundColor('#00000028')
            .borderRadius(12)
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)
          .padding(14)
          .borderRadius(16)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [
              [getWeatherConditionMeta(this.condition).gradientStart, 0.0],
              [getWeatherConditionMeta(this.condition).gradientEnd, 1.0]
            ]
          })

          // 一键情景预设（对称两列，杜绝 100% 舍入折行）
          Column({ space: 8 }) {
            Text('一键气候情景（完全离线）')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
              ForEach(OFFLINE_WEATHER_PRESETS, (preset: OfflineWeatherPreset) => {
                Column({ space: 2 }) {
                  Text(preset.title)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#1F1D1A')
                  Text(preset.subtitle)
                    .fontSize(10)
                    .fontColor('#7D7870')
                    .maxLines(1)
                }
                .width('48.5%')
                .alignItems(HorizontalAlign.Start)
                .padding({ left: 12, right: 10, top: 9, bottom: 9 })
                .margin({ bottom: 8 })
                .backgroundColor('#F8F6F2')
                .borderRadius(12)
                .border({ width: 1, color: '#EAE4DA' })
                .onClick(() => this.applyPreset(preset))
              }, (preset: OfflineWeatherPreset) => preset.id)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 精准手动调节滑块
          Column({ space: 12 }) {
            Row() {
              Text('设定当前气温')
                .fontSize(13)
                .fontColor('#3D3A35')
              Text(`${this.temp}°C`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#C86D51')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.temp, min: -15, max: 40, step: 1, style: SliderStyle.OutSet })
              .selectedColor('#C86D51')
              .onChange((val: number) => {
                this.temp = Math.round(val);
              })

            Row() {
              Text('昼夜温差（≥8°C 自动建议叠穿外套）')
                .fontSize(12)
                .fontColor('#3D3A35')
                .layoutWeight(1)
              Text(`${this.tempSwing}°C`)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#3D3A35')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.tempSwing, min: 2, max: 16, step: 1, style: SliderStyle.OutSet })
              .selectedColor('#4A8B7C')
              .onChange((val: number) => {
                this.tempSwing = Math.round(val);
              })

            Row() {
              Text('风速（≥20 km/h 计入风寒与防风加成）')
                .fontSize(12)
                .fontColor('#3D3A35')
                .layoutWeight(1)
              Text(`${this.windSpeedKmh} km/h`)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#3D3A35')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.windSpeedKmh, min: 0, max: 45, step: 1, style: SliderStyle.OutSet })
              .selectedColor('#4B74A6')
              .onChange((val: number) => {
                this.windSpeedKmh = Math.round(val);
              })

            Text('天气状况')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .width('100%')
              .margin({ top: 4 })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(WEATHER_CONDITION_LIST, (meta: WeatherConditionMeta) => {
                Row({ space: 4 }) {
                  Text(meta.iconText).fontSize(13)
                  Text(meta.label)
                    .fontSize(12)
                    .fontColor(this.condition === meta.condition ? '#FFFFFF' : '#4E4A44')
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.condition === meta.condition ? '#C86D51' : '#F4F1EA')
                .borderRadius(14)
                .onClick(() => {
                  this.condition = meta.condition;
                })
              }, (meta: WeatherConditionMeta) => meta.condition)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          Button('应用离线天气并立即推荐穿搭', { type: ButtonType.Normal })
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor('#C86D51')
            .borderRadius(14)
            .onClick(() => {
              const built: WeatherInfo = this.buildPreviewWeather(WeatherSource.MANUAL_OFFLINE);
              this.onApplyWeather(built);
            })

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
}
