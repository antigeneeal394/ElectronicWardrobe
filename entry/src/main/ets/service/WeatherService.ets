import { http, connection } from '@kit.NetworkKit';
import { geoLocationManager } from '@kit.LocationKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  CityPreset,
  createWeatherFromPreset,
  findNearestCity,
  formatDateKey,
  OFFLINE_WEATHER_PRESETS,
  WeatherInfo,
  WeatherSource
} from '../model/WeatherModels';
import { WardrobeDatabase } from '../data/WardrobeDatabase';
import { PreferencesManager } from '../data/PreferencesManager';
import {
  buildOpenMeteoUrl,
  deserializeWeatherInfo,
  parseOpenMeteoResponse,
  resolveOfflineCachedWeatherForToday,
  serializeWeatherInfo
} from './WeatherParser';

const DOMAIN: number = 0x1006;
const TAG: string = 'WeatherService';

export interface WeatherFetchResult {
  weather: WeatherInfo;
  message: string;
  isLiveOnline: boolean;
}

/**
 * 离线优先天气获取服务：
 * 1. 纯离线模式开启或无网络连接时，零等待直接读取 SQLite 7天缓存（自动匹配当日预报）或用户离线手动天气；
 * 2. 允许联网且网络畅通时，请求 Open-Meteo 实时+7天预报并立即写入本地 SQLite 缓存；
 * 3. 网络请求失败或超时时自动无感降级到本地缓存/离线情景天气，绝不阻塞推荐引擎。
 */
export class WeatherService {
  private static instance: WeatherService | null = null;

  static getInstance(): WeatherService {
    if (WeatherService.instance === null) {
      WeatherService.instance = new WeatherService();
    }
    return WeatherService.instance;
  }

  hasNetworkAvailable(): boolean {
    try {
      return connection.hasDefaultNetSync();
    } catch (_err) {
      return false;
    }
  }

  async loadWeather(
    city: CityPreset,
    offlineOnlyMode: boolean,
    forceRefresh: boolean
  ): Promise<WeatherFetchResult> {
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    const prefs: PreferencesManager = PreferencesManager.getInstance();
    const todayKey: string = formatDateKey(new Date());

    // 先检查本地离线缓存
    const cached: WeatherInfo | null = await db.getWeatherCache(city.name);

    // 若关闭联网或无网络，走离线回退链
    const canTryNetwork: boolean = !offlineOnlyMode && this.hasNetworkAvailable();
    const cacheIsFresh: boolean = cached !== null &&
      cached.source === WeatherSource.ONLINE_API &&
      (Date.now() - cached.updatedAt) < 3600000;

    if (canTryNetwork && (forceRefresh || !cacheIsFresh)) {
      const onlineWeather: WeatherInfo | null = await this.fetchOnlineOpenMeteo(city);
      if (onlineWeather !== null) {
        await db.saveWeatherCache(onlineWeather);
        return {
          weather: onlineWeather,
          message: `已更新 ${city.name} 实时天气并缓存未来 7 天离线预报`,
          isLiveOnline: true
        };
      }
    }

    // 离线回退第 1 层：使用该城市的本地缓存（自动对齐今天日期的 7 日预报）
    if (cached !== null) {
      const aligned: WeatherInfo = resolveOfflineCachedWeatherForToday(cached, todayKey);
      const msg: string = offlineOnlyMode
        ? `纯离线模式 · 已载入 ${city.name} 本地缓存天气`
        : (forceRefresh ? `网络不可用，已切换为 ${city.name} 本地离线缓存` : `已载入 ${city.name} 本地天气缓存`);
      return {
        weather: aligned,
        message: msg,
        isLiveOnline: false
      };
    }

    // 离线回退第 2 层：用户自定义的离线天气
    const manualJson: string = await prefs.loadManualWeatherJson();
    const manualWeather: WeatherInfo | null = deserializeWeatherInfo(manualJson);
    if (manualWeather !== null) {
      manualWeather.cityName = city.name;
      manualWeather.latitude = city.latitude;
      manualWeather.longitude = city.longitude;
      return {
        weather: manualWeather,
        message: '离线模式 · 使用上次设置的自定义天气',
        isLiveOnline: false
      };
    }

    // 离线回退第 3 层：内置默认离线情景天气（微凉起风 14°C，可直接手动滑块调整）
    const fallback: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[2], city);
    await db.saveWeatherCache(fallback);
    return {
      weather: fallback,
      message: offlineOnlyMode ? '纯离线模式 · 可点击「离线调温」自由设定气温' : '当前离线，已启用默认天气情景，可随时手动调温',
      isLiveOnline: false
    };
  }

  async saveManualOfflineWeather(weather: WeatherInfo): Promise<void> {
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    const prefs: PreferencesManager = PreferencesManager.getInstance();
    await db.saveWeatherCache(weather);
    await prefs.saveManualWeatherJson(serializeWeatherInfo(weather));
  }

  private async fetchOnlineOpenMeteo(city: CityPreset): Promise<WeatherInfo | null> {
    const url: string = buildOpenMeteoUrl(city.latitude, city.longitude);
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 8000,
        expectDataType: http.HttpDataType.STRING
      };
      const response: http.HttpResponse = await httpRequest.request(url, options);
      if (response.responseCode !== 200) {
        hilog.warn(DOMAIN, TAG, 'Open-Meteo HTTP status: %{public}d', response.responseCode);
        return null;
      }
      const body: string = response.result as string;
      return parseOpenMeteoResponse(body, city, Date.now());
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'fetchOnlineOpenMeteo failed: %{public}s', error.message);
      return null;
    } finally {
      httpRequest.destroy();
    }
  }

  /**
   * 可选定位：获取大致位置并从离线城市坐标库匹配最近城市（拒绝授权或无GPS时静默返回 null）
   */
  async detectNearestCity(context: common.UIAbilityContext): Promise<CityPreset | null> {
    if (!canIUse('SystemCapability.Location.Location.Core')) {
      return null;
    }
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION'];
      const authResult = await atManager.requestPermissionsFromUser(context, permissions);
      if (authResult.authResults.length === 0 || authResult.authResults[0] !== 0) {
        return null;
      }
      const requestInfo: geoLocationManager.CurrentLocationRequest = {
        priority: geoLocationManager.LocationRequestPriority.LOW_POWER,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 1000,
        timeoutMs: 8000
      };
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(requestInfo);
      return findNearestCity(loc.latitude, loc.longitude);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'detectNearestCity fallback: %{public}s', error.message);
      return null;
    }
  }
}
