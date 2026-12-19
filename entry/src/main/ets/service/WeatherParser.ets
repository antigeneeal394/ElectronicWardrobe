import {
  CityPreset,
  cloneWeatherInfo,
  DailyForecast,
  formatDateKey,
  getWeatherConditionMeta,
  mapWmoCodeToCondition,
  WeatherCondition,
  WeatherInfo,
  WeatherSource
} from '../model/WeatherModels';

interface OpenMeteoCurrentData {
  temperature_2m?: number;
  apparent_temperature?: number;
  relative_humidity_2m?: number;
  weather_code?: number;
  wind_speed_10m?: number;
}

interface OpenMeteoDailyData {
  time?: string[];
  weather_code?: number[];
  temperature_2m_max?: number[];
  temperature_2m_min?: number[];
  precipitation_probability_max?: number[];
  wind_speed_10m_max?: number[];
}

interface OpenMeteoPayload {
  current?: OpenMeteoCurrentData;
  daily?: OpenMeteoDailyData;
}

interface SerializedDailyForecast {
  date: string;
  tempMin: number;
  tempMax: number;
  condition: string;
  windSpeedKmh: number;
  precipProb: number;
}

interface SerializedWeatherSnapshot {
  cityName: string;
  latitude: number;
  longitude: number;
  currentTemp: number;
  feelsLikeTemp: number;
  tempMin: number;
  tempMax: number;
  humidity: number;
  windSpeedKmh: number;
  precipProb: number;
  condition: string;
  conditionText: string;
  source: string;
  updatedAt: number;
  forecastDate: string;
  dailyForecasts: SerializedDailyForecast[];
}

function parseConditionSafe(raw: string): WeatherCondition {
  switch (raw) {
    case WeatherCondition.SUNNY:
      return WeatherCondition.SUNNY;
    case WeatherCondition.PARTLY_CLOUDY:
      return WeatherCondition.PARTLY_CLOUDY;
    case WeatherCondition.CLOUDY:
      return WeatherCondition.CLOUDY;
    case WeatherCondition.RAINY:
      return WeatherCondition.RAINY;
    case WeatherCondition.HEAVY_RAIN:
      return WeatherCondition.HEAVY_RAIN;
    case WeatherCondition.SNOWY:
      return WeatherCondition.SNOWY;
    case WeatherCondition.WINDY:
      return WeatherCondition.WINDY;
    case WeatherCondition.FOGGY:
      return WeatherCondition.FOGGY;
    default:
      return WeatherCondition.PARTLY_CLOUDY;
  }
}

function parseSourceSafe(raw: string): WeatherSource {
  switch (raw) {
    case WeatherSource.ONLINE_API:
      return WeatherSource.ONLINE_API;
    case WeatherSource.CACHED_FORECAST:
      return WeatherSource.CACHED_FORECAST;
    case WeatherSource.MANUAL_OFFLINE:
      return WeatherSource.MANUAL_OFFLINE;
    default:
      return WeatherSource.PRESET_OFFLINE;
  }
}

/**
 * 构造 Open-Meteo 免费天气接口 URL（无需 API Key，支持全球及中国全部城市，含 7 天预报用于离线缓存）
 */
export function buildOpenMeteoUrl(latitude: number, longitude: number): string {
  const latStr: string = latitude.toFixed(4);
  const lonStr: string = longitude.toFixed(4);
  return 'https://api.open-meteo.com/v1/forecast' +
    `?latitude=${latStr}&longitude=${lonStr}` +
    '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m' +
    '&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max' +
    '&timezone=auto&forecast_days=7';
}

/**
 * 解析 Open-Meteo API 返回的 JSON 字符串为 WeatherInfo
 */
export function parseOpenMeteoResponse(jsonText: string, city: CityPreset, nowMs: number = Date.now()): WeatherInfo | null {
  try {
    const payload: OpenMeteoPayload = JSON.parse(jsonText) as OpenMeteoPayload;
    if (payload.current === undefined) {
      return null;
    }
    const cur: OpenMeteoCurrentData = payload.current;
    const temp: number = cur.temperature_2m !== undefined ? Math.round(cur.temperature_2m) : 18;
    const feelsLike: number = cur.apparent_temperature !== undefined ? Math.round(cur.apparent_temperature) : temp;
    const humidity: number = cur.relative_humidity_2m !== undefined ? Math.round(cur.relative_humidity_2m) : 50;
    const windSpeed: number = cur.wind_speed_10m !== undefined ? Math.round(cur.wind_speed_10m) : 10;
    const wmoCode: number = cur.weather_code !== undefined ? cur.weather_code : 1;

    const forecasts: DailyForecast[] = [];
    let todayMin: number = temp - 4;
    let todayMax: number = temp + 4;
    let todayPrecip: number = 10;

    if (payload.daily !== undefined && payload.daily.time !== undefined) {
      const times: string[] = payload.daily.time;
      const codes: number[] = payload.daily.weather_code ?? [];
      const maxArr: number[] = payload.daily.temperature_2m_max ?? [];
      const minArr: number[] = payload.daily.temperature_2m_min ?? [];
      const precipArr: number[] = payload.daily.precipitation_probability_max ?? [];
      const windArr: number[] = payload.daily.wind_speed_10m_max ?? [];

      for (let i = 0; i < times.length; i++) {
        const day = new DailyForecast();
        day.date = times[i];
        day.tempMin = i < minArr.length ? Math.round(minArr[i]) : temp - 4;
        day.tempMax = i < maxArr.length ? Math.round(maxArr[i]) : temp + 4;
        day.windSpeedKmh = i < windArr.length ? Math.round(windArr[i]) : windSpeed;
        day.precipProb = i < precipArr.length ? Math.round(precipArr[i]) : 10;
        const dCode: number = i < codes.length ? codes[i] : wmoCode;
        day.condition = mapWmoCodeToCondition(dCode, day.windSpeedKmh);
        forecasts.push(day);
      }

      if (forecasts.length > 0) {
        todayMin = forecasts[0].tempMin;
        todayMax = forecasts[0].tempMax;
        todayPrecip = forecasts[0].precipProb;
      }
    }

    const weather = new WeatherInfo();
    weather.cityName = city.name;
    weather.latitude = city.latitude;
    weather.longitude = city.longitude;
    weather.currentTemp = temp;
    weather.feelsLikeTemp = feelsLike;
    weather.tempMin = todayMin;
    weather.tempMax = todayMax;
    weather.humidity = humidity;
    weather.windSpeedKmh = windSpeed;
    weather.precipProb = todayPrecip;
    weather.condition = mapWmoCodeToCondition(wmoCode, windSpeed);
    weather.conditionText = getWeatherConditionMeta(weather.condition).label;
    weather.source = WeatherSource.ONLINE_API;
    weather.updatedAt = nowMs;
    weather.forecastDate = forecasts.length > 0 ? forecasts[0].date : formatDateKey(new Date(nowMs));
    weather.dailyForecasts = forecasts;
    return weather;
  } catch (_err) {
    return null;
  }
}

/**
 * 序列化 WeatherInfo 供本地 SQLite / Preferences 离线持久化
 */
export function serializeWeatherInfo(weather: WeatherInfo): string {
  const days: SerializedDailyForecast[] = [];
  for (let i = 0; i < weather.dailyForecasts.length; i++) {
    const d: DailyForecast = weather.dailyForecasts[i];
    days.push({
      date: d.date,
      tempMin: d.tempMin,
      tempMax: d.tempMax,
      condition: d.condition,
      windSpeedKmh: d.windSpeedKmh,
      precipProb: d.precipProb
    });
  }
  const snapshot: SerializedWeatherSnapshot = {
    cityName: weather.cityName,
    latitude: weather.latitude,
    longitude: weather.longitude,
    currentTemp: weather.currentTemp,
    feelsLikeTemp: weather.feelsLikeTemp,
    tempMin: weather.tempMin,
    tempMax: weather.tempMax,
    humidity: weather.humidity,
    windSpeedKmh: weather.windSpeedKmh,
    precipProb: weather.precipProb,
    condition: weather.condition,
    conditionText: weather.conditionText,
    source: weather.source,
    updatedAt: weather.updatedAt,
    forecastDate: weather.forecastDate,
    dailyForecasts: days
  };
  return JSON.stringify(snapshot);
}

/**
 * 从本地离线 JSON 反序列化 WeatherInfo
 */
export function deserializeWeatherInfo(jsonText: string): WeatherInfo | null {
  if (jsonText.trim().length === 0) {
    return null;
  }
  try {
    const data: SerializedWeatherSnapshot = JSON.parse(jsonText) as SerializedWeatherSnapshot;
    const weather = new WeatherInfo();
    weather.cityName = data.cityName ?? '北京';
    weather.latitude = data.latitude ?? 39.9042;
    weather.longitude = data.longitude ?? 116.4074;
    weather.currentTemp = data.currentTemp ?? 16;
    weather.feelsLikeTemp = data.feelsLikeTemp ?? weather.currentTemp;
    weather.tempMin = data.tempMin ?? weather.currentTemp - 4;
    weather.tempMax = data.tempMax ?? weather.currentTemp + 4;
    weather.humidity = data.humidity ?? 50;
    weather.windSpeedKmh = data.windSpeedKmh ?? 12;
    weather.precipProb = data.precipProb ?? 10;
    weather.condition = parseConditionSafe(data.condition ?? '');
    weather.conditionText = data.conditionText ?? getWeatherConditionMeta(weather.condition).label;
    weather.source = parseSourceSafe(data.source ?? '');
    weather.updatedAt = data.updatedAt ?? 0;
    weather.forecastDate = data.forecastDate ?? '';
    const days: DailyForecast[] = [];
    if (data.dailyForecasts !== undefined) {
      for (let i = 0; i < data.dailyForecasts.length; i++) {
        const raw: SerializedDailyForecast = data.dailyForecasts[i];
        const day = new DailyForecast();
        day.date = raw.date ?? '';
        day.tempMin = raw.tempMin ?? weather.tempMin;
        day.tempMax = raw.tempMax ?? weather.tempMax;
        day.condition = parseConditionSafe(raw.condition ?? '');
        day.windSpeedKmh = raw.windSpeedKmh ?? weather.windSpeedKmh;
        day.precipProb = raw.precipProb ?? weather.precipProb;
        days.push(day);
      }
    }
    weather.dailyForecasts = days;
    return weather;
  } catch (_err) {
    return null;
  }
}

/**
 * 离线缓存日期智能对齐：若缓存是前几天获取的 7 日预报，自动提取今天对应的预报数据供离线推荐
 */
export function resolveOfflineCachedWeatherForToday(cached: WeatherInfo, todayDateKey: string): WeatherInfo {
  const result: WeatherInfo = cloneWeatherInfo(cached);
  if (result.source === WeatherSource.ONLINE_API) {
    result.source = WeatherSource.CACHED_FORECAST;
  }
  if (result.forecastDate === todayDateKey) {
    return result;
  }
  for (let i = 0; i < result.dailyForecasts.length; i++) {
    const day: DailyForecast = result.dailyForecasts[i];
    if (day.date === todayDateKey) {
      const avgTemp: number = Math.round((day.tempMin + day.tempMax) / 2.0);
      result.currentTemp = avgTemp;
      result.feelsLikeTemp = day.windSpeedKmh >= 20 ? avgTemp - 2 : avgTemp;
      result.tempMin = day.tempMin;
      result.tempMax = day.tempMax;
      result.windSpeedKmh = day.windSpeedKmh;
      result.precipProb = day.precipProb;
      result.condition = day.condition;
      result.conditionText = getWeatherConditionMeta(day.condition).label;
      result.forecastDate = todayDateKey;
      result.source = WeatherSource.CACHED_FORECAST;
      return result;
    }
  }
  return result;
}
