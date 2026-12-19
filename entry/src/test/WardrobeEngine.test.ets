import { describe, it, expect } from '@ohos/hypium';
import {
  ClothingItem,
  LaundryStatus
} from '../main/ets/model/ClothingModels';
import {
  OutfitLockState,
  OutfitSelection,
  RecommendedOutfit,
  ThermalComfortLevel
} from '../main/ets/model/OutfitModels';
import {
  createWeatherFromPreset,
  OFFLINE_CITY_CATALOG,
  OFFLINE_WEATHER_PRESETS,
  ThermalPreference,
  WeatherInfo,
  WeatherSource
} from '../main/ets/model/WeatherModels';
import {
  calculateOutfitWarmth,
  calculateTargetWarmth,
  evaluateOutfitForWeather
} from '../main/ets/engine/WarmthCalculator';
import {
  recommendOutfits,
  resolveSelectionItems,
  shuffleOutfit
} from '../main/ets/engine/OutfitRecommender';
import { createDemoSavedOutfits, createDemoWardrobeItems } from '../main/ets/data/SeedData';
import {
  deserializeWardrobeBackup,
  serializeWardrobeBackup
} from '../main/ets/data/WardrobeSerializer';
import {
  parseOpenMeteoResponse,
  resolveOfflineCachedWeatherForToday
} from '../main/ets/service/WeatherParser';
import {
  BodyStyle,
  clampFaceOffsetY,
  clampFaceScale,
  deserializeAvatarProfile,
  serializeAvatarProfile,
  StageBackdrop,
  UserAvatarProfile
} from '../main/ets/model/AvatarModels';
import {
  applyHeadAndChinMaskRgba,
  BackgroundRemovalResult,
  computeFaceCropRect,
  computeOpaqueBoundingBox,
  computeTargetDecodeSize,
  PixelRect,
  PixelSize,
  removeSolidBackgroundRgba,
  translateCropRectToSubImage
} from '../main/ets/engine/CutoutProcessor';
import {
  AvatarRepairOutcome,
  buildBackupExportFileName,
  collectBackupImagePaths,
  deserializeSystemBackupManifest,
  deserializeSystemSyncMeta,
  EmbeddedMediaAsset,
  formatSyncTimestamp,
  isSafeMediaRelativePath,
  ItemRepairOutcome,
  normalizeSandboxRelativePath,
  pickLatestBackupManifest,
  repairRestoredAvatarProfile,
  repairRestoredClothingItem,
  RestoredManifestData,
  serializePortableBackupBundle,
  serializeSystemBackupManifest,
  serializeSystemSyncMeta,
  SystemBackupSettingsSnapshot,
  SystemSyncMeta
} from '../main/ets/data/BackupMigrationHelper';

export default function wardrobeEngineTest(): void {
  describe('WardrobeThermalAndOfflineEngineTest', () => {
    it('calculates_target_warmth_monotonically_with_temperature', 0, () => {
      const summer: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[0], OFFLINE_CITY_CATALOG[0]);
      const autumn: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[2], OFFLINE_CITY_CATALOG[0]);
      const snow: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[5], OFFLINE_CITY_CATALOG[0]);

      const wSummer: number = calculateTargetWarmth(summer, ThermalPreference.STANDARD);
      const wAutumn: number = calculateTargetWarmth(autumn, ThermalPreference.STANDARD);
      const wSnow: number = calculateTargetWarmth(snow, ThermalPreference.STANDARD);

      expect(wSummer < wAutumn).assertTrue();
      expect(wAutumn < wSnow).assertTrue();
      expect(calculateTargetWarmth(autumn, ThermalPreference.FEEL_COLD) > wAutumn).assertTrue();
      expect(calculateTargetWarmth(autumn, ThermalPreference.FEEL_WARM) < wAutumn).assertTrue();
    });

    it('recommends_appropriate_outfits_for_summer_rain_and_snow', 0, () => {
      const items: ClothingItem[] = createDemoWardrobeItems();
      const summer: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[0], OFFLINE_CITY_CATALOG[0]);
      const snow: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[5], OFFLINE_CITY_CATALOG[0]);

      const summerRecs: RecommendedOutfit[] = recommendOutfits(items, summer, ThermalPreference.STANDARD, 3);
      const snowRecs: RecommendedOutfit[] = recommendOutfits(items, snow, ThermalPreference.STANDARD, 3);

      expect(summerRecs.length > 0).assertTrue();
      expect(snowRecs.length > 0).assertTrue();
      expect(summerRecs[0].totalWarmth < 8.0).assertTrue();
      expect(snowRecs[0].totalWarmth > 18.0).assertTrue();
      expect(snowRecs[0].comfortLevel).assertEqual(ThermalComfortLevel.IDEAL);
    });

    it('respects_locked_slots_during_shuffle', 0, () => {
      const items: ClothingItem[] = createDemoWardrobeItems();
      const weather: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[2], OFFLINE_CITY_CATALOG[0]);
      const sel = new OutfitSelection();
      sel.outerwearId = 'seed_outer_3';
      sel.topId = 'seed_top_2';
      sel.bottomId = 'seed_bottom_2';
      sel.shoesId = 'seed_shoes_2';

      const locks = new OutfitLockState();
      locks.outerwearLocked = true;
      locks.shoesLocked = true;

      const shuffled: OutfitSelection = shuffleOutfit(items, sel, locks, weather, ThermalPreference.STANDARD, true);
      expect(shuffled.outerwearId).assertEqual('seed_outer_3');
      expect(shuffled.shoesId).assertEqual('seed_shoes_2');
    });

    it('supports_layering_bonus_and_offline_backup_roundtrip', 0, () => {
      const items: ClothingItem[] = createDemoWardrobeItems();
      items[0].imagePath = 'clothing_images/cutout_demo.png';
      items[0].rawImagePath = 'clothing_images/raw_demo.jpg';
      items[0].isCutout = true;
      const outfits = createDemoSavedOutfits(items);
      const winterChosen: ClothingItem[] = resolveSelectionItems(outfits[1].selection, items);
      const breakdown = calculateOutfitWarmth(winterChosen);
      expect(breakdown.layerBonus).assertEqual(1.0);

      const ev = evaluateOutfitForWeather(
        winterChosen,
        createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[5], OFFLINE_CITY_CATALOG[0]),
        ThermalPreference.STANDARD
      );
      expect(ev.totalWarmth).assertEqual(breakdown.totalWarmth);

      const json: string = serializeWardrobeBackup(items, outfits);
      const restored = deserializeWardrobeBackup(json);
      expect(restored !== null).assertTrue();
      if (restored !== null) {
        expect(restored.items.length).assertEqual(items.length);
        expect(restored.outfits.length).assertEqual(outfits.length);
        expect(restored.items[0].rawImagePath).assertEqual('clothing_images/raw_demo.jpg');
        expect(restored.items[0].isCutout).assertTrue();
      }
    });

    it('aligns_cached_7day_forecast_for_offline_today_and_skips_washing', 0, () => {
      const sampleJson: string =
        '{"current":{"temperature_2m":15.2,"apparent_temperature":14.0,"relative_humidity_2m":55,"weather_code":2,"wind_speed_10m":12.4},' +
        '"daily":{"time":["2026-12-18","2026-12-19","2026-12-20"],"weather_code":[2,61,73],' +
        '"temperature_2m_max":[18,11,2],"temperature_2m_min":[9,6,-5],' +
        '"precipitation_probability_max":[15,85,75],"wind_speed_10m_max":[14,20,26]}}';

      const parsed: WeatherInfo | null = parseOpenMeteoResponse(sampleJson, OFFLINE_CITY_CATALOG[0], 1700000000000);
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        const offlineDay2: WeatherInfo = resolveOfflineCachedWeatherForToday(parsed, '2026-12-19');
        expect(offlineDay2.source).assertEqual(WeatherSource.CACHED_FORECAST);
        expect(offlineDay2.tempMin).assertEqual(6);
        expect(offlineDay2.tempMax).assertEqual(11);
      }

      const items: ClothingItem[] = createDemoWardrobeItems();
      for (let i = 0; i < items.length; i++) {
        if (items[i].id === 'seed_outer_5') {
          items[i].laundryStatus = LaundryStatus.WASHING;
        }
      }
      const snow: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[5], OFFLINE_CITY_CATALOG[0]);
      const recs: RecommendedOutfit[] = recommendOutfits(items, snow, ThermalPreference.STANDARD, 2);
      expect(recs.length > 0).assertTrue();
      expect(recs[0].selection.outerwearId !== 'seed_outer_5').assertTrue();
    });

    it('serializes_avatar_profile_and_clamps_face_transforms', 0, () => {
      expect(clampFaceScale(2.5)).assertEqual(1.3);
      expect(clampFaceScale(0.2)).assertEqual(0.8);
      expect(clampFaceOffsetY(40)).assertEqual(16);
      expect(clampFaceOffsetY(-40)).assertEqual(-16);

      const profile = new UserAvatarProfile();
      profile.faceCutoutPath = 'avatar/face_cutout_1.png';
      profile.rawPortraitPath = 'avatar/portrait_1.jpg';
      profile.faceScale = 1.15;
      profile.faceOffsetY = -6;
      profile.bodyStyle = BodyStyle.TALL;
      profile.backdrop = StageBackdrop.SOFT_SAGE;

      const restored: UserAvatarProfile = deserializeAvatarProfile(serializeAvatarProfile(profile));
      expect(restored.faceCutoutPath).assertEqual('avatar/face_cutout_1.png');
      expect(restored.faceScale).assertEqual(1.15);
      expect(restored.faceOffsetY).assertEqual(-6);
      expect(restored.bodyStyle).assertEqual(BodyStyle.TALL);
      expect(restored.backdrop).assertEqual(StageBackdrop.SOFT_SAGE);
    });

    it('extracts_garment_foreground_and_applies_head_cutout_mask', 0, () => {
      const scaled: PixelSize = computeTargetDecodeSize(3000, 1500, 768);
      expect(scaled.width).assertEqual(768);
      expect(scaled.height).assertEqual(384);

      const faceCrop: PixelRect = computeFaceCropRect(800, 1000, 300, 260, 200, 220, true);
      expect(faceCrop.x < 300).assertTrue();
      expect(faceCrop.y < 260).assertTrue();
      expect(faceCrop.width > 200).assertTrue();

      const alignedSub: PixelRect = translateCropRectToSubImage(faceCrop, 800, 1000, 500, 850, 150, 100);
      expect(alignedSub.x).assertEqual(faceCrop.x - 150);
      expect(alignedSub.y).assertEqual(faceCrop.y - 100);

      // Build 40x40 image: white background + dark jacket centered with white logo inside
      const w: number = 40;
      const h: number = 40;
      const rgba = new Uint8Array(w * h * 4);
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const p: number = (y * w + x) * 4;
          const insideGarment: boolean = x >= 10 && x < 30 && y >= 8 && y < 32;
          const insideLogo: boolean = x >= 18 && x < 22 && y >= 18 && y < 22;
          if (insideGarment && !insideLogo) {
            rgba[p] = 45;
            rgba[p + 1] = 70;
            rgba[p + 2] = 110;
          } else {
            rgba[p] = 248;
            rgba[p + 1] = 248;
            rgba[p + 2] = 246;
          }
          rgba[p + 3] = 255;
        }
      }

      const bgRes: BackgroundRemovalResult = removeSolidBackgroundRgba(rgba, w, h, 36);
      expect(bgRes.applied).assertTrue();
      expect(rgba[3]).assertEqual(0); // outer corner removed
      expect(rgba[(20 * w + 20) * 4 + 3]).assertEqual(255); // interior white highlight preserved!
      expect(bgRes.bounds.width < w).assertTrue();

      // Head & chin mask cuts bottom corners while preserving center face
      const faceBuf = new Uint8Array(w * h * 4);
      for (let i = 0; i < w * h; i++) {
        faceBuf[i * 4] = 210;
        faceBuf[i * 4 + 1] = 165;
        faceBuf[i * 4 + 2] = 140;
        faceBuf[i * 4 + 3] = 255;
      }
      const headBounds: PixelRect = applyHeadAndChinMaskRgba(faceBuf, w, h, true, 36);
      expect(faceBuf[((h - 1) * w + 0) * 4 + 3]).assertEqual(0);
      expect(faceBuf[(Math.floor(h / 2) * w + Math.floor(w / 2)) * 4 + 3]).assertEqual(255);
      const tight: PixelRect = computeOpaqueBoundingBox(faceBuf, w, h, 16, 0.02);
      expect(tight.width).assertEqual(headBounds.width);
    });

    it('normalizes_paths_repairs_restored_items_and_roundtrips_system_backup_manifest', 0, () => {
      expect(normalizeSandboxRelativePath('/data/storage/el2/base/haps/entry/files/clothing_images/cut_1.png'))
        .assertEqual('clothing_images/cut_1.png');
      expect(normalizeSandboxRelativePath('file://docs/avatar/face_9.png')).assertEqual('avatar/face_9.png');
      expect(normalizeSandboxRelativePath('../etc/passwd')).assertEqual('');

      const items: ClothingItem[] = createDemoWardrobeItems();
      const outfits = createDemoSavedOutfits(items);

      // Cutout missing -> falls back cleanly to raw photo with isCutout = false
      const itemA: ClothingItem = items[0].clone();
      itemA.imagePath = '/data/storage/el2/base/haps/entry/files/clothing_images/cut_missing.png';
      itemA.rawImagePath = '/data/storage/el2/base/haps/entry/files/clothing_images/raw_ok.jpg';
      itemA.isCutout = true;
      const repA: ItemRepairOutcome = repairRestoredClothingItem(itemA, (p: string) => p === 'clothing_images/raw_ok.jpg');
      expect(repA.modified).assertTrue();
      expect(repA.fallbackToRaw).assertTrue();
      expect(repA.item.imagePath).assertEqual('clothing_images/raw_ok.jpg');
      expect(repA.item.isCutout).assertFalse();

      // Both missing -> clears image path to fall back to vector color card
      const itemB: ClothingItem = items[1].clone();
      itemB.imagePath = 'clothing_images/missing.png';
      itemB.rawImagePath = 'clothing_images/missing_raw.jpg';
      itemB.isCutout = true;
      const repB: ItemRepairOutcome = repairRestoredClothingItem(itemB, (_p: string) => false);
      expect(repB.clearedMissingImage).assertTrue();
      expect(repB.item.imagePath).assertEqual('');
      expect(repB.item.isCutout).assertFalse();

      // Avatar missing face cutout -> clears face path while preserving bodyStyle & backdrop
      const avatar = new UserAvatarProfile();
      avatar.faceCutoutPath = '/data/storage/el2/base/files/avatar/face_gone.png';
      avatar.bodyStyle = BodyStyle.TALL;
      avatar.backdrop = StageBackdrop.SOFT_SAGE;
      const avatarRep: AvatarRepairOutcome = repairRestoredAvatarProfile(avatar, (_p: string) => false);
      expect(avatarRep.clearedMissingFace).assertTrue();
      expect(avatarRep.profile.faceCutoutPath).assertEqual('');
      expect(avatarRep.profile.bodyStyle).assertEqual(BodyStyle.TALL);
      expect(avatarRep.profile.backdrop).assertEqual(StageBackdrop.SOFT_SAGE);

      // Schema v3 manifest round-trip
      const snap: SystemBackupSettingsSnapshot = {
        offlineOnlyMode: true,
        thermalPreference: ThermalPreference.FEEL_COLD,
        cityName: '上海',
        cityLatitude: 31.2304,
        cityLongitude: 121.4737,
        hasSeededDemo: true,
        avatarProfileJson: serializeAvatarProfile(avatar)
      };
      const manifestJson: string = serializeSystemBackupManifest(items, outfits, snap, '1.0.0', 'phone_clone', 1735000000000);
      const restored: RestoredManifestData | null = deserializeSystemBackupManifest(manifestJson);
      expect(restored !== null).assertTrue();
      if (restored !== null) {
        expect(restored.items.length).assertEqual(items.length);
        expect(restored.outfits.length).assertEqual(outfits.length);
        expect(restored.settings !== null).assertTrue();
        if (restored.settings !== null) {
          expect(restored.settings.cityName).assertEqual('上海');
          expect(restored.settings.offlineOnlyMode).assertTrue();
        }
      }

      // SystemSyncMeta round-trip + timestamp formatting
      const meta = new SystemSyncMeta();
      meta.lastSystemBackupAt = 1735000000000;
      meta.lastBackupSummary = '20 件衣物 · 3 套搭配';
      meta.lastAutoBackupAt = 1735000050000;
      meta.lastAutoBackupSummary = '20 件衣物（1 件已抠图）· 3 套搭配';
      meta.lastExternalExportAt = 1735000090000;
      meta.lastExternalExportSummary = '20 件衣物 · 内嵌 2 张图';
      const restoredMeta: SystemSyncMeta = deserializeSystemSyncMeta(serializeSystemSyncMeta(meta));
      expect(restoredMeta.lastSystemBackupAt).assertEqual(1735000000000);
      expect(restoredMeta.lastAutoBackupAt).assertEqual(1735000050000);
      expect(restoredMeta.lastExternalExportAt).assertEqual(1735000090000);
      expect(formatSyncTimestamp(0)).assertEqual('尚未触发');
    });

    it('packs_and_restores_v4_portable_backup_bundle_and_picks_latest_snapshot', 0, () => {
      expect(isSafeMediaRelativePath('clothing_images/cutout_1.png')).assertTrue();
      expect(isSafeMediaRelativePath('avatar/face_1.png')).assertTrue();
      expect(isSafeMediaRelativePath('backups/system_backup_manifest.json')).assertFalse();
      expect(isSafeMediaRelativePath('clothing_images/nested/a.png')).assertFalse();
      expect(isSafeMediaRelativePath('../avatar/face_1.png')).assertFalse();

      const items: ClothingItem[] = createDemoWardrobeItems();
      items[0].imagePath = 'clothing_images/cut_1.png';
      items[0].rawImagePath = 'clothing_images/raw_1.jpg';
      items[0].isCutout = true;
      const outfits = createDemoSavedOutfits(items);

      const avatar = new UserAvatarProfile();
      avatar.faceCutoutPath = 'avatar/face_1.png';
      avatar.rawPortraitPath = 'avatar/portrait_1.jpg';

      // Priority order: face cutout -> garment display images -> raw portrait -> garment raw images
      const paths: string[] = collectBackupImagePaths(items, avatar);
      expect(paths.length).assertEqual(4);
      expect(paths[0]).assertEqual('avatar/face_1.png');
      expect(paths[1]).assertEqual('clothing_images/cut_1.png');
      expect(paths[2]).assertEqual('avatar/portrait_1.jpg');
      expect(paths[3]).assertEqual('clothing_images/raw_1.jpg');

      const fileName: string = buildBackupExportFileName(1735012345000);
      expect(fileName.startsWith('暖衣阁备份_')).assertTrue();
      expect(fileName.endsWith('.json')).assertTrue();

      const snap: SystemBackupSettingsSnapshot = {
        offlineOnlyMode: false,
        thermalPreference: ThermalPreference.STANDARD,
        cityName: '杭州',
        cityLatitude: 30.2741,
        cityLongitude: 120.1551,
        hasSeededDemo: true,
        avatarProfileJson: serializeAvatarProfile(avatar)
      };
      const assets: EmbeddedMediaAsset[] = [
        { relativePath: 'avatar/face_1.png', base64Data: 'iVBORw0KGgo=', byteLength: 8 },
        { relativePath: '../evil/hack.png', base64Data: 'AAAA', byteLength: 3 }
      ];
      const v4Json: string = serializePortableBackupBundle(
        items,
        outfits,
        snap,
        assets,
        '1.0.0',
        'external_file_picker',
        1735020000000
      );
      const parsedV4: RestoredManifestData | null = deserializeSystemBackupManifest(v4Json);
      expect(parsedV4 !== null).assertTrue();
      if (parsedV4 !== null) {
        expect(parsedV4.embeddedAssets.length).assertEqual(1);
        expect(parsedV4.embeddedAssets[0].relativePath).assertEqual('avatar/face_1.png');
      }

      const olderJson: string = serializeSystemBackupManifest(items, outfits, snap, '1.0.0', 'older', 1735010000000);
      const newest: RestoredManifestData | null = pickLatestBackupManifest(['', olderJson, v4Json]);
      expect(newest !== null).assertTrue();
      if (newest !== null) {
        expect(newest.backedUpAt).assertEqual(1735020000000);
      }
    });
  });
}
