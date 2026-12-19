export enum WeatherCondition {
  SUNNY = 'sunny',
  PARTLY_CLOUDY = 'partly_cloudy',
  CLOUDY = 'cloudy',
  RAINY = 'rainy',
  HEAVY_RAIN = 'heavy_rain',
  SNOWY = 'snowy',
  WINDY = 'windy',
  FOGGY = 'foggy'
}

export enum WeatherSource {
  ONLINE_API = 'online_api',
  CACHED_FORECAST = 'cached_forecast',
  MANUAL_OFFLINE = 'manual_offline',
  PRESET_OFFLINE = 'preset_offline'
}

/**
 * 个人怕冷/怕热体感偏好
 */
export enum ThermalPreference {
  FEEL_COLD = 'feel_cold',
  STANDARD = 'standard',
  FEEL_WARM = 'feel_warm'
}

export interface WeatherConditionMeta {
  condition: WeatherCondition;
  label: string;
  iconText: string;
  gradientStart: string;
  gradientEnd: string;
  accentColor: string;
}

export interface CityPreset {
  name: string;
  province: string;
  latitude: number;
  longitude: number;
}

export interface OfflineWeatherPreset {
  id: string;
  title: string;
  subtitle: string;
  temp: number;
  feelsLike: number;
  tempMin: number;
  tempMax: number;
  windSpeedKmh: number;
  humidity: number;
  precipProb: number;
  condition: WeatherCondition;
}

export class DailyForecast {
  date: string = '';
  tempMin: number = 12;
  tempMax: number = 20;
  condition: WeatherCondition = WeatherCondition.PARTLY_CLOUDY;
  windSpeedKmh: number = 12;
  precipProb: number = 10;

  clone(): DailyForecast {
    const copy = new DailyForecast();
    copy.date = this.date;
    copy.tempMin = this.tempMin;
    copy.tempMax = this.tempMax;
    copy.condition = this.condition;
    copy.windSpeedKmh = this.windSpeedKmh;
    copy.precipProb = this.precipProb;
    return copy;
  }
}

export class WeatherInfo {
  cityName: string = '北京';
  latitude: number = 39.9042;
  longitude: number = 116.4074;
  currentTemp: number = 14;
  feelsLikeTemp: number = 13;
  tempMin: number = 9;
  tempMax: number = 18;
  humidity: number = 50;
  windSpeedKmh: number = 14;
  precipProb: number = 10;
  condition: WeatherCondition = WeatherCondition.PARTLY_CLOUDY;
  conditionText: string = '多云';
  source: WeatherSource = WeatherSource.PRESET_OFFLINE;
  updatedAt: number = 0;
  forecastDate: string = '';
  dailyForecasts: DailyForecast[] = [];

  clone(): WeatherInfo {
    const copy = new WeatherInfo();
    copy.cityName = this.cityName;
    copy.latitude = this.latitude;
    copy.longitude = this.longitude;
    copy.currentTemp = this.currentTemp;
    copy.feelsLikeTemp = this.feelsLikeTemp;
    copy.tempMin = this.tempMin;
    copy.tempMax = this.tempMax;
    copy.humidity = this.humidity;
    copy.windSpeedKmh = this.windSpeedKmh;
    copy.precipProb = this.precipProb;
    copy.condition = this.condition;
    copy.conditionText = this.conditionText;
    copy.source = this.source;
    copy.updatedAt = this.updatedAt;
    copy.forecastDate = this.forecastDate;
    const clonedDays: DailyForecast[] = [];
    for (let i = 0; i < this.dailyForecasts.length; i++) {
      clonedDays.push(this.dailyForecasts[i].clone());
    }
    copy.dailyForecasts = clonedDays;
    return copy;
  }
}

export const WEATHER_CONDITION_LIST: WeatherConditionMeta[] = [
  {
    condition: WeatherCondition.SUNNY,
    label: '晴朗',
    iconText: '☀️',
    gradientStart: '#E28A54',
    gradientEnd: '#C86D51',
    accentColor: '#FFF5EB'
  },
  {
    condition: WeatherCondition.PARTLY_CLOUDY,
    label: '多云',
    iconText: '⛅',
    gradientStart: '#6389B0',
    gradientEnd: '#446A92',
    accentColor: '#EFF5FC'
  },
  {
    condition: WeatherCondition.CLOUDY,
    label: '阴天',
    iconText: '☁️',
    gradientStart: '#6F7C8C',
    gradientEnd: '#525E6D',
    accentColor: '#F1F3F6'
  },
  {
    condition: WeatherCondition.RAINY,
    label: '小中雨',
    iconText: '🌧️',
    gradientStart: '#4B6F8E',
    gradientEnd: '#35506B',
    accentColor: '#EAF2FA'
  },
  {
    condition: WeatherCondition.HEAVY_RAIN,
    label: '大雨',
    iconText: '⛈️',
    gradientStart: '#3D5570',
    gradientEnd: '#27384D',
    accentColor: '#E8EEF5'
  },
  {
    condition: WeatherCondition.SNOWY,
    label: '降雪',
    iconText: '❄️',
    gradientStart: '#5A85B5',
    gradientEnd: '#3D628F',
    accentColor: '#EDF5FF'
  },
  {
    condition: WeatherCondition.WINDY,
    label: '大风',
    iconText: '🌬️',
    gradientStart: '#4F847B',
    gradientEnd: '#37645C',
    accentColor: '#EAF5F3'
  },
  {
    condition: WeatherCondition.FOGGY,
    label: '雾霾',
    iconText: '🌫️',
    gradientStart: '#85837C',
    gradientEnd: '#63615B',
    accentColor: '#F3F2EE'
  }
];

/**
 * 内置离线城市坐标库（切换城市完全离线可用；联网时可直接查询 Open-Meteo）
 */
export const OFFLINE_CITY_CATALOG: CityPreset[] = [
  { name: '北京', province: '北京', latitude: 39.9042, longitude: 116.4074 },
  { name: '上海', province: '上海', latitude: 31.2304, longitude: 121.4737 },
  { name: '广州', province: '广东', latitude: 23.1291, longitude: 113.2644 },
  { name: '深圳', province: '广东', latitude: 22.5431, longitude: 114.0579 },
  { name: '杭州', province: '浙江', latitude: 30.2741, longitude: 120.1551 },
  { name: '成都', province: '四川', latitude: 30.5728, longitude: 104.0668 },
  { name: '南京', province: '江苏', latitude: 32.0603, longitude: 118.7969 },
  { name: '武汉', province: '湖北', latitude: 30.5928, longitude: 114.3055 },
  { name: '西安', province: '陕西', latitude: 34.3416, longitude: 108.9398 },
  { name: '重庆', province: '重庆', latitude: 29.4316, longitude: 106.9123 },
  { name: '苏州', province: '江苏', latitude: 31.2989, longitude: 120.5853 },
  { name: '天津', province: '天津', latitude: 39.3434, longitude: 117.3616 },
  { name: '长沙', province: '湖南', latitude: 28.2282, longitude: 112.9388 },
  { name: '青岛', province: '山东', latitude: 36.0671, longitude: 120.3826 },
  { name: '厦门', province: '福建', latitude: 24.4798, longitude: 118.0894 },
  { name: '哈尔滨', province: '黑龙江', latitude: 45.8038, longitude: 126.5350 },
  { name: '沈阳', province: '辽宁', latitude: 41.8057, longitude: 123.4315 },
  { name: '大连', province: '辽宁', latitude: 38.9140, longitude: 121.6147 },
  { name: '郑州', province: '河南', latitude: 34.7466, longitude: 113.6253 },
  { name: '济南', province: '山东', latitude: 36.6512, longitude: 117.1201 },
  { name: '昆明', province: '云南', latitude: 24.8801, longitude: 102.8329 },
  { name: '贵阳', province: '贵州', latitude: 26.6470, longitude: 106.6302 },
  { name: '福州', province: '福建', latitude: 26.0745, longitude: 119.2965 },
  { name: '合肥', province: '安徽', latitude: 31.8206, longitude: 117.2272 },
  { name: '南昌', province: '江西', latitude: 28.6820, longitude: 115.8579 },
  { name: '太原', province: '山西', latitude: 37.8706, longitude: 112.5489 },
  { name: '兰州', province: '甘肃', latitude: 36.0611, longitude: 103.8343 },
  { name: '乌鲁木齐', province: '新疆', latitude: 43.8256, longitude: 87.6168 },
  { name: '拉萨', province: '西藏', latitude: 29.6500, longitude: 91.1000 },
  { name: '海口', province: '海南', latitude: 20.0440, longitude: 110.1999 },
  { name: '香港', province: '香港', latitude: 22.3193, longitude: 114.1694 },
  { name: '台北', province: '台湾', latitude: 25.0330, longitude: 121.5654 },
  { name: '东京', province: '日本', latitude: 35.6762, longitude: 139.6503 },
  { name: '大阪', province: '日本', latitude: 34.6937, longitude: 135.5023 }
];

/**
 * 离线一键情景天气预设（无网时也可一键切换情景获取精准穿搭推荐）
 */
export const OFFLINE_WEATHER_PRESETS: OfflineWeatherPreset[] = [
  {
    id: 'hot_summer',
    title: '炎夏晴热',
    subtitle: '32°C · 轻薄透气',
    temp: 32,
    feelsLike: 34,
    tempMin: 26,
    tempMax: 35,
    windSpeedKmh: 8,
    humidity: 68,
    precipProb: 10,
    condition: WeatherCondition.SUNNY
  },
  {
    id: 'mild_spring',
    title: '春秋宜人',
    subtitle: '21°C · 舒适微风',
    temp: 21,
    feelsLike: 21,
    tempMin: 16,
    tempMax: 24,
    windSpeedKmh: 10,
    humidity: 52,
    precipProb: 10,
    condition: WeatherCondition.PARTLY_CLOUDY
  },
  {
    id: 'cool_breeze',
    title: '微凉起风',
    subtitle: '14°C · 温差较大',
    temp: 14,
    feelsLike: 12,
    tempMin: 8,
    tempMax: 18,
    windSpeedKmh: 22,
    humidity: 48,
    precipProb: 15,
    condition: WeatherCondition.WINDY
  },
  {
    id: 'rainy_chill',
    title: '阴雨湿冷',
    subtitle: '9°C · 防雨保暖',
    temp: 9,
    feelsLike: 7,
    tempMin: 6,
    tempMax: 11,
    windSpeedKmh: 18,
    humidity: 86,
    precipProb: 85,
    condition: WeatherCondition.RAINY
  },
  {
    id: 'cold_winter',
    title: '干冷晴冬',
    subtitle: '2°C · 羽绒大衣',
    temp: 2,
    feelsLike: -1,
    tempMin: -3,
    tempMax: 5,
    windSpeedKmh: 20,
    humidity: 35,
    precipProb: 5,
    condition: WeatherCondition.SUNNY
  },
  {
    id: 'freezing_snow',
    title: '严寒降雪',
    subtitle: '-6°C · 全套御寒',
    temp: -6,
    feelsLike: -10,
    tempMin: -11,
    tempMax: -2,
    windSpeedKmh: 26,
    humidity: 72,
    precipProb: 80,
    condition: WeatherCondition.SNOWY
  }
];

export function getWeatherConditionMeta(condition: WeatherCondition): WeatherConditionMeta {
  for (let i = 0; i < WEATHER_CONDITION_LIST.length; i++) {
    if (WEATHER_CONDITION_LIST[i].condition === condition) {
      return WEATHER_CONDITION_LIST[i];
    }
  }
  return WEATHER_CONDITION_LIST[1];
}

export function getWeatherSourceLabel(source: WeatherSource): string {
  switch (source) {
    case WeatherSource.ONLINE_API:
      return '在线实时';
    case WeatherSource.CACHED_FORECAST:
      return '离线缓存';
    case WeatherSource.MANUAL_OFFLINE:
      return '离线自定';
    case WeatherSource.PRESET_OFFLINE:
      return '离线情景';
  }
}

export function getThermalPreferenceLabel(pref: ThermalPreference): string {
  switch (pref) {
    case ThermalPreference.FEEL_COLD:
      return '偏怕冷 (+2.0)';
    case ThermalPreference.STANDARD:
      return '标准体感 (0)';
    case ThermalPreference.FEEL_WARM:
      return '偏怕热 (-2.0)';
  }
}

export function getThermalPreferenceOffset(pref: ThermalPreference): number {
  switch (pref) {
    case ThermalPreference.FEEL_COLD:
      return 2.0;
    case ThermalPreference.STANDARD:
      return 0.0;
    case ThermalPreference.FEEL_WARM:
      return -2.0;
  }
}

/**
 * 将 WMO 天气代码转换为应用内 WeatherCondition
 */
export function mapWmoCodeToCondition(wmoCode: number, windSpeedKmh: number): WeatherCondition {
  if (wmoCode === 0) {
    return windSpeedKmh >= 28 ? WeatherCondition.WINDY : WeatherCondition.SUNNY;
  }
  if (wmoCode === 1 || wmoCode === 2) {
    return windSpeedKmh >= 28 ? WeatherCondition.WINDY : WeatherCondition.PARTLY_CLOUDY;
  }
  if (wmoCode === 3) {
    return windSpeedKmh >= 28 ? WeatherCondition.WINDY : WeatherCondition.CLOUDY;
  }
  if (wmoCode === 45 || wmoCode === 48) {
    return WeatherCondition.FOGGY;
  }
  if ((wmoCode >= 51 && wmoCode <= 63) || wmoCode === 80 || wmoCode === 81) {
    return WeatherCondition.RAINY;
  }
  if (wmoCode === 65 || wmoCode === 66 || wmoCode === 67 || wmoCode === 82 || wmoCode >= 95) {
    return WeatherCondition.HEAVY_RAIN;
  }
  if ((wmoCode >= 71 && wmoCode <= 77) || wmoCode === 85 || wmoCode === 86) {
    return WeatherCondition.SNOWY;
  }
  return WeatherCondition.PARTLY_CLOUDY;
}

export function findNearestCity(latitude: number, longitude: number): CityPreset {
  let bestCity: CityPreset = OFFLINE_CITY_CATALOG[0];
  let bestDistSq: number = Number.MAX_VALUE;
  for (let i = 0; i < OFFLINE_CITY_CATALOG.length; i++) {
    const city: CityPreset = OFFLINE_CITY_CATALOG[i];
    const dLat: number = city.latitude - latitude;
    const dLon: number = city.longitude - longitude;
    const distSq: number = dLat * dLat + dLon * dLon;
    if (distSq < bestDistSq) {
      bestDistSq = distSq;
      bestCity = city;
    }
  }
  return bestCity;
}

export function createWeatherFromPreset(preset: OfflineWeatherPreset, city: CityPreset): WeatherInfo {
  const weather = new WeatherInfo();
  weather.cityName = city.name;
  weather.latitude = city.latitude;
  weather.longitude = city.longitude;
  weather.currentTemp = preset.temp;
  weather.feelsLikeTemp = preset.feelsLike;
  weather.tempMin = preset.tempMin;
  weather.tempMax = preset.tempMax;
  weather.humidity = preset.humidity;
  weather.windSpeedKmh = preset.windSpeedKmh;
  weather.precipProb = preset.precipProb;
  weather.condition = preset.condition;
  weather.conditionText = getWeatherConditionMeta(preset.condition).label;
  weather.source = WeatherSource.PRESET_OFFLINE;
  weather.updatedAt = Date.now();
  weather.forecastDate = formatDateKey(new Date());
  weather.dailyForecasts = buildOfflineSyntheticForecasts(weather);
  return weather;
}

export function formatDateKey(date: Date): string {
  const y: number = date.getFullYear();
  const m: number = date.getMonth() + 1;
  const d: number = date.getDate();
  const mStr: string = m < 10 ? `0${m}` : `${m}`;
  const dStr: string = d < 10 ? `0${d}` : `${d}`;
  return `${y}-${mStr}-${dStr}`;
}

export function buildOfflineSyntheticForecasts(base: WeatherInfo): DailyForecast[] {
  const result: DailyForecast[] = [];
  const offsets: number[] = [0, 1, -1, 2, -2, 0, 1];
  const now = new Date();
  for (let i = 0; i < 7; i++) {
    const dayDate = new Date(now.getTime() + i * 86400000);
    const day = new DailyForecast();
    day.date = formatDateKey(dayDate);
    day.tempMin = Math.round(base.tempMin + offsets[i]);
    day.tempMax = Math.round(base.tempMax + offsets[i]);
    day.condition = i === 0 ? base.condition : (i % 3 === 0 ? WeatherCondition.CLOUDY : base.condition);
    day.windSpeedKmh = base.windSpeedKmh;
    day.precipProb = i === 0 ? base.precipProb : Math.max(5, Math.min(90, base.precipProb + (i % 2 === 0 ? -10 : 10)));
    result.push(day);
  }
  return result;
}

/**
 * ArkUI @Prop 深拷贝安全克隆函数
 */
export function cloneWeatherInfo(src: WeatherInfo): WeatherInfo {
  const copy = new WeatherInfo();
  copy.cityName = src.cityName;
  copy.latitude = src.latitude;
  copy.longitude = src.longitude;
  copy.currentTemp = src.currentTemp;
  copy.feelsLikeTemp = src.feelsLikeTemp;
  copy.tempMin = src.tempMin;
  copy.tempMax = src.tempMax;
  copy.humidity = src.humidity;
  copy.windSpeedKmh = src.windSpeedKmh;
  copy.precipProb = src.precipProb;
  copy.condition = src.condition;
  copy.conditionText = src.conditionText;
  copy.source = src.source;
  copy.updatedAt = src.updatedAt;
  copy.forecastDate = src.forecastDate;
  const days: DailyForecast[] = [];
  for (let i = 0; i < src.dailyForecasts.length; i++) {
    const srcDay: DailyForecast = src.dailyForecasts[i];
    const day = new DailyForecast();
    day.date = srcDay.date;
    day.tempMin = srcDay.tempMin;
    day.tempMax = srcDay.tempMax;
    day.condition = srcDay.condition;
    day.windSpeedKmh = srcDay.windSpeedKmh;
    day.precipProb = srcDay.precipProb;
    days.push(day);
  }
  copy.dailyForecasts = days;
  return copy;
}

