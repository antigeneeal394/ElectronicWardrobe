import { cloneClothingItem, ClothingItem } from '../model/ClothingModels';
import { SavedOutfit } from '../model/OutfitModels';
import { ThermalPreference } from '../model/WeatherModels';
import {
  cloneUserAvatarProfile,
  deserializeAvatarProfile,
  serializeAvatarProfile,
  UserAvatarProfile
} from '../model/AvatarModels';
import {
  DeserializedBackup,
  deserializeWardrobeBackup,
  serializeWardrobeBackup
} from './WardrobeSerializer';

export interface SystemBackupSettingsSnapshot {
  offlineOnlyMode: boolean;
  thermalPreference: string;
  cityName: string;
  cityLatitude: number;
  cityLongitude: number;
  hasSeededDemo: boolean;
  avatarProfileJson: string;
}

export interface EmbeddedMediaAsset {
  relativePath: string;
  base64Data: string;
  byteLength: number;
}

export interface SystemBackupManifest {
  schemaVersion: number;
  appVersionName: string;
  backedUpAt: number;
  sourceInfo: string;
  itemCount: number;
  outfitCount: number;
  wardrobeBackupJson: string;
  settings: SystemBackupSettingsSnapshot;
  embeddedAssets?: EmbeddedMediaAsset[];
}

export interface RestoredManifestData {
  items: ClothingItem[];
  outfits: SavedOutfit[];
  settings: SystemBackupSettingsSnapshot | null;
  backedUpAt: number;
  appVersionName: string;
  embeddedAssets: EmbeddedMediaAsset[];
}

export interface ItemRepairOutcome {
  item: ClothingItem;
  modified: boolean;
  fallbackToRaw: boolean;
  clearedMissingImage: boolean;
}

export interface AvatarRepairOutcome {
  profile: UserAvatarProfile;
  modified: boolean;
  clearedMissingFace: boolean;
}

export class SystemSyncMeta {
  lastSystemBackupAt: number = 0;
  lastSystemRestoreAt: number = 0;
  lastBackupSummary: string = '';
  lastRestoreSummary: string = '';
  lastRestoreSourceVersion: string = '';
  lastAutoBackupAt: number = 0;
  lastAutoBackupSummary: string = '';
  lastExternalExportAt: number = 0;
  lastExternalExportSummary: string = '';

  clone(): SystemSyncMeta {
    return cloneSystemSyncMeta(this);
  }
}

export function cloneSystemSyncMeta(src: SystemSyncMeta): SystemSyncMeta {
  const copy = new SystemSyncMeta();
  copy.lastSystemBackupAt = src.lastSystemBackupAt;
  copy.lastSystemRestoreAt = src.lastSystemRestoreAt;
  copy.lastBackupSummary = src.lastBackupSummary;
  copy.lastRestoreSummary = src.lastRestoreSummary;
  copy.lastRestoreSourceVersion = src.lastRestoreSourceVersion;
  copy.lastAutoBackupAt = src.lastAutoBackupAt;
  copy.lastAutoBackupSummary = src.lastAutoBackupSummary;
  copy.lastExternalExportAt = src.lastExternalExportAt;
  copy.lastExternalExportSummary = src.lastExternalExportSummary;
  return copy;
}

interface SerializedSystemSyncMeta {
  lastSystemBackupAt: number;
  lastSystemRestoreAt: number;
  lastBackupSummary: string;
  lastRestoreSummary: string;
  lastRestoreSourceVersion: string;
  lastAutoBackupAt?: number;
  lastAutoBackupSummary?: string;
  lastExternalExportAt?: number;
  lastExternalExportSummary?: string;
}

export function serializeSystemSyncMeta(meta: SystemSyncMeta): string {
  const payload: SerializedSystemSyncMeta = {
    lastSystemBackupAt: meta.lastSystemBackupAt,
    lastSystemRestoreAt: meta.lastSystemRestoreAt,
    lastBackupSummary: meta.lastBackupSummary,
    lastRestoreSummary: meta.lastRestoreSummary,
    lastRestoreSourceVersion: meta.lastRestoreSourceVersion,
    lastAutoBackupAt: meta.lastAutoBackupAt,
    lastAutoBackupSummary: meta.lastAutoBackupSummary,
    lastExternalExportAt: meta.lastExternalExportAt,
    lastExternalExportSummary: meta.lastExternalExportSummary
  };
  return JSON.stringify(payload);
}

export function deserializeSystemSyncMeta(jsonText: string): SystemSyncMeta {
  const meta = new SystemSyncMeta();
  if (jsonText.trim().length === 0) {
    return meta;
  }
  try {
    const raw: SerializedSystemSyncMeta = JSON.parse(jsonText) as SerializedSystemSyncMeta;
    meta.lastSystemBackupAt = raw.lastSystemBackupAt ?? 0;
    meta.lastSystemRestoreAt = raw.lastSystemRestoreAt ?? 0;
    meta.lastBackupSummary = raw.lastBackupSummary ?? '';
    meta.lastRestoreSummary = raw.lastRestoreSummary ?? '';
    meta.lastRestoreSourceVersion = raw.lastRestoreSourceVersion ?? '';
    meta.lastAutoBackupAt = raw.lastAutoBackupAt ?? 0;
    meta.lastAutoBackupSummary = raw.lastAutoBackupSummary ?? '';
    meta.lastExternalExportAt = raw.lastExternalExportAt ?? 0;
    meta.lastExternalExportSummary = raw.lastExternalExportSummary ?? '';
  } catch (_err) {
    return new SystemSyncMeta();
  }
  return meta;
}

export function parseThermalPreferenceSafe(raw: string): ThermalPreference {
  if (raw === ThermalPreference.FEEL_COLD) {
    return ThermalPreference.FEEL_COLD;
  }
  if (raw === ThermalPreference.FEEL_WARM) {
    return ThermalPreference.FEEL_WARM;
  }
  return ThermalPreference.STANDARD;
}

/**
 * 将跨机迁移/旧版本中可能携带沙箱绝对前缀的图片路径统一规整为安全相对路径（如 clothing_images/xxx.png 或 avatar/xxx.png）。
 * 防止换机后旧设备沙箱路径前缀差异导致图片失效，同时拦截 ../ 越权路径。
 */
export function normalizeSandboxRelativePath(rawPath: string): string {
  const trimmed: string = rawPath.trim();
  if (trimmed.length === 0) {
    return '';
  }
  if (trimmed.includes('..')) {
    return '';
  }
  const knownMarkers: string[] = [
    '/clothing_images/',
    '/avatar/',
    '/backups/'
  ];
  for (let i = 0; i < knownMarkers.length; i++) {
    const marker: string = knownMarkers[i];
    const idx: number = trimmed.lastIndexOf(marker);
    if (idx >= 0) {
      return trimmed.substring(idx + 1);
    }
  }
  if (trimmed.startsWith('clothing_images/') || trimmed.startsWith('avatar/') || trimmed.startsWith('backups/')) {
    return trimmed;
  }
  const filesIdx: number = trimmed.lastIndexOf('/files/');
  if (filesIdx >= 0) {
    return trimmed.substring(filesIdx + 7);
  }
  if (trimmed.startsWith('/')) {
    return '';
  }
  return trimmed;
}

/**
 * 换机克隆 / 云备份恢复后的单件衣物路径自愈：
 * - 统一规整沙箱相对路径
 * - 若透明抠图缺失但原图存在，自动降级为原图展示（isCutout = false），避免卡片空白
 * - 若均缺失，清空路径回退到精美矢量色卡，杜绝破图
 */
export function repairRestoredClothingItem(
  item: ClothingItem,
  fileExists: (relPath: string) => boolean
): ItemRepairOutcome {
  const repaired: ClothingItem = cloneClothingItem(item);
  const normImage: string = normalizeSandboxRelativePath(repaired.imagePath);
  const normRaw: string = normalizeSandboxRelativePath(repaired.rawImagePath);

  let modified: boolean = normImage !== repaired.imagePath || normRaw !== repaired.rawImagePath;
  let fallbackToRaw: boolean = false;
  let clearedMissingImage: boolean = false;

  repaired.imagePath = normImage;
  repaired.rawImagePath = normRaw;

  const hasImageFile: boolean = repaired.imagePath.length > 0 && fileExists(repaired.imagePath);
  const hasRawFile: boolean = repaired.rawImagePath.length > 0 && fileExists(repaired.rawImagePath);

  if (repaired.rawImagePath.length > 0 && !hasRawFile) {
    repaired.rawImagePath = '';
    modified = true;
  }

  if (repaired.imagePath.length > 0 && !hasImageFile) {
    if (hasRawFile) {
      repaired.imagePath = repaired.rawImagePath;
      repaired.isCutout = false;
      fallbackToRaw = true;
      modified = true;
    } else {
      repaired.imagePath = '';
      repaired.isCutout = false;
      clearedMissingImage = true;
      modified = true;
    }
  }

  if (repaired.imagePath.length === 0 && repaired.isCutout) {
    repaired.isCutout = false;
    modified = true;
  }

  return {
    item: repaired,
    modified: modified,
    fallbackToRaw: fallbackToRaw,
    clearedMissingImage: clearedMissingImage
  };
}

/**
 * 换机克隆 / 云备份恢复后的真人头像路径自愈
 */
export function repairRestoredAvatarProfile(
  profile: UserAvatarProfile,
  fileExists: (relPath: string) => boolean
): AvatarRepairOutcome {
  const repaired: UserAvatarProfile = cloneUserAvatarProfile(profile);
  const normFace: string = normalizeSandboxRelativePath(repaired.faceCutoutPath);
  const normRaw: string = normalizeSandboxRelativePath(repaired.rawPortraitPath);

  let modified: boolean = normFace !== repaired.faceCutoutPath || normRaw !== repaired.rawPortraitPath;
  let clearedMissingFace: boolean = false;

  repaired.faceCutoutPath = normFace;
  repaired.rawPortraitPath = normRaw;

  if (repaired.faceCutoutPath.length > 0 && !fileExists(repaired.faceCutoutPath)) {
    repaired.faceCutoutPath = '';
    repaired.cutoutEngine = '';
    clearedMissingFace = true;
    modified = true;
  }
  if (repaired.rawPortraitPath.length > 0 && !fileExists(repaired.rawPortraitPath)) {
    repaired.rawPortraitPath = '';
    modified = true;
  }

  return {
    profile: repaired,
    modified: modified,
    clearedMissingFace: clearedMissingFace
  };
}

/**
 * 校验相对路径是否严格位于受控的衣物/头像沙箱目录内（仅允许一级安全文件名，阻断越权写入）
 */
export function isSafeMediaRelativePath(relPath: string): boolean {
  const norm: string = normalizeSandboxRelativePath(relPath);
  if (norm.length === 0 || norm.includes('..')) {
    return false;
  }
  const inAllowedDir: boolean = norm.startsWith('clothing_images/') || norm.startsWith('avatar/');
  if (!inAllowedDir) {
    return false;
  }
  const slashIdx: number = norm.indexOf('/');
  const lastSlashIdx: number = norm.lastIndexOf('/');
  if (slashIdx <= 0 || slashIdx !== lastSlashIdx) {
    return false;
  }
  const fileName: string = norm.substring(slashIdx + 1);
  return fileName.length > 0 && !fileName.startsWith('.');
}

/**
 * 收集便携导出包需要内嵌的沙箱图片相对路径：
 * 优先保留真人抠脸头像与衣物主展示图（透明抠图），其次再打包原图，确保触达体积上限时优先保全展示图。
 */
export function collectBackupImagePaths(items: ClothingItem[], avatar: UserAvatarProfile): string[] {
  const seen: Set<string> = new Set<string>();
  const ordered: string[] = [];

  const pushIfSafe = (rawPath: string): void => {
    const norm: string = normalizeSandboxRelativePath(rawPath);
    if (isSafeMediaRelativePath(norm) && !seen.has(norm)) {
      seen.add(norm);
      ordered.push(norm);
    }
  };

  pushIfSafe(avatar.faceCutoutPath);
  for (let i = 0; i < items.length; i++) {
    pushIfSafe(items[i].imagePath);
  }
  pushIfSafe(avatar.rawPortraitPath);
  for (let i = 0; i < items.length; i++) {
    pushIfSafe(items[i].rawImagePath);
  }
  return ordered;
}

/**
 * 生成导出到系统文件管理器的标准备份文件名（含时间戳，便于识别多个版本）
 */
export function buildBackupExportFileName(ts: number): string {
  const d = new Date(ts > 0 ? ts : Date.now());
  const y: number = d.getFullYear();
  const m: string = (d.getMonth() + 1).toString().padStart(2, '0');
  const day: string = d.getDate().toString().padStart(2, '0');
  const hh: string = d.getHours().toString().padStart(2, '0');
  const mm: string = d.getMinutes().toString().padStart(2, '0');
  return `暖衣阁备份_${y}${m}${day}_${hh}${mm}.json`;
}

/**
 * 序列化面向手机克隆与系统整机云备份的统一安全快照清单（Schema v3）
 */
export function serializeSystemBackupManifest(
  items: ClothingItem[],
  outfits: SavedOutfit[],
  settings: SystemBackupSettingsSnapshot,
  appVersionName: string,
  sourceInfo: string,
  backedUpAt: number
): string {
  const manifest: SystemBackupManifest = {
    schemaVersion: 3,
    appVersionName: appVersionName,
    backedUpAt: backedUpAt,
    sourceInfo: sourceInfo,
    itemCount: items.length,
    outfitCount: outfits.length,
    wardrobeBackupJson: serializeWardrobeBackup(items, outfits),
    settings: settings
  };
  return JSON.stringify(manifest);
}

/**
 * 序列化可导出到外部文件管理器的单文件完整备份包（Schema v4，内嵌 Base64 抠图与头像图片资产）
 */
export function serializePortableBackupBundle(
  items: ClothingItem[],
  outfits: SavedOutfit[],
  settings: SystemBackupSettingsSnapshot,
  embeddedAssets: EmbeddedMediaAsset[],
  appVersionName: string,
  sourceInfo: string,
  backedUpAt: number
): string {
  const safeAssets: EmbeddedMediaAsset[] = [];
  for (let i = 0; i < embeddedAssets.length; i++) {
    const a: EmbeddedMediaAsset = embeddedAssets[i];
    const normPath: string = normalizeSandboxRelativePath(a.relativePath);
    if (isSafeMediaRelativePath(normPath) && a.base64Data.length > 0) {
      safeAssets.push({
        relativePath: normPath,
        base64Data: a.base64Data,
        byteLength: a.byteLength
      });
    }
  }
  const manifest: SystemBackupManifest = {
    schemaVersion: 4,
    appVersionName: appVersionName,
    backedUpAt: backedUpAt,
    sourceInfo: sourceInfo,
    itemCount: items.length,
    outfitCount: outfits.length,
    wardrobeBackupJson: serializeWardrobeBackup(items, outfits),
    settings: settings,
    embeddedAssets: safeAssets
  };
  return JSON.stringify(manifest);
}

/**
 * 反序列化备份清单（兼容 Schema v4 外部便携包、v3 整机/自动快照以及旧版 v1/v2 手动备份 JSON）
 */
export function deserializeSystemBackupManifest(jsonText: string): RestoredManifestData | null {
  if (jsonText.trim().length === 0) {
    return null;
  }
  try {
    const parsed: SystemBackupManifest = JSON.parse(jsonText) as SystemBackupManifest;
    if (typeof parsed.wardrobeBackupJson === 'string' && parsed.wardrobeBackupJson.length > 0) {
      const inner: DeserializedBackup | null = deserializeWardrobeBackup(parsed.wardrobeBackupJson);
      if (inner === null) {
        return null;
      }
      let safeSettings: SystemBackupSettingsSnapshot | null = null;
      if (parsed.settings !== undefined && parsed.settings !== null) {
        // 校验头像 JSON 可正常解析
        const avatarObj: UserAvatarProfile = deserializeAvatarProfile(parsed.settings.avatarProfileJson ?? '');
        safeSettings = {
          offlineOnlyMode: parsed.settings.offlineOnlyMode ?? false,
          thermalPreference: parseThermalPreferenceSafe(parsed.settings.thermalPreference ?? ''),
          cityName: parsed.settings.cityName ?? '北京',
          cityLatitude: typeof parsed.settings.cityLatitude === 'number' ? parsed.settings.cityLatitude : 39.9042,
          cityLongitude: typeof parsed.settings.cityLongitude === 'number' ? parsed.settings.cityLongitude : 116.4074,
          hasSeededDemo: parsed.settings.hasSeededDemo ?? true,
          avatarProfileJson: serializeAvatarProfile(avatarObj)
        };
      }
      const safeAssets: EmbeddedMediaAsset[] = [];
      if (Array.isArray(parsed.embeddedAssets)) {
        for (let i = 0; i < parsed.embeddedAssets.length; i++) {
          const rawAsset: EmbeddedMediaAsset = parsed.embeddedAssets[i];
          if (rawAsset === undefined || rawAsset === null) {
            continue;
          }
          const normPath: string = normalizeSandboxRelativePath(rawAsset.relativePath ?? '');
          const b64: string = typeof rawAsset.base64Data === 'string' ? rawAsset.base64Data : '';
          if (isSafeMediaRelativePath(normPath) && b64.length > 0) {
            safeAssets.push({
              relativePath: normPath,
              base64Data: b64,
              byteLength: typeof rawAsset.byteLength === 'number' ? rawAsset.byteLength : 0
            });
          }
        }
      }
      return {
        items: inner.items,
        outfits: inner.outfits,
        settings: safeSettings,
        backedUpAt: parsed.backedUpAt ?? 0,
        appVersionName: parsed.appVersionName ?? '',
        embeddedAssets: safeAssets
      };
    }

    // 向下兼容：若是旧版 v1/v2 手动导出 JSON 也可直接恢复
    const legacy: DeserializedBackup | null = deserializeWardrobeBackup(jsonText);
    if (legacy !== null) {
      return {
        items: legacy.items,
        outfits: legacy.outfits,
        settings: null,
        backedUpAt: 0,
        appVersionName: '',
        embeddedAssets: []
      };
    }
    return null;
  } catch (_err) {
    return null;
  }
}

/**
 * 从多份本地候选快照（自动快照 / 系统清单 / 手动沙箱副本）中择优挑出时间戳最新的有效备份
 */
export function pickLatestBackupManifest(candidates: string[]): RestoredManifestData | null {
  let best: RestoredManifestData | null = null;
  for (let i = 0; i < candidates.length; i++) {
    const parsed: RestoredManifestData | null = deserializeSystemBackupManifest(candidates[i]);
    if (parsed === null) {
      continue;
    }
    if (best === null || parsed.backedUpAt > best.backedUpAt) {
      best = parsed;
    }
  }
  return best;
}

export function formatSyncTimestamp(ts: number): string {
  if (ts <= 0) {
    return '尚未触发';
  }
  const d = new Date(ts);
  const y: number = d.getFullYear();
  const m: string = (d.getMonth() + 1).toString().padStart(2, '0');
  const day: string = d.getDate().toString().padStart(2, '0');
  const hh: string = d.getHours().toString().padStart(2, '0');
  const mm: string = d.getMinutes().toString().padStart(2, '0');
  return `${y}-${m}-${day} ${hh}:${mm}`;
}
