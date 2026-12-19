import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CityPreset, OFFLINE_CITY_CATALOG, ThermalPreference } from '../model/WeatherModels';
import { deserializeAvatarProfile, serializeAvatarProfile, UserAvatarProfile } from '../model/AvatarModels';
import {
  deserializeSystemSyncMeta,
  serializeSystemSyncMeta,
  SystemSyncMeta
} from './BackupMigrationHelper';

const DOMAIN: number = 0x1003;
const TAG: string = 'PreferencesManager';
const PREFS_NAME: string = 'electronic_wardrobe_prefs';

const KEY_OFFLINE_ONLY: string = 'offline_only_mode';
const KEY_THERMAL_PREF: string = 'thermal_preference';
const KEY_CITY_NAME: string = 'selected_city_name';
const KEY_CITY_LAT: string = 'selected_city_lat';
const KEY_CITY_LON: string = 'selected_city_lon';
const KEY_SEEDED_DEMO: string = 'has_seeded_demo';
const KEY_MANUAL_WEATHER: string = 'manual_weather_json';
const KEY_AVATAR_PROFILE: string = 'user_avatar_profile_json';
const KEY_SYSTEM_SYNC_META: string = 'system_sync_meta_json';
const KEY_AUTO_LOCAL_BACKUP: string = 'auto_local_backup_enabled';

export class UserSettings {
  offlineOnlyMode: boolean = false;
  autoLocalBackupEnabled: boolean = true;
  thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  cityName: string = '北京';
  cityLatitude: number = 39.9042;
  cityLongitude: number = 116.4074;
  hasSeededDemo: boolean = false;
  avatarProfile: UserAvatarProfile = new UserAvatarProfile();
  systemSyncMeta: SystemSyncMeta = new SystemSyncMeta();

  toCityPreset(): CityPreset {
    return {
      name: this.cityName,
      province: '',
      latitude: this.cityLatitude,
      longitude: this.cityLongitude
    };
  }
}

export class PreferencesManager {
  private static instance: PreferencesManager | null = null;
  private prefs: preferences.Preferences | null = null;

  static getInstance(): PreferencesManager {
    if (PreferencesManager.instance === null) {
      PreferencesManager.instance = new PreferencesManager();
    }
    return PreferencesManager.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.prefs !== null) {
      return;
    }
    await this.openPreferences(context);
  }

  async reinit(context: common.Context): Promise<void> {
    try {
      await preferences.removePreferencesFromCache(context, PREFS_NAME);
    } catch (_err) {
      // ignore cache eviction warnings
    }
    this.prefs = null;
    await this.openPreferences(context);
  }

  private async openPreferences(context: common.Context): Promise<void> {
    try {
      this.prefs = await preferences.getPreferences(context, PREFS_NAME);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'init preferences failed: %{public}s', error.message);
    }
  }

  async loadSettings(): Promise<UserSettings> {
    const settings = new UserSettings();
    if (this.prefs === null) {
      return settings;
    }
    try {
      const offlineVal: preferences.ValueType = await this.prefs.get(KEY_OFFLINE_ONLY, false);
      settings.offlineOnlyMode = offlineVal as boolean;

      const autoBackupVal: preferences.ValueType = await this.prefs.get(KEY_AUTO_LOCAL_BACKUP, true);
      settings.autoLocalBackupEnabled = autoBackupVal as boolean;

      const prefVal: preferences.ValueType = await this.prefs.get(KEY_THERMAL_PREF, ThermalPreference.STANDARD);
      const prefStr: string = prefVal as string;
      if (prefStr === ThermalPreference.FEEL_COLD) {
        settings.thermalPreference = ThermalPreference.FEEL_COLD;
      } else if (prefStr === ThermalPreference.FEEL_WARM) {
        settings.thermalPreference = ThermalPreference.FEEL_WARM;
      } else {
        settings.thermalPreference = ThermalPreference.STANDARD;
      }

      const defaultCity: CityPreset = OFFLINE_CITY_CATALOG[0];
      const cityVal: preferences.ValueType = await this.prefs.get(KEY_CITY_NAME, defaultCity.name);
      const latVal: preferences.ValueType = await this.prefs.get(KEY_CITY_LAT, defaultCity.latitude);
      const lonVal: preferences.ValueType = await this.prefs.get(KEY_CITY_LON, defaultCity.longitude);
      settings.cityName = cityVal as string;
      settings.cityLatitude = latVal as number;
      settings.cityLongitude = lonVal as number;

      const seededVal: preferences.ValueType = await this.prefs.get(KEY_SEEDED_DEMO, false);
      settings.hasSeededDemo = seededVal as boolean;

      const avatarVal: preferences.ValueType = await this.prefs.get(KEY_AVATAR_PROFILE, '');
      settings.avatarProfile = deserializeAvatarProfile(avatarVal as string);

      const syncMetaVal: preferences.ValueType = await this.prefs.get(KEY_SYSTEM_SYNC_META, '');
      settings.systemSyncMeta = deserializeSystemSyncMeta(syncMetaVal as string);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'loadSettings warning: %{public}s', error.message);
    }
    return settings;
  }

  async setOfflineOnlyMode(enabled: boolean): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_OFFLINE_ONLY, enabled);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setOfflineOnlyMode warning: %{public}s', error.message);
    }
  }

  async setAutoLocalBackupEnabled(enabled: boolean): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_AUTO_LOCAL_BACKUP, enabled);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setAutoLocalBackupEnabled warning: %{public}s', error.message);
    }
  }

  async setThermalPreference(pref: ThermalPreference): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_THERMAL_PREF, pref);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setThermalPreference warning: %{public}s', error.message);
    }
  }

  async setSelectedCity(city: CityPreset): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_CITY_NAME, city.name);
      await this.prefs.put(KEY_CITY_LAT, city.latitude);
      await this.prefs.put(KEY_CITY_LON, city.longitude);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setSelectedCity warning: %{public}s', error.message);
    }
  }

  async setHasSeededDemo(seeded: boolean): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_SEEDED_DEMO, seeded);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setHasSeededDemo warning: %{public}s', error.message);
    }
  }

  async saveManualWeatherJson(json: string): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_MANUAL_WEATHER, json);
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'saveManualWeatherJson warning: %{public}s', error.message);
    }
  }

  async loadManualWeatherJson(): Promise<string> {
    if (this.prefs === null) {
      return '';
    }
    try {
      const val: preferences.ValueType = await this.prefs.get(KEY_MANUAL_WEATHER, '');
      return val as string;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'loadManualWeatherJson warning: %{public}s', error.message);
      return '';
    }
  }

  async saveAvatarProfile(profile: UserAvatarProfile): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_AVATAR_PROFILE, serializeAvatarProfile(profile));
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'saveAvatarProfile warning: %{public}s', error.message);
    }
  }

  async saveSystemSyncMeta(meta: SystemSyncMeta): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.put(KEY_SYSTEM_SYNC_META, serializeSystemSyncMeta(meta));
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'saveSystemSyncMeta warning: %{public}s', error.message);
    }
  }

  async flushNow(): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    try {
      await this.prefs.flush();
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'flushNow warning: %{public}s', error.message);
    }
  }
}
