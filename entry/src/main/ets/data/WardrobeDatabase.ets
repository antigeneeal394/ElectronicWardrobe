import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  clampWarmthValue,
  ClothingItem
} from '../model/ClothingModels';
import { OutfitSelection, SavedOutfit } from '../model/OutfitModels';
import { WeatherInfo } from '../model/WeatherModels';
import {
  parseCategorySafe,
  parseColorSafe,
  parseLaundrySafe,
  parseSeasonSafe
} from './WardrobeSerializer';
import { deserializeWeatherInfo, serializeWeatherInfo } from '../service/WeatherParser';

const DOMAIN: number = 0x1005;
const TAG: string = 'WardrobeDatabase';

const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'electronic_wardrobe_v1.db',
  securityLevel: relationalStore.SecurityLevel.S1
};
const SNAPSHOT_DB_NAME: string = 'electronic_wardrobe_v1_backup.db';

const CREATE_CLOTHING_TABLE_SQL: string = `
  CREATE TABLE IF NOT EXISTS clothing_items (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    sub_type TEXT NOT NULL,
    warmth_value REAL NOT NULL,
    color TEXT NOT NULL,
    season TEXT NOT NULL,
    material TEXT NOT NULL,
    is_windproof INTEGER NOT NULL,
    is_waterproof INTEGER NOT NULL,
    image_path TEXT NOT NULL,
    raw_image_path TEXT NOT NULL DEFAULT '',
    is_cutout INTEGER NOT NULL DEFAULT 0,
    brand TEXT NOT NULL,
    notes TEXT NOT NULL,
    laundry_status TEXT NOT NULL,
    is_favorite INTEGER NOT NULL,
    wear_count INTEGER NOT NULL,
    last_worn_at INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
`;

const CREATE_OUTFITS_TABLE_SQL: string = `
  CREATE TABLE IF NOT EXISTS saved_outfits (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    occasion TEXT NOT NULL,
    outerwear_id TEXT NOT NULL,
    top_id TEXT NOT NULL,
    inner_id TEXT NOT NULL,
    bottom_id TEXT NOT NULL,
    shoes_id TEXT NOT NULL,
    accessory_id TEXT NOT NULL,
    total_warmth REAL NOT NULL,
    suitable_temp_min INTEGER NOT NULL,
    suitable_temp_max INTEGER NOT NULL,
    notes TEXT NOT NULL,
    is_favorite INTEGER NOT NULL,
    wear_count INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
`;

const CREATE_WEATHER_CACHE_TABLE_SQL: string = `
  CREATE TABLE IF NOT EXISTS weather_cache (
    city_name TEXT PRIMARY KEY,
    payload_json TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  )
`;

/**
 * 本地离线 SQLite (RDB) 存储层：
 * - 存储衣物目录、保暖值、自动抠图路径、已保存搭配方案与 7 天天气离线缓存
 * - 在 Previewer 或数据库初始化异常时自动优雅退化为内存存储，保证界面稳定可用
 */
export class WardrobeDatabase {
  private static instance: WardrobeDatabase | null = null;
  private store: relationalStore.RdbStore | null = null;
  private memoryItems: ClothingItem[] = [];
  private memoryOutfits: SavedOutfit[] = [];
  private memoryWeatherMap: Map<string, WeatherInfo> = new Map<string, WeatherInfo>();

  static getInstance(): WardrobeDatabase {
    if (WardrobeDatabase.instance === null) {
      WardrobeDatabase.instance = new WardrobeDatabase();
    }
    return WardrobeDatabase.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    await this.openStore(context);
  }

  async reinit(context: common.Context): Promise<void> {
    this.store = null;
    await this.openStore(context);
  }

  private async openStore(context: common.Context): Promise<void> {
    try {
      const rdbStore: relationalStore.RdbStore = await relationalStore.getRdbStore(context, STORE_CONFIG);
      await rdbStore.executeSql(CREATE_CLOTHING_TABLE_SQL);
      await rdbStore.executeSql(CREATE_OUTFITS_TABLE_SQL);
      await rdbStore.executeSql(CREATE_WEATHER_CACHE_TABLE_SQL);
      // 兼容旧版数据库：安全迁移新增的自动抠图字段
      await this.tryAddColumn(rdbStore, 'ALTER TABLE clothing_items ADD COLUMN raw_image_path TEXT NOT NULL DEFAULT ""');
      await this.tryAddColumn(rdbStore, 'ALTER TABLE clothing_items ADD COLUMN is_cutout INTEGER NOT NULL DEFAULT 0');
      this.store = rdbStore;
      hilog.info(DOMAIN, TAG, 'RDB store initialized successfully.');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'init RDB failed, falling back to memory store: %{public}s', error.message);
    }
  }

  /**
   * 手机克隆 / 系统云备份前落盘：
   * 1) 执行 SQLite WAL checkpoint 将未合并日志刷入主库
   * 2) 生成一致性单文件数据库快照，确保跨机迁移不丢数据
   */
  async prepareForSystemBackup(): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    try {
      await this.store.executeSql('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'wal_checkpoint warning: %{public}s', error.message);
    }
    try {
      await this.store.backup(SNAPSHOT_DB_NAME);
      hilog.info(DOMAIN, TAG, 'RDB backup snapshot generated: %{public}s', SNAPSHOT_DB_NAME);
      return true;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'RDB backup snapshot warning: %{public}s', error.message);
      return false;
    }
  }

  /**
   * 换机恢复异常兜底：从一致性数据库快照还原主库并补齐表结构迁移
   */
  async tryRestoreFromSnapshot(): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    try {
      await this.store.restore(SNAPSHOT_DB_NAME);
      await this.store.executeSql(CREATE_CLOTHING_TABLE_SQL);
      await this.store.executeSql(CREATE_OUTFITS_TABLE_SQL);
      await this.store.executeSql(CREATE_WEATHER_CACHE_TABLE_SQL);
      await this.tryAddColumn(this.store, 'ALTER TABLE clothing_items ADD COLUMN raw_image_path TEXT NOT NULL DEFAULT ""');
      await this.tryAddColumn(this.store, 'ALTER TABLE clothing_items ADD COLUMN is_cutout INTEGER NOT NULL DEFAULT 0');
      hilog.info(DOMAIN, TAG, 'RDB restored from snapshot successfully.');
      return true;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'tryRestoreFromSnapshot skipped/failed: %{public}s', error.message);
      return false;
    }
  }

  private async tryAddColumn(rdbStore: relationalStore.RdbStore, sql: string): Promise<void> {
    try {
      await rdbStore.executeSql(sql);
    } catch (_err) {
      // 列已存在时忽略异常
    }
  }

  isPersistentReady(): boolean {
    return this.store !== null;
  }

  private itemToBucket(item: ClothingItem): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: item.id,
      name: item.name,
      category: item.category,
      sub_type: item.subType,
      warmth_value: item.warmthValue,
      color: item.color,
      season: item.season,
      material: item.material,
      is_windproof: item.isWindproof ? 1 : 0,
      is_waterproof: item.isWaterproof ? 1 : 0,
      image_path: item.imagePath,
      raw_image_path: item.rawImagePath,
      is_cutout: item.isCutout ? 1 : 0,
      brand: item.brand,
      notes: item.notes,
      laundry_status: item.laundryStatus,
      is_favorite: item.isFavorite ? 1 : 0,
      wear_count: item.wearCount,
      last_worn_at: item.lastWornAt,
      created_at: item.createdAt,
      updated_at: item.updatedAt
    };
    return bucket;
  }

  private outfitToBucket(outfit: SavedOutfit): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: outfit.id,
      name: outfit.name,
      occasion: outfit.occasion,
      outerwear_id: outfit.selection.outerwearId,
      top_id: outfit.selection.topId,
      inner_id: outfit.selection.innerId,
      bottom_id: outfit.selection.bottomId,
      shoes_id: outfit.selection.shoesId,
      accessory_id: outfit.selection.accessoryId,
      total_warmth: outfit.totalWarmth,
      suitable_temp_min: outfit.suitableTempMin,
      suitable_temp_max: outfit.suitableTempMax,
      notes: outfit.notes,
      is_favorite: outfit.isFavorite ? 1 : 0,
      wear_count: outfit.wearCount,
      created_at: outfit.createdAt,
      updated_at: outfit.updatedAt
    };
    return bucket;
  }

  async getAllClothingItems(): Promise<ClothingItem[]> {
    if (this.store === null) {
      return this.memoryItems.map((it: ClothingItem) => it.clone());
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('clothing_items');
    predicates.orderByDesc('updated_at');
    const items: ClothingItem[] = [];
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await this.store.query(predicates);
      while (resultSet.goToNextRow()) {
        const item = new ClothingItem();
        item.id = resultSet.getString(resultSet.getColumnIndex('id'));
        item.name = resultSet.getString(resultSet.getColumnIndex('name'));
        item.category = parseCategorySafe(resultSet.getString(resultSet.getColumnIndex('category')));
        item.subType = resultSet.getString(resultSet.getColumnIndex('sub_type'));
        item.warmthValue = clampWarmthValue(resultSet.getDouble(resultSet.getColumnIndex('warmth_value')));
        item.color = parseColorSafe(resultSet.getString(resultSet.getColumnIndex('color')));
        item.season = parseSeasonSafe(resultSet.getString(resultSet.getColumnIndex('season')));
        item.material = resultSet.getString(resultSet.getColumnIndex('material'));
        item.isWindproof = resultSet.getLong(resultSet.getColumnIndex('is_windproof')) === 1;
        item.isWaterproof = resultSet.getLong(resultSet.getColumnIndex('is_waterproof')) === 1;
        item.imagePath = resultSet.getString(resultSet.getColumnIndex('image_path'));
        const rawIdx: number = resultSet.getColumnIndex('raw_image_path');
        item.rawImagePath = rawIdx >= 0 ? resultSet.getString(rawIdx) : '';
        const cutoutIdx: number = resultSet.getColumnIndex('is_cutout');
        item.isCutout = cutoutIdx >= 0 ? resultSet.getLong(cutoutIdx) === 1 : false;
        item.brand = resultSet.getString(resultSet.getColumnIndex('brand'));
        item.notes = resultSet.getString(resultSet.getColumnIndex('notes'));
        item.laundryStatus = parseLaundrySafe(resultSet.getString(resultSet.getColumnIndex('laundry_status')));
        item.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1;
        item.wearCount = resultSet.getLong(resultSet.getColumnIndex('wear_count'));
        item.lastWornAt = resultSet.getLong(resultSet.getColumnIndex('last_worn_at'));
        item.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
        item.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'));
        items.push(item);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'getAllClothingItems failed: %{public}s', error.message);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
    return items;
  }

  private safeCloseResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet === null) {
      return;
    }
    try {
      resultSet.close();
    } catch (_err) {
      // ignore close errors
    }
  }

  async upsertClothingItem(item: ClothingItem): Promise<void> {
    if (this.store === null) {
      const idx: number = this.memoryItems.findIndex((x: ClothingItem) => x.id === item.id);
      if (idx >= 0) {
        this.memoryItems[idx] = item.clone();
      } else {
        this.memoryItems.unshift(item.clone());
      }
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('clothing_items');
      predicates.equalTo('id', item.id);
      const bucket: relationalStore.ValuesBucket = this.itemToBucket(item);
      const updatedRows: number = await this.store.update(bucket, predicates);
      if (updatedRows === 0) {
        await this.store.insert('clothing_items', bucket);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'upsertClothingItem failed: %{public}s', error.message);
    }
  }

  async deleteClothingItem(itemId: string): Promise<void> {
    if (this.store === null) {
      this.memoryItems = this.memoryItems.filter((x: ClothingItem) => x.id !== itemId);
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('clothing_items');
      predicates.equalTo('id', itemId);
      await this.store.delete(predicates);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'deleteClothingItem failed: %{public}s', error.message);
    }
  }

  async getAllSavedOutfits(): Promise<SavedOutfit[]> {
    if (this.store === null) {
      return this.memoryOutfits.map((o: SavedOutfit) => o.clone());
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('saved_outfits');
    predicates.orderByDesc('updated_at');
    const outfits: SavedOutfit[] = [];
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await this.store.query(predicates);
      while (resultSet.goToNextRow()) {
        const o = new SavedOutfit();
        o.id = resultSet.getString(resultSet.getColumnIndex('id'));
        o.name = resultSet.getString(resultSet.getColumnIndex('name'));
        o.occasion = resultSet.getString(resultSet.getColumnIndex('occasion'));
        const sel = new OutfitSelection();
        sel.outerwearId = resultSet.getString(resultSet.getColumnIndex('outerwear_id'));
        sel.topId = resultSet.getString(resultSet.getColumnIndex('top_id'));
        sel.innerId = resultSet.getString(resultSet.getColumnIndex('inner_id'));
        sel.bottomId = resultSet.getString(resultSet.getColumnIndex('bottom_id'));
        sel.shoesId = resultSet.getString(resultSet.getColumnIndex('shoes_id'));
        sel.accessoryId = resultSet.getString(resultSet.getColumnIndex('accessory_id'));
        o.selection = sel;
        o.totalWarmth = resultSet.getDouble(resultSet.getColumnIndex('total_warmth'));
        o.suitableTempMin = resultSet.getLong(resultSet.getColumnIndex('suitable_temp_min'));
        o.suitableTempMax = resultSet.getLong(resultSet.getColumnIndex('suitable_temp_max'));
        o.notes = resultSet.getString(resultSet.getColumnIndex('notes'));
        o.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1;
        o.wearCount = resultSet.getLong(resultSet.getColumnIndex('wear_count'));
        o.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
        o.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'));
        outfits.push(o);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'getAllSavedOutfits failed: %{public}s', error.message);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
    return outfits;
  }

  async upsertSavedOutfit(outfit: SavedOutfit): Promise<void> {
    if (this.store === null) {
      const idx: number = this.memoryOutfits.findIndex((x: SavedOutfit) => x.id === outfit.id);
      if (idx >= 0) {
        this.memoryOutfits[idx] = outfit.clone();
      } else {
        this.memoryOutfits.unshift(outfit.clone());
      }
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('saved_outfits');
      predicates.equalTo('id', outfit.id);
      const bucket: relationalStore.ValuesBucket = this.outfitToBucket(outfit);
      const updatedRows: number = await this.store.update(bucket, predicates);
      if (updatedRows === 0) {
        await this.store.insert('saved_outfits', bucket);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'upsertSavedOutfit failed: %{public}s', error.message);
    }
  }

  async deleteSavedOutfit(outfitId: string): Promise<void> {
    if (this.store === null) {
      this.memoryOutfits = this.memoryOutfits.filter((x: SavedOutfit) => x.id !== outfitId);
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('saved_outfits');
      predicates.equalTo('id', outfitId);
      await this.store.delete(predicates);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'deleteSavedOutfit failed: %{public}s', error.message);
    }
  }

  async saveWeatherCache(weather: WeatherInfo): Promise<void> {
    const json: string = serializeWeatherInfo(weather);
    if (this.store === null) {
      this.memoryWeatherMap.set(weather.cityName, weather.clone());
      return;
    }
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('weather_cache');
      predicates.equalTo('city_name', weather.cityName);
      const bucket: relationalStore.ValuesBucket = {
        city_name: weather.cityName,
        payload_json: json,
        updated_at: weather.updatedAt
      };
      const updatedRows: number = await this.store.update(bucket, predicates);
      if (updatedRows === 0) {
        await this.store.insert('weather_cache', bucket);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'saveWeatherCache failed: %{public}s', error.message);
    }
  }

  async getWeatherCache(cityName: string): Promise<WeatherInfo | null> {
    if (this.store === null) {
      const found: WeatherInfo | undefined = this.memoryWeatherMap.get(cityName);
      return found !== undefined ? found.clone() : null;
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('weather_cache');
    predicates.equalTo('city_name', cityName);
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await this.store.query(predicates);
      if (resultSet.goToNextRow()) {
        const json: string = resultSet.getString(resultSet.getColumnIndex('payload_json'));
        return deserializeWeatherInfo(json);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'getWeatherCache warning: %{public}s', error.message);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
    return null;
  }

  async getCachedWeatherCityCount(): Promise<number> {
    if (this.store === null) {
      return this.memoryWeatherMap.size;
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('weather_cache');
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await this.store.query(predicates);
      return resultSet.rowCount;
    } catch (_err) {
      return 0;
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }
}
