import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion, fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ClothingItem } from '../model/ClothingModels';
import { SavedOutfit } from '../model/OutfitModels';
import { deserializeAvatarProfile, serializeAvatarProfile } from '../model/AvatarModels';
import { WardrobeDatabase } from '../data/WardrobeDatabase';
import { PreferencesManager, UserSettings } from '../data/PreferencesManager';
import {
  AvatarRepairOutcome,
  cloneSystemSyncMeta,
  ItemRepairOutcome,
  parseThermalPreferenceSafe,
  pickLatestBackupManifest,
  repairRestoredAvatarProfile,
  repairRestoredClothingItem,
  RestoredManifestData,
  serializeSystemBackupManifest,
  SystemBackupSettingsSnapshot,
  SystemSyncMeta
} from '../data/BackupMigrationHelper';

const DOMAIN: number = 0x1002;
const TAG: string = 'EntryBackupAbility';
const APP_VERSION_NAME: string = '1.0.0';
const BACKUP_SUBDIR: string = 'backups';
const SYSTEM_MANIFEST_FILE: string = 'system_backup_manifest.json';
const AUTO_SNAPSHOT_FILE: string = 'auto_local_snapshot.json';
const MANUAL_BACKUP_FILE: string = 'wardrobe_backup.json';

interface BackupErrorInfo {
  type: string;
  errorCode: number;
  errorInfo: string;
}

/**
 * 鸿蒙原生数据备份恢复扩展能力（支持华为手机克隆 + HarmonyOS 系统整机云备份/本地备份）：
 * - 严格仅引用系统备份进程允许的轻量模块（CoreFileKit / ArkData / PerformanceAnalysisKit），不引入 UI 或相册组件
 * - onBackupEx：在系统打包前将 SQLite WAL 落盘、生成一致性数据库快照并写入全量 JSON 兜底清单，确保衣柜/穿搭/抠图/头像零丢失
 * - onRestoreEx：在新机恢复后自动执行旧版 SQLite 列迁移、快照/清单双重兜底恢复、沙箱图片路径自愈与断图降级，避免重装/换机白屏或示例数据覆盖
 */
export default class EntryBackupAbility extends BackupExtensionAbility {
  async onBackupEx(backupInfo: string): Promise<string> {
    hilog.info(DOMAIN, TAG, 'onBackupEx start, infoLen=%{public}d', backupInfo.length);
    try {
      const filesDir: string = this.context.filesDir;
      this.ensureDirExists(`${filesDir}/clothing_images`);
      this.ensureDirExists(`${filesDir}/avatar`);
      this.ensureDirExists(`${filesDir}/${BACKUP_SUBDIR}`);

      const prefs: PreferencesManager = PreferencesManager.getInstance();
      const db: WardrobeDatabase = WardrobeDatabase.getInstance();
      await prefs.reinit(this.context);
      await db.reinit(this.context);

      const settings: UserSettings = await prefs.loadSettings();
      const items: ClothingItem[] = await db.getAllClothingItems();
      const outfits: SavedOutfit[] = await db.getAllSavedOutfits();
      const now: number = Date.now();

      // 1. 生成全量 JSON 安全兜底清单（覆盖衣物、穿搭、偏好设置与真人头像配置）
      const settingsSnap: SystemBackupSettingsSnapshot = {
        offlineOnlyMode: settings.offlineOnlyMode,
        thermalPreference: settings.thermalPreference,
        cityName: settings.cityName,
        cityLatitude: settings.cityLatitude,
        cityLongitude: settings.cityLongitude,
        hasSeededDemo: settings.hasSeededDemo || items.length > 0,
        avatarProfileJson: serializeAvatarProfile(settings.avatarProfile)
      };
      const manifestJson: string = serializeSystemBackupManifest(
        items,
        outfits,
        settingsSnap,
        APP_VERSION_NAME,
        backupInfo.length > 0 ? backupInfo : 'system_backup',
        now
      );
      this.writeTextSafe(`${filesDir}/${BACKUP_SUBDIR}/${SYSTEM_MANIFEST_FILE}`, manifestJson);

      // 2. 更新并刷盘系统备份元数据（便于用户在“穿搭与离线”页查看最近系统备份时间）
      const cutoutCount: number = this.countCutoutItems(items);
      const nextMeta: SystemSyncMeta = cloneSystemSyncMeta(settings.systemSyncMeta);
      nextMeta.lastSystemBackupAt = now;
      nextMeta.lastBackupSummary = `${items.length} 件衣物（${cutoutCount} 件已抠图）· ${outfits.length} 套搭配`;
      await prefs.saveSystemSyncMeta(nextMeta);
      await prefs.flushNow();

      // 3. 将 SQLite WAL 日志刷入主库并生成单文件数据库快照，防止跨机迁移时 WAL 失步
      await db.prepareForSystemBackup();

      hilog.info(
        DOMAIN,
        TAG,
        'onBackupEx completed: items=%{public}d, outfits=%{public}d, cutouts=%{public}d',
        items.length,
        outfits.length,
        cutoutCount
      );
      return this.buildResultJson(0, '');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'onBackupEx failed: %{public}s', error.message);
      return this.buildResultJson(1, error.message);
    }
  }

  async onRestoreEx(bundleVersion: BundleVersion, restoreInfo: string): Promise<string> {
    hilog.info(
      DOMAIN,
      TAG,
      'onRestoreEx start: fromVersion=%{public}s(%{public}d), infoLen=%{public}d',
      bundleVersion.name,
      bundleVersion.code,
      restoreInfo.length
    );
    try {
      const filesDir: string = this.context.filesDir;
      this.ensureDirExists(`${filesDir}/clothing_images`);
      this.ensureDirExists(`${filesDir}/avatar`);
      this.ensureDirExists(`${filesDir}/${BACKUP_SUBDIR}`);

      const prefs: PreferencesManager = PreferencesManager.getInstance();
      const db: WardrobeDatabase = WardrobeDatabase.getInstance();
      await prefs.reinit(this.context);
      await db.reinit(this.context);

      let items: ClothingItem[] = await db.getAllClothingItems();
      let outfits: SavedOutfit[] = await db.getAllSavedOutfits();
      let settings: UserSettings = await prefs.loadSettings();
      let recoveredFromManifest: boolean = false;

      // 1. 若主库为空（例如跨设备 WAL 不兼容或旧机仅同步了快照），先尝试 RDB 快照还原
      if (items.length === 0) {
        const snapshotOk: boolean = await db.tryRestoreFromSnapshot();
        if (snapshotOk) {
          items = await db.getAllClothingItems();
          outfits = await db.getAllSavedOutfits();
        }
      }

      // 2. 若仍为空，自动从系统清单 / 本地静默自动快照 / 手动备份中择优挑选最新一份无损重建
      if (items.length === 0) {
        const manifestTexts: string[] = this.readAllAvailableManifests(filesDir);
        const manifestData: RestoredManifestData | null = pickLatestBackupManifest(manifestTexts);
        if (manifestData !== null && (manifestData.items.length > 0 || manifestData.outfits.length > 0)) {
          for (let i = 0; i < manifestData.items.length; i++) {
            await db.upsertClothingItem(manifestData.items[i]);
          }
          for (let i = 0; i < manifestData.outfits.length; i++) {
            await db.upsertSavedOutfit(manifestData.outfits[i]);
          }
          if (manifestData.settings !== null) {
            await prefs.setOfflineOnlyMode(manifestData.settings.offlineOnlyMode);
            await prefs.setThermalPreference(parseThermalPreferenceSafe(manifestData.settings.thermalPreference));
            await prefs.setSelectedCity({
              name: manifestData.settings.cityName,
              province: '',
              latitude: manifestData.settings.cityLatitude,
              longitude: manifestData.settings.cityLongitude
            });
            await prefs.saveAvatarProfile(deserializeAvatarProfile(manifestData.settings.avatarProfileJson));
          }
          items = await db.getAllClothingItems();
          outfits = await db.getAllSavedOutfits();
          settings = await prefs.loadSettings();
          recoveredFromManifest = true;
        }
      }

      // 3. 路径自愈与断图降级：规整跨机沙箱路径，抠图缺失自动降级为原图或矢量色卡，杜绝破图
      const fileExists = (relPath: string): boolean => {
        return this.sandboxFileExists(filesDir, relPath);
      };
      let repairedCount: number = 0;
      for (let i = 0; i < items.length; i++) {
        const repairRes: ItemRepairOutcome = repairRestoredClothingItem(items[i], fileExists);
        if (repairRes.modified) {
          await db.upsertClothingItem(repairRes.item);
          repairedCount += 1;
        }
      }

      const avatarRepair: AvatarRepairOutcome = repairRestoredAvatarProfile(settings.avatarProfile, fileExists);
      if (avatarRepair.modified) {
        await prefs.saveAvatarProfile(avatarRepair.profile);
      }

      // 4. 恢复成功有数据时标记已初始化，防止新机首次打开覆盖或重复插入 20 件示例衣物
      if (items.length > 0 && !settings.hasSeededDemo) {
        await prefs.setHasSeededDemo(true);
      }

      // 5. 记录本次手机克隆 / 系统云恢复摘要，展示在“穿搭与离线”页
      const now: number = Date.now();
      const nextMeta: SystemSyncMeta = cloneSystemSyncMeta(settings.systemSyncMeta);
      nextMeta.lastSystemRestoreAt = now;
      nextMeta.lastRestoreSourceVersion = bundleVersion.name.length > 0
        ? `${bundleVersion.name} (${bundleVersion.code})`
        : `${bundleVersion.code}`;
      const recoveryNote: string = recoveredFromManifest ? ' · 清单重建' : '';
      const repairNote: string = repairedCount > 0 ? ` · 自愈 ${repairedCount} 项路径` : '';
      nextMeta.lastRestoreSummary = `已恢复 ${items.length} 件衣物 · ${outfits.length} 套搭配${recoveryNote}${repairNote}`;
      await prefs.saveSystemSyncMeta(nextMeta);
      await prefs.flushNow();

      hilog.info(
        DOMAIN,
        TAG,
        'onRestoreEx completed: items=%{public}d, outfits=%{public}d, repaired=%{public}d',
        items.length,
        outfits.length,
        repairedCount
      );
      return this.buildResultJson(0, '');
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'onRestoreEx failed: %{public}s', error.message);
      return this.buildResultJson(1, error.message);
    }
  }

  private buildResultJson(errorCode: number, errorInfo: string): string {
    const result: BackupErrorInfo = {
      type: 'ErrorInfo',
      errorCode: errorCode,
      errorInfo: errorInfo
    };
    return JSON.stringify(result);
  }

  private countCutoutItems(items: ClothingItem[]): number {
    let count: number = 0;
    for (let i = 0; i < items.length; i++) {
      if (items[i].isCutout && items[i].imagePath.length > 0) {
        count += 1;
      }
    }
    return count;
  }

  private ensureDirExists(dirPath: string): void {
    try {
      if (!fileIo.accessSync(dirPath)) {
        fileIo.mkdirSync(dirPath);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'ensureDirExists warning: %{public}s', error.message);
    }
  }

  private sandboxFileExists(filesDir: string, relPath: string): boolean {
    if (relPath.length === 0 || filesDir.length === 0) {
      return false;
    }
    try {
      return fileIo.accessSync(`${filesDir}/${relPath}`);
    } catch (_err) {
      return false;
    }
  }

  private writeTextSafe(fullPath: string, content: string): void {
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(
        fullPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(file.fd, content);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'writeTextSafe warning: %{public}s', error.message);
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_err) {
          // ignore close error
        }
      }
    }
  }

  private readAllAvailableManifests(filesDir: string): string[] {
    const candidates: string[] = [
      `${filesDir}/${BACKUP_SUBDIR}/${SYSTEM_MANIFEST_FILE}`,
      `${filesDir}/${BACKUP_SUBDIR}/${AUTO_SNAPSHOT_FILE}`,
      `${filesDir}/${BACKUP_SUBDIR}/${MANUAL_BACKUP_FILE}`
    ];
    const contents: string[] = [];
    for (let i = 0; i < candidates.length; i++) {
      try {
        if (fileIo.accessSync(candidates[i])) {
          const text: string = fileIo.readTextSync(candidates[i]);
          if (text.trim().length > 0) {
            contents.push(text);
          }
        }
      } catch (_err) {
        // try next candidate
      }
    }
    return contents;
  }
}
