import { common } from '@kit.AbilityKit';
import {
  cloneClothingItem,
  ClothingCategory,
  ClothingItem,
  LaundryStatus
} from '../model/ClothingModels';
import {
  cloneOutfitSelection,
  cloneSavedOutfit,
  OutfitLockState,
  OutfitSelection,
  RecommendedOutfit,
  SavedOutfit
} from '../model/OutfitModels';
import {
  CityPreset,
  createWeatherFromPreset,
  OFFLINE_CITY_CATALOG,
  OFFLINE_WEATHER_PRESETS,
  ThermalPreference,
  WeatherInfo
} from '../model/WeatherModels';
import {
  calculateOutfitWarmth,
  calculateSuitableTempRange,
  TempRange,
  WarmthBreakdown
} from '../engine/WarmthCalculator';
import {
  buildWeatherForForecastDay,
  recommendOutfits,
  resolveSelectionItems,
  shuffleOutfit
} from '../engine/OutfitRecommender';
import { WardrobeDatabase } from '../data/WardrobeDatabase';
import { PreferencesManager, UserSettings } from '../data/PreferencesManager';
import { serializeWardrobeBackup } from '../data/WardrobeSerializer';
import {
  AvatarRepairOutcome,
  buildBackupExportFileName,
  cloneSystemSyncMeta,
  collectBackupImagePaths,
  deserializeSystemBackupManifest,
  EmbeddedMediaAsset,
  ItemRepairOutcome,
  parseThermalPreferenceSafe,
  pickLatestBackupManifest,
  repairRestoredAvatarProfile,
  repairRestoredClothingItem,
  RestoredManifestData,
  serializePortableBackupBundle,
  serializeSystemBackupManifest,
  SystemBackupSettingsSnapshot,
  SystemSyncMeta
} from '../data/BackupMigrationHelper';
import { createDemoSavedOutfits, createDemoWardrobeItems } from '../data/SeedData';
import {
  cloneUserAvatarProfile,
  deserializeAvatarProfile,
  serializeAvatarProfile,
  UserAvatarProfile
} from '../model/AvatarModels';
import {
  ExternalFileReadResult,
  ExternalFileSaveResult,
  ImageStorageService
} from '../service/ImageStorageService';
import { CutoutOutcome, CutoutService } from '../service/CutoutService';
import { WeatherFetchResult, WeatherService } from '../service/WeatherService';
import { RecommendView } from '../views/RecommendView';
import { OutfitBuilderView } from '../views/OutfitBuilderView';
import { WardrobeView } from '../views/WardrobeView';
import { OutfitsAndSettingsView } from '../views/OutfitsAndSettingsView';
import { AddEditClothingSheet } from '../components/AddEditClothingSheet';
import { AvatarStudioSheet } from '../components/AvatarStudioSheet';
import { ClothingPickerSheet } from '../components/ClothingPickerSheet';
import { CityPickerSheet, OfflineWeatherSheet } from '../components/WeatherControlsSheet';

enum ActiveSheetType {
  NONE = 'none',
  ADD_EDIT_CLOTHING = 'add_edit_clothing',
  AVATAR_STUDIO = 'avatar_studio',
  SLOT_PICKER = 'slot_picker',
  CITY_PICKER = 'city_picker',
  OFFLINE_WEATHER = 'offline_weather'
}

@Entry
@Component
struct Index {
  private tabsController: TabsController = new TabsController();
  private autoBackupTimerId: number = -1;
  private isRunningAutoBackup: boolean = false;

  @State isBooting: boolean = true;
  @State currentTabIndex: number = 0;

  @State items: ClothingItem[] = [];
  @State savedOutfits: SavedOutfit[] = [];
  @State currentSelection: OutfitSelection = new OutfitSelection();
  @State lockState: OutfitLockState = new OutfitLockState();
  @State userAvatar: UserAvatarProfile = new UserAvatarProfile();
  @State isBatchCutting: boolean = false;

  @State selectedCity: CityPreset = OFFLINE_CITY_CATALOG[0];
  @State baseWeather: WeatherInfo = createWeatherFromPreset(OFFLINE_WEATHER_PRESETS[2], OFFLINE_CITY_CATALOG[0]);
  @State selectedForecastDay: number = 0;
  @State isRefreshingWeather: boolean = false;
  @State weatherNotice: string = '';

  @State offlineOnlyMode: boolean = false;
  @State autoLocalBackupEnabled: boolean = true;
  @State thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @State isRdbPersistent: boolean = false;
  @State cachedWeatherCities: number = 0;
  @State systemSyncMeta: SystemSyncMeta = new SystemSyncMeta();
  @State isPreparingSystemBackup: boolean = false;
  @State isTransferringExternalBackup: boolean = false;

  // 统一底部弹窗管理（避免多 bindSheet 冲突；sheetSessionId 确保快速重开也能刷新表单态）
  @State showSheet: boolean = false;
  @State activeSheet: ActiveSheetType = ActiveSheetType.NONE;
  @State sheetSessionId: number = 0;
  @State editingItem: ClothingItem | null = null;
  @State addInitialCategory: ClothingCategory = ClothingCategory.TOP;
  @State pickerCategory: ClothingCategory = ClothingCategory.TOP;

  aboutToAppear(): void {
    this.bootstrapApp();
  }

  aboutToDisappear(): void {
    if (this.autoBackupTimerId !== -1) {
      clearTimeout(this.autoBackupTimerId);
      this.autoBackupTimerId = -1;
    }
  }

  private showToastMessage(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: msg,
        duration: 2200
      });
    } catch (_err) {
      // Previewer 环境中可能不支持 toast
    }
  }

  private getAbilityContext(): common.UIAbilityContext | undefined {
    return AppStorage.get<common.UIAbilityContext>('abilityContext');
  }

  private getActiveWeather(): WeatherInfo {
    return buildWeatherForForecastDay(this.baseWeather, this.selectedForecastDay);
  }

  private async bootstrapApp(): Promise<void> {
    const context: common.UIAbilityContext | undefined = this.getAbilityContext();
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    const prefs: PreferencesManager = PreferencesManager.getInstance();
    const imgService: ImageStorageService = ImageStorageService.getInstance();

    if (context !== undefined) {
      imgService.init(context);
      await prefs.init(context);
      await db.init(context);
    }
    this.isRdbPersistent = db.isPersistentReady();

    const settings: UserSettings = await prefs.loadSettings();
    this.offlineOnlyMode = settings.offlineOnlyMode;
    this.autoLocalBackupEnabled = settings.autoLocalBackupEnabled;
    this.thermalPreference = settings.thermalPreference;
    this.selectedCity = settings.toCityPreset();
    this.userAvatar = cloneUserAvatarProfile(settings.avatarProfile);
    this.systemSyncMeta = cloneSystemSyncMeta(settings.systemSyncMeta);

    let loadedItems: ClothingItem[] = await db.getAllClothingItems();
    let loadedOutfits: SavedOutfit[] = await db.getAllSavedOutfits();

    // 若新机已通过手机克隆/系统云备份恢复出衣物，补记初始化标记，防止后续误写入示例衣物
    if (loadedItems.length > 0 && !settings.hasSeededDemo) {
      await prefs.setHasSeededDemo(true);
    }

    // 首次打开自动写入 20 件四季示例衣物和 3 套穿搭，确保开箱即可离线体验推荐与搭配
    if (loadedItems.length === 0 && !settings.hasSeededDemo) {
      const demoItems: ClothingItem[] = createDemoWardrobeItems();
      const demoOutfits: SavedOutfit[] = createDemoSavedOutfits(demoItems);
      for (let i = 0; i < demoItems.length; i++) {
        await db.upsertClothingItem(demoItems[i]);
      }
      for (let i = 0; i < demoOutfits.length; i++) {
        await db.upsertSavedOutfit(demoOutfits[i]);
      }
      await prefs.setHasSeededDemo(true);
      loadedItems = await db.getAllClothingItems();
      loadedOutfits = await db.getAllSavedOutfits();
    }

    this.items = loadedItems;
    this.savedOutfits = loadedOutfits;

    await this.refreshWeatherData(false);

    // 默认将当前天气最佳推荐装入搭配台选择器
    this.applyTopRecommendationToBuilder(false);
    this.isBooting = false;

    // 首次启动且尚无自动快照时静默生成首份本地快照
    if (this.autoLocalBackupEnabled && this.systemSyncMeta.lastAutoBackupAt === 0 && this.items.length > 0) {
      this.scheduleAutoLocalSnapshot('initial_boot');
    }
  }

  private async refreshWeatherData(forceRefresh: boolean): Promise<void> {
    if (this.isRefreshingWeather) {
      return;
    }
    this.isRefreshingWeather = true;
    const weatherService: WeatherService = WeatherService.getInstance();
    const result: WeatherFetchResult = await weatherService.loadWeather(
      this.selectedCity,
      this.offlineOnlyMode,
      forceRefresh
    );
    this.baseWeather = result.weather;
    this.selectedForecastDay = 0;
    this.weatherNotice = result.message;
    this.cachedWeatherCities = await WardrobeDatabase.getInstance().getCachedWeatherCityCount();
    this.isRefreshingWeather = false;
    if (forceRefresh) {
      this.showToastMessage(result.message);
    }
  }

  private applyTopRecommendationToBuilder(notify: boolean): void {
    const recs: RecommendedOutfit[] = recommendOutfits(
      this.items,
      this.getActiveWeather(),
      this.thermalPreference,
      1
    );
    if (recs.length > 0) {
      this.currentSelection = recs[0].selection.clone();
      if (notify) {
        this.showToastMessage('已应用当前天气最佳推荐到搭配台');
      }
    } else if (notify) {
      this.showToastMessage('请先入库衣物后再使用推荐');
    }
  }

  private openSheet(sheetType: ActiveSheetType): void {
    this.sheetSessionId += 1;
    this.activeSheet = sheetType;
    this.showSheet = true;
  }

  private closeSheet(): void {
    this.showSheet = false;
  }

  private cleanupReplacedPath(oldPath: string, keepA: string, keepB: string): void {
    if (oldPath.length === 0 || oldPath === keepA || oldPath === keepB) {
      return;
    }
    ImageStorageService.getInstance().deleteClothingImage(oldPath);
  }

  private async handleSaveClothing(item: ClothingItem): Promise<void> {
    const previousItem: ClothingItem | null = this.editingItem;
    const wasEdit: boolean = previousItem !== null;
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    await db.upsertClothingItem(item);
    if (previousItem !== null) {
      this.cleanupReplacedPath(previousItem.imagePath, item.imagePath, item.rawImagePath);
      this.cleanupReplacedPath(previousItem.rawImagePath, item.imagePath, item.rawImagePath);
    }
    this.items = await db.getAllClothingItems();
    this.closeSheet();
    const cutoutNote: string = item.isCutout && item.imagePath.length > 0 ? '（已自动透明抠图）' : '';
    this.showToastMessage(wasEdit ? `已更新「${item.name}」${cutoutNote}` : `已入库「${item.name}」${cutoutNote}`);
    this.scheduleAutoLocalSnapshot(wasEdit ? 'clothing_update' : 'clothing_add');
  }

  private async handleDeleteClothing(itemId: string): Promise<void> {
    let target: ClothingItem | null = null;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === itemId) {
        target = this.items[i];
        break;
      }
    }
    if (target !== null) {
      const imgSvc: ImageStorageService = ImageStorageService.getInstance();
      if (target.imagePath.length > 0) {
        imgSvc.deleteClothingImage(target.imagePath);
      }
      if (target.rawImagePath.length > 0 && target.rawImagePath !== target.imagePath) {
        imgSvc.deleteClothingImage(target.rawImagePath);
      }
    }
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    await db.deleteClothingItem(itemId);
    this.items = await db.getAllClothingItems();

    // 同步从当前搭配选择器中清除已删除的衣物
    const nextSel: OutfitSelection = this.currentSelection.clone();
    if (nextSel.outerwearId === itemId) {
      nextSel.outerwearId = '';
    }
    if (nextSel.topId === itemId) {
      nextSel.topId = '';
    }
    if (nextSel.innerId === itemId) {
      nextSel.innerId = '';
    }
    if (nextSel.bottomId === itemId) {
      nextSel.bottomId = '';
    }
    if (nextSel.shoesId === itemId) {
      nextSel.shoesId = '';
    }
    if (nextSel.accessoryId === itemId) {
      nextSel.accessoryId = '';
    }
    this.currentSelection = nextSel;

    this.closeSheet();
    this.showToastMessage('已删除该衣物');
    this.scheduleAutoLocalSnapshot('clothing_delete');
  }

  private async handleSaveAvatarProfile(profile: UserAvatarProfile): Promise<void> {
    const oldFace: string = this.userAvatar.faceCutoutPath;
    const oldRaw: string = this.userAvatar.rawPortraitPath;
    const nextProfile: UserAvatarProfile = cloneUserAvatarProfile(profile);
    this.userAvatar = nextProfile;
    await PreferencesManager.getInstance().saveAvatarProfile(nextProfile);
    this.cleanupReplacedPath(oldFace, nextProfile.faceCutoutPath, nextProfile.rawPortraitPath);
    this.cleanupReplacedPath(oldRaw, nextProfile.faceCutoutPath, nextProfile.rawPortraitPath);
    this.closeSheet();
    this.showToastMessage(
      nextProfile.faceCutoutPath.length > 0
        ? '真人抠脸头像与试衣镜设置已保存'
        : '试衣镜设置已更新'
    );
    this.scheduleAutoLocalSnapshot('avatar_save');
  }

  private async handleBatchCutoutPhotos(): Promise<void> {
    if (this.isBatchCutting) {
      return;
    }
    const pending: ClothingItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const candidate: ClothingItem = this.items[i];
      if (candidate.imagePath.length > 0 && !candidate.isCutout) {
        pending.push(candidate);
      }
    }
    if (pending.length === 0) {
      this.showToastMessage('所有已拍照衣物均已完成抠图（示例配色卡无需抠图）');
      return;
    }
    this.isBatchCutting = true;
    this.showToastMessage(`开始为 ${pending.length} 件衣物执行离线自动抠图...`);

    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    const cutoutSvc: CutoutService = CutoutService.getInstance();
    let successCount: number = 0;
    let failCount: number = 0;

    try {
      for (let i = 0; i < pending.length; i++) {
        const item: ClothingItem = pending[i];
        const srcRaw: string = item.rawImagePath.length > 0 ? item.rawImagePath : item.imagePath;
        const outcome: CutoutOutcome = await cutoutSvc.extractGarmentCutout(srcRaw, 36, false);
        if (outcome.success && outcome.outputPath.length > 0) {
          const updated: ClothingItem = cloneClothingItem(item);
          updated.rawImagePath = srcRaw;
          updated.imagePath = outcome.outputPath;
          updated.isCutout = true;
          updated.updatedAt = Date.now();
          await db.upsertClothingItem(updated);
          successCount += 1;
        } else {
          failCount += 1;
        }
      }
      this.items = await db.getAllClothingItems();
    } finally {
      this.isBatchCutting = false;
    }

    if (successCount > 0) {
      this.scheduleAutoLocalSnapshot('batch_cutout');
    }

    if (successCount > 0 && failCount === 0) {
      this.showToastMessage(`已完成 ${successCount} 件衣物的离线自动抠图`);
    } else if (successCount > 0) {
      this.showToastMessage(`完成 ${successCount} 件抠图，${failCount} 件背景较复杂已保留原图`);
    } else {
      this.showToastMessage('待处理衣物背景较复杂，可在单品编辑页调整容差重抠');
    }
  }

  private async handleToggleLaundry(item: ClothingItem): Promise<void> {
    const updated: ClothingItem = cloneClothingItem(item);
    updated.laundryStatus = updated.laundryStatus === LaundryStatus.CLEAN
      ? LaundryStatus.WASHING
      : LaundryStatus.CLEAN;
    updated.updatedAt = Date.now();
    await WardrobeDatabase.getInstance().upsertClothingItem(updated);
    this.items = await WardrobeDatabase.getInstance().getAllClothingItems();
    this.showToastMessage(updated.laundryStatus === LaundryStatus.CLEAN ? '已标记为可穿' : '已标记为待洗（推荐时自动跳过）');
    this.scheduleAutoLocalSnapshot('laundry_toggle');
  }

  private async handleToggleFavorite(item: ClothingItem): Promise<void> {
    const updated: ClothingItem = cloneClothingItem(item);
    updated.isFavorite = !updated.isFavorite;
    updated.updatedAt = Date.now();
    await WardrobeDatabase.getInstance().upsertClothingItem(updated);
    this.items = await WardrobeDatabase.getInstance().getAllClothingItems();
    this.scheduleAutoLocalSnapshot('favorite_toggle');
  }

  private handleSlotChange(category: ClothingCategory, itemId: string): void {
    const nextSel: OutfitSelection = this.currentSelection.clone();
    nextSel.setSlotId(category, itemId);
    this.currentSelection = nextSel;
  }

  private handleToggleLock(category: ClothingCategory): void {
    const nextLock: OutfitLockState = this.lockState.clone();
    nextLock.toggleLock(category);
    this.lockState = nextLock;
  }

  private handleToggleLockAll(lockSelected: boolean): void {
    const nextLock = new OutfitLockState();
    if (lockSelected) {
      if (!this.currentSelection.hasAnyItem()) {
        this.showToastMessage('当前搭配为空，请先选择衣物后再锁定');
        return;
      }
      nextLock.outerwearLocked = this.currentSelection.outerwearId.length > 0;
      nextLock.topLocked = this.currentSelection.topId.length > 0;
      nextLock.innerLocked = this.currentSelection.innerId.length > 0;
      nextLock.bottomLocked = this.currentSelection.bottomId.length > 0;
      nextLock.shoesLocked = this.currentSelection.shoesId.length > 0;
      nextLock.accessoryLocked = this.currentSelection.accessoryId.length > 0;
      this.lockState = nextLock;
      this.showToastMessage('已锁定当前选中的全部单品（随机搭配时保持不变）');
    } else {
      this.lockState = nextLock;
      this.showToastMessage('已解锁全部搭配部位');
    }
  }

  private handleSmartShuffle(matchWeather: boolean): void {
    if (this.items.length === 0) {
      this.showToastMessage('衣柜暂无衣物，请先入库');
      return;
    }
    this.currentSelection = shuffleOutfit(
      this.items,
      this.currentSelection,
      this.lockState,
      this.getActiveWeather(),
      this.thermalPreference,
      matchWeather
    );
    this.showToastMessage(matchWeather ? '已按当前天气随机搭配（已锁定单品保持不变）' : '已生成随机灵感搭配');
  }

  private async handleSaveOutfit(name: string, occasion: string, notes: string): Promise<void> {
    const chosen: ClothingItem[] = resolveSelectionItems(this.currentSelection, this.items);
    if (chosen.length === 0) {
      this.showToastMessage('请先选择至少一件衣物');
      return;
    }
    const breakdown: WarmthBreakdown = calculateOutfitWarmth(chosen);
    const tempRange: TempRange = calculateSuitableTempRange(breakdown.totalWarmth);
    const now: number = Date.now();

    const outfit = new SavedOutfit();
    outfit.id = `outfit_${now}_${Math.floor(Math.random() * 10000)}`;
    outfit.name = name;
    outfit.occasion = occasion;
    outfit.selection = this.currentSelection.clone();
    outfit.totalWarmth = breakdown.totalWarmth;
    outfit.suitableTempMin = tempRange.minTemp;
    outfit.suitableTempMax = tempRange.maxTemp;
    outfit.notes = notes;
    outfit.isFavorite = false;
    outfit.wearCount = 0;
    outfit.createdAt = now;
    outfit.updatedAt = now;

    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    await db.upsertSavedOutfit(outfit);
    this.savedOutfits = await db.getAllSavedOutfits();
    this.showToastMessage(`已保存搭配「${name}」到本地穿搭库`);
    this.scheduleAutoLocalSnapshot('outfit_save');
  }

  private async handleWearSelection(selection: OutfitSelection): Promise<void> {
    const chosen: ClothingItem[] = resolveSelectionItems(selection, this.items);
    if (chosen.length === 0) {
      return;
    }
    const now: number = Date.now();
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    for (let i = 0; i < chosen.length; i++) {
      const updated: ClothingItem = cloneClothingItem(chosen[i]);
      updated.wearCount += 1;
      updated.lastWornAt = now;
      updated.updatedAt = now;
      await db.upsertClothingItem(updated);
    }
    this.items = await db.getAllClothingItems();
    this.showToastMessage(`已打卡今日穿着（${chosen.length} 件单品穿着次数 +1）`);
    this.scheduleAutoLocalSnapshot('wear_log');
  }

  private async handleWearSavedOutfit(outfit: SavedOutfit): Promise<void> {
    const updated: SavedOutfit = cloneSavedOutfit(outfit);
    updated.wearCount += 1;
    updated.updatedAt = Date.now();
    await WardrobeDatabase.getInstance().upsertSavedOutfit(updated);
    this.savedOutfits = await WardrobeDatabase.getInstance().getAllSavedOutfits();
    await this.handleWearSelection(outfit.selection);
  }

  private async handleDeleteSavedOutfit(outfitId: string): Promise<void> {
    await WardrobeDatabase.getInstance().deleteSavedOutfit(outfitId);
    this.savedOutfits = await WardrobeDatabase.getInstance().getAllSavedOutfits();
    this.showToastMessage('已删除穿搭方案');
    this.scheduleAutoLocalSnapshot('outfit_delete');
  }

  private async handleSelectCity(city: CityPreset): Promise<void> {
    this.selectedCity = city;
    await PreferencesManager.getInstance().setSelectedCity(city);
    this.closeSheet();
    await this.refreshWeatherData(true);
    this.scheduleAutoLocalSnapshot('city_change');
  }

  private async handleDetectGpsCity(): Promise<void> {
    const context: common.UIAbilityContext | undefined = this.getAbilityContext();
    if (context === undefined) {
      this.showToastMessage('当前预览环境不支持 GPS，请直接从离线城市列表选择');
      return;
    }
    this.showToastMessage('正在获取大致位置...');
    const nearest: CityPreset | null = await WeatherService.getInstance().detectNearestCity(context);
    if (nearest !== null) {
      await this.handleSelectCity(nearest);
    } else {
      this.showToastMessage('未能获取定位，请直接从离线城市列表选择');
    }
  }

  private async handleApplyManualWeather(weather: WeatherInfo): Promise<void> {
    this.baseWeather = weather;
    this.selectedForecastDay = 0;
    this.weatherNotice = '已启用离线自定天气';
    await WeatherService.getInstance().saveManualOfflineWeather(weather);
    this.cachedWeatherCities = await WardrobeDatabase.getInstance().getCachedWeatherCityCount();
    this.closeSheet();
    this.showToastMessage(`已切换离线天气：${weather.currentTemp}°C ${weather.conditionText}`);
  }

  private async handleToggleOfflineOnly(enabled: boolean): Promise<void> {
    if (enabled === this.offlineOnlyMode) {
      return;
    }
    this.offlineOnlyMode = enabled;
    await PreferencesManager.getInstance().setOfflineOnlyMode(enabled);
    this.showToastMessage(enabled ? '已开启纯离线模式（不发起网络请求）' : '已关闭纯离线模式（允许按需刷新天气）');
    this.scheduleAutoLocalSnapshot('offline_mode');
  }

  private async handleToggleAutoLocalBackup(enabled: boolean): Promise<void> {
    if (enabled === this.autoLocalBackupEnabled) {
      return;
    }
    this.autoLocalBackupEnabled = enabled;
    await PreferencesManager.getInstance().setAutoLocalBackupEnabled(enabled);
    if (enabled) {
      this.showToastMessage('已开启本地变动静默自动快照（每次改动后自动留底，无需云空间会员）');
      this.scheduleAutoLocalSnapshot('toggle_on');
    } else {
      if (this.autoBackupTimerId !== -1) {
        clearTimeout(this.autoBackupTimerId);
        this.autoBackupTimerId = -1;
      }
      this.showToastMessage('已关闭本地变动自动快照（仍可手动导出或使用系统备份）');
    }
  }

  private async handleChangeThermalPreference(pref: ThermalPreference): Promise<void> {
    this.thermalPreference = pref;
    await PreferencesManager.getInstance().setThermalPreference(pref);
    this.showToastMessage('个人温感偏好已更新，推荐已实时重算');
    this.scheduleAutoLocalSnapshot('thermal_pref');
  }

  private buildCurrentSettingsSnapshot(): SystemBackupSettingsSnapshot {
    return {
      offlineOnlyMode: this.offlineOnlyMode,
      thermalPreference: this.thermalPreference,
      cityName: this.selectedCity.name,
      cityLatitude: this.selectedCity.latitude,
      cityLongitude: this.selectedCity.longitude,
      hasSeededDemo: true,
      avatarProfileJson: serializeAvatarProfile(this.userAvatar)
    };
  }

  private countCutoutItems(): number {
    let cutoutCount: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].isCutout && this.items[i].imagePath.length > 0) {
        cutoutCount += 1;
      }
    }
    return cutoutCount;
  }

  private scheduleAutoLocalSnapshot(reason: string): void {
    if (!this.autoLocalBackupEnabled) {
      return;
    }
    if (this.autoBackupTimerId !== -1) {
      clearTimeout(this.autoBackupTimerId);
    }
    this.autoBackupTimerId = setTimeout(() => {
      this.autoBackupTimerId = -1;
      this.runSilentAutoSnapshot(reason);
    }, 1200);
  }

  private async runSilentAutoSnapshot(reason: string): Promise<void> {
    if (this.isRunningAutoBackup || !this.autoLocalBackupEnabled) {
      return;
    }
    this.isRunningAutoBackup = true;
    try {
      const now: number = Date.now();
      const settingsSnap: SystemBackupSettingsSnapshot = this.buildCurrentSettingsSnapshot();
      const manifestJson: string = serializeSystemBackupManifest(
        this.items,
        this.savedOutfits,
        settingsSnap,
        '1.0.0',
        `auto_local_${reason}`,
        now
      );
      const imgSvc: ImageStorageService = ImageStorageService.getInstance();
      imgSvc.writeNamedBackupFile('auto_local_snapshot.json', manifestJson);
      imgSvc.writeNamedBackupFile('system_backup_manifest.json', manifestJson);
      await WardrobeDatabase.getInstance().prepareForSystemBackup();

      const cutoutCount: number = this.countCutoutItems();
      const nextMeta: SystemSyncMeta = cloneSystemSyncMeta(this.systemSyncMeta);
      nextMeta.lastAutoBackupAt = now;
      nextMeta.lastAutoBackupSummary = `${this.items.length} 件衣物（${cutoutCount} 件已抠图）· ${this.savedOutfits.length} 套搭配`;
      this.systemSyncMeta = nextMeta;
      await PreferencesManager.getInstance().saveSystemSyncMeta(nextMeta);
      await PreferencesManager.getInstance().flushNow();
    } finally {
      this.isRunningAutoBackup = false;
    }
  }

  private async handlePrepareSystemBackupSnapshot(): Promise<void> {
    if (this.isPreparingSystemBackup) {
      return;
    }
    this.isPreparingSystemBackup = true;
    try {
      const now: number = Date.now();
      const settingsSnap: SystemBackupSettingsSnapshot = this.buildCurrentSettingsSnapshot();
      const manifestJson: string = serializeSystemBackupManifest(
        this.items,
        this.savedOutfits,
        settingsSnap,
        '1.0.0',
        'manual_pre_backup',
        now
      );
      const imgSvc: ImageStorageService = ImageStorageService.getInstance();
      const manifestPath: string = imgSvc.writeNamedBackupFile('system_backup_manifest.json', manifestJson);
      imgSvc.writeNamedBackupFile('auto_local_snapshot.json', manifestJson);
      const dbOk: boolean = await WardrobeDatabase.getInstance().prepareForSystemBackup();

      const cutoutCount: number = this.countCutoutItems();
      const nextMeta: SystemSyncMeta = cloneSystemSyncMeta(this.systemSyncMeta);
      nextMeta.lastSystemBackupAt = now;
      nextMeta.lastBackupSummary = `${this.items.length} 件衣物（${cutoutCount} 件已抠图）· ${this.savedOutfits.length} 套搭配`;
      this.systemSyncMeta = nextMeta;
      await PreferencesManager.getInstance().saveSystemSyncMeta(nextMeta);
      await PreferencesManager.getInstance().flushNow();

      if (dbOk || manifestPath.length > 0) {
        this.showToastMessage('已完成换机快照落盘（SQLite + 抠图清单已就绪，可直接手机克隆或整机云备份）');
      } else {
        this.showToastMessage('当前预览模式已完成内存快照校验，真机上将自动落盘全部文件');
      }
    } finally {
      this.isPreparingSystemBackup = false;
    }
  }

  private async applyRestoredManifestData(parsed: RestoredManifestData): Promise<number> {
    const imgSvc: ImageStorageService = ImageStorageService.getInstance();
    const restoredAssetsCount: number = imgSvc.restoreEmbeddedAssets(parsed.embeddedAssets);
    const canVerifyFiles: boolean = imgSvc.isReady();
    const fileExists = (relPath: string): boolean => {
      return imgSvc.sandboxFileExists(relPath);
    };

    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    for (let i = 0; i < parsed.items.length; i++) {
      let toSave: ClothingItem = parsed.items[i];
      if (canVerifyFiles) {
        const repaired: ItemRepairOutcome = repairRestoredClothingItem(toSave, fileExists);
        toSave = repaired.item;
      }
      await db.upsertClothingItem(toSave);
    }
    for (let i = 0; i < parsed.outfits.length; i++) {
      await db.upsertSavedOutfit(parsed.outfits[i]);
    }

    const prefs: PreferencesManager = PreferencesManager.getInstance();
    if (parsed.items.length > 0) {
      await prefs.setHasSeededDemo(true);
    }
    if (parsed.settings !== null) {
      const nextPref: ThermalPreference = parseThermalPreferenceSafe(parsed.settings.thermalPreference);
      const nextCity: CityPreset = {
        name: parsed.settings.cityName,
        province: '',
        latitude: parsed.settings.cityLatitude,
        longitude: parsed.settings.cityLongitude
      };
      let nextAvatar: UserAvatarProfile = deserializeAvatarProfile(parsed.settings.avatarProfileJson);
      if (canVerifyFiles) {
        const avatarRep: AvatarRepairOutcome = repairRestoredAvatarProfile(nextAvatar, fileExists);
        nextAvatar = avatarRep.profile;
      }
      this.offlineOnlyMode = parsed.settings.offlineOnlyMode;
      this.thermalPreference = nextPref;
      this.selectedCity = nextCity;
      this.userAvatar = nextAvatar;
      await prefs.setOfflineOnlyMode(parsed.settings.offlineOnlyMode);
      await prefs.setThermalPreference(nextPref);
      await prefs.setSelectedCity(nextCity);
      await prefs.saveAvatarProfile(nextAvatar);
    }

    this.items = await db.getAllClothingItems();
    this.savedOutfits = await db.getAllSavedOutfits();
    return restoredAssetsCount;
  }

  private async handleExportToFileManager(): Promise<void> {
    if (this.isTransferringExternalBackup) {
      return;
    }
    const context: common.UIAbilityContext | undefined = this.getAbilityContext();
    if (context === undefined) {
      this.showToastMessage('当前预览环境不支持系统文件管理器，请在真机或模拟器中导出');
      return;
    }
    this.isTransferringExternalBackup = true;
    try {
      const now: number = Date.now();
      const imgSvc: ImageStorageService = ImageStorageService.getInstance();
      const imagePaths: string[] = collectBackupImagePaths(this.items, this.userAvatar);
      const embeddedAssets: EmbeddedMediaAsset[] = imgSvc.exportEmbeddedAssets(imagePaths);
      const settingsSnap: SystemBackupSettingsSnapshot = this.buildCurrentSettingsSnapshot();
      const bundleJson: string = serializePortableBackupBundle(
        this.items,
        this.savedOutfits,
        settingsSnap,
        embeddedAssets,
        '1.0.0',
        'external_file_picker',
        now
      );
      const suggestedName: string = buildBackupExportFileName(now);
      const saveRes: ExternalFileSaveResult = await imgSvc.saveTextToExternalDocument(
        context,
        suggestedName,
        bundleJson
      );
      if (saveRes.status === 'success') {
        const nextMeta: SystemSyncMeta = cloneSystemSyncMeta(this.systemSyncMeta);
        nextMeta.lastExternalExportAt = now;
        nextMeta.lastExternalExportSummary = `${this.items.length} 件衣物 · ${this.savedOutfits.length} 套搭配 · 内嵌 ${embeddedAssets.length} 张图`;
        this.systemSyncMeta = nextMeta;
        await PreferencesManager.getInstance().saveSystemSyncMeta(nextMeta);
        await PreferencesManager.getInstance().flushNow();
        this.showToastMessage(`已导出完整备份包（含 ${embeddedAssets.length} 张抠图与头像）到系统文件管理`);
      } else {
        this.showToastMessage(saveRes.message);
      }
    } finally {
      this.isTransferringExternalBackup = false;
    }
  }

  private async handleImportFromFileManager(): Promise<void> {
    if (this.isTransferringExternalBackup) {
      return;
    }
    const context: common.UIAbilityContext | undefined = this.getAbilityContext();
    if (context === undefined) {
      this.showToastMessage('当前预览环境不支持系统文件管理器，请在真机或模拟器中导入');
      return;
    }
    this.isTransferringExternalBackup = true;
    try {
      const imgSvc: ImageStorageService = ImageStorageService.getInstance();
      const readRes: ExternalFileReadResult = await imgSvc.pickAndReadExternalDocument(context);
      if (readRes.status !== 'success') {
        this.showToastMessage(readRes.message);
        return;
      }
      const parsed: RestoredManifestData | null = deserializeSystemBackupManifest(readRes.content);
      if (parsed === null) {
        this.showToastMessage('所选文件不是有效的暖衣阁备份文件');
        return;
      }
      const restoredAssets: number = await this.applyRestoredManifestData(parsed);
      this.applyTopRecommendationToBuilder(false);
      this.scheduleAutoLocalSnapshot('external_import');
      const assetNote: string = restoredAssets > 0 ? `及 ${restoredAssets} 张抠图/头像` : '';
      this.showToastMessage(`已从外部文件导入 ${parsed.items.length} 件衣物、${parsed.outfits.length} 套搭配${assetNote}`);
    } finally {
      this.isTransferringExternalBackup = false;
    }
  }

  private handleExportOfflineBackup(): void {
    const json: string = serializeWardrobeBackup(this.items, this.savedOutfits);
    const savedPath: string = ImageStorageService.getInstance().writeBackupFile(json);
    if (savedPath.length > 0) {
      this.showToastMessage(`已保存 ${this.items.length} 件衣物与 ${this.savedOutfits.length} 套搭配到本地沙箱`);
    } else {
      this.showToastMessage('当前预览环境无法写入本地文件');
    }
  }

  private async handleImportOfflineBackup(): Promise<void> {
    const imgSvc: ImageStorageService = ImageStorageService.getInstance();
    const candidates: string[] = [
      imgSvc.readNamedBackupFile('auto_local_snapshot.json'),
      imgSvc.readNamedBackupFile('system_backup_manifest.json'),
      imgSvc.readBackupFile()
    ];
    const parsed: RestoredManifestData | null = pickLatestBackupManifest(candidates);
    if (parsed === null) {
      this.showToastMessage('未找到可用的本地备份快照，请先保存快照或从外部文件导入');
      return;
    }
    await this.applyRestoredManifestData(parsed);
    this.applyTopRecommendationToBuilder(false);
    this.showToastMessage(`已从最新本地快照恢复 ${parsed.items.length} 件衣物与 ${parsed.outfits.length} 套搭配`);
  }

  private async handleSeedDemoData(): Promise<void> {
    const db: WardrobeDatabase = WardrobeDatabase.getInstance();
    const demoItems: ClothingItem[] = createDemoWardrobeItems();
    const demoOutfits: SavedOutfit[] = createDemoSavedOutfits(demoItems);
    for (let i = 0; i < demoItems.length; i++) {
      await db.upsertClothingItem(demoItems[i]);
    }
    for (let i = 0; i < demoOutfits.length; i++) {
      await db.upsertSavedOutfit(demoOutfits[i]);
    }
    this.items = await db.getAllClothingItems();
    this.savedOutfits = await db.getAllSavedOutfits();
    this.applyTopRecommendationToBuilder(false);
    this.showToastMessage('已补充 20 件四季示例衣物与 3 套示范搭配');
    this.scheduleAutoLocalSnapshot('seed_demo');
  }

  private switchTab(index: number): void {
    this.currentTabIndex = index;
    this.tabsController.changeIndex(index);
  }

  build() {
    Column() {
      if (this.isBooting) {
        Column({ space: 12 }) {
          Text('🧥').fontSize(48)
          Text('暖衣阁 · 正在载入离线衣柜...')
            .fontSize(15)
            .fontColor('#6E6A63')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F6F5F1')
      } else {
        Tabs({ barPosition: BarPosition.End, index: this.currentTabIndex, controller: this.tabsController }) {
          TabContent() {
            RecommendView({
              items: this.items,
              baseWeather: this.baseWeather,
              selectedDayIndex: this.selectedForecastDay,
              thermalPreference: this.thermalPreference,
              offlineOnlyMode: this.offlineOnlyMode,
              isRefreshingWeather: this.isRefreshingWeather,
              weatherNotice: this.weatherNotice,
              avatarProfile: this.userAvatar,
              onSelectForecastDay: (idx: number) => {
                this.selectedForecastDay = idx;
              },
              onRefreshWeather: () => {
                this.refreshWeatherData(true);
              },
              onOpenCityPicker: () => {
                this.openSheet(ActiveSheetType.CITY_PICKER);
              },
              onOpenOfflineWeather: () => {
                this.openSheet(ActiveSheetType.OFFLINE_WEATHER);
              },
              onOpenAvatarStudio: () => {
                this.openSheet(ActiveSheetType.AVATAR_STUDIO);
              },
              onApplyToBuilder: (sel: OutfitSelection) => {
                this.currentSelection = cloneOutfitSelection(sel);
                this.switchTab(1);
                this.showToastMessage('已载入试衣镜，可左右滑动或点击换搭单品');
              },
              onWearOutfit: (sel: OutfitSelection) => {
                this.handleWearSelection(sel);
              },
              onGoAddClothing: () => {
                this.editingItem = null;
                this.addInitialCategory = ClothingCategory.TOP;
                this.openSheet(ActiveSheetType.ADD_EDIT_CLOTHING);
              }
            })
          }
          .tabBar(this.TabBarItem(0, '☀️', '今日推荐'))

          TabContent() {
            OutfitBuilderView({
              items: this.items,
              selection: this.currentSelection,
              locks: this.lockState,
              activeWeather: this.getActiveWeather(),
              thermalPreference: this.thermalPreference,
              avatarProfile: this.userAvatar,
              onSlotChange: (cat: ClothingCategory, id: string) => {
                this.handleSlotChange(cat, id);
              },
              onToggleLock: (cat: ClothingCategory) => {
                this.handleToggleLock(cat);
              },
              onToggleLockAll: (lockSelected: boolean) => {
                this.handleToggleLockAll(lockSelected);
              },
              onOpenSlotPicker: (cat: ClothingCategory) => {
                this.pickerCategory = cat;
                this.openSheet(ActiveSheetType.SLOT_PICKER);
              },
              onOpenAvatarStudio: () => {
                this.openSheet(ActiveSheetType.AVATAR_STUDIO);
              },
              onSmartShuffle: (matchWeather: boolean) => {
                this.handleSmartShuffle(matchWeather);
              },
              onApplyBestRecommend: () => {
                this.applyTopRecommendationToBuilder(true);
              },
              onClearSelection: () => {
                const cleared = new OutfitSelection();
                this.currentSelection = cleared;
                this.showToastMessage('已清空当前搭配');
              },
              onSaveOutfit: (name: string, occ: string, notes: string) => {
                this.handleSaveOutfit(name, occ, notes);
              },
              onWearCurrentOutfit: () => {
                this.handleWearSelection(this.currentSelection);
              }
            })
          }
          .tabBar(this.TabBarItem(1, '🪞', '试衣搭配'))

          TabContent() {
            WardrobeView({
              items: this.items,
              onOpenAdd: (cat: ClothingCategory) => {
                this.editingItem = null;
                this.addInitialCategory = cat;
                this.openSheet(ActiveSheetType.ADD_EDIT_CLOTHING);
              },
              onOpenEdit: (item: ClothingItem) => {
                this.editingItem = cloneClothingItem(item);
                this.addInitialCategory = item.category;
                this.openSheet(ActiveSheetType.ADD_EDIT_CLOTHING);
              },
              onToggleLaundry: (item: ClothingItem) => {
                this.handleToggleLaundry(item);
              },
              onToggleFavorite: (item: ClothingItem) => {
                this.handleToggleFavorite(item);
              },
              onQuickSelectForOutfit: (item: ClothingItem) => {
                this.handleSlotChange(item.category, item.id);
                this.switchTab(1);
                this.showToastMessage(`已将「${item.name}」选入试衣镜搭配`);
              }
            })
          }
          .tabBar(this.TabBarItem(2, '🧥', '我的衣柜'))

          TabContent() {
            OutfitsAndSettingsView({
              items: this.items,
              savedOutfits: this.savedOutfits,
              offlineOnlyMode: this.offlineOnlyMode,
              thermalPreference: this.thermalPreference,
              isRdbPersistent: this.isRdbPersistent,
              cachedWeatherCities: this.cachedWeatherCities,
              avatarProfile: this.userAvatar,
              isBatchCutting: this.isBatchCutting,
              systemSyncMeta: this.systemSyncMeta,
              isPreparingSystemBackup: this.isPreparingSystemBackup,
              autoLocalBackupEnabled: this.autoLocalBackupEnabled,
              isTransferringExternalBackup: this.isTransferringExternalBackup,
              onLoadOutfitToBuilder: (sel: OutfitSelection) => {
                this.currentSelection = cloneOutfitSelection(sel);
                this.switchTab(1);
                this.showToastMessage('已载入穿搭方案到试衣镜');
              },
              onWearSavedOutfit: (outfit: SavedOutfit) => {
                this.handleWearSavedOutfit(outfit);
              },
              onDeleteSavedOutfit: (outfitId: string) => {
                this.handleDeleteSavedOutfit(outfitId);
              },
              onToggleOfflineOnly: (enabled: boolean) => {
                this.handleToggleOfflineOnly(enabled);
              },
              onToggleAutoLocalBackup: (enabled: boolean) => {
                this.handleToggleAutoLocalBackup(enabled);
              },
              onChangeThermalPreference: (pref: ThermalPreference) => {
                this.handleChangeThermalPreference(pref);
              },
              onOpenAvatarStudio: () => {
                this.openSheet(ActiveSheetType.AVATAR_STUDIO);
              },
              onBatchCutoutPhotos: () => {
                this.handleBatchCutoutPhotos();
              },
              onPrepareSystemBackup: () => {
                this.handlePrepareSystemBackupSnapshot();
              },
              onExportToFileManager: () => {
                this.handleExportToFileManager();
              },
              onImportFromFileManager: () => {
                this.handleImportFromFileManager();
              },
              onExportOfflineBackup: () => {
                this.handleExportOfflineBackup();
              },
              onImportOfflineBackup: () => {
                this.handleImportOfflineBackup();
              },
              onSeedDemoData: () => {
                this.handleSeedDemoData();
              }
            })
          }
          .tabBar(this.TabBarItem(3, '⚙️', '穿搭与离线'))
        }
        .barHeight(60)
        .barBackgroundColor('#FFFFFF')
        .scrollable(false)
        .onChange((index: number) => {
          this.currentTabIndex = index;
        })
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
    .bindSheet($$this.showSheet, this.ActiveSheetBuilder(), {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: false,
      backgroundColor: '#F6F5F1',
      onDisappear: () => {
        if (!this.showSheet) {
          this.activeSheet = ActiveSheetType.NONE;
          this.editingItem = null;
        }
      }
    })
  }

  @Builder
  TabBarItem(index: number, icon: string, label: string) {
    Column({ space: 2 }) {
      Text(icon)
        .fontSize(20)
        .opacity(this.currentTabIndex === index ? 1.0 : 0.55)
      Text(label)
        .fontSize(11)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTabIndex === index ? '#C86D51' : '#8C867D')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ActiveSheetBuilder() {
    if (this.activeSheet === ActiveSheetType.ADD_EDIT_CLOTHING) {
      AddEditClothingSheet({
        editItem: this.editingItem,
        initialCategory: this.addInitialCategory,
        sessionId: this.sheetSessionId,
        onSave: (item: ClothingItem) => {
          this.handleSaveClothing(item);
        },
        onDelete: (itemId: string) => {
          this.handleDeleteClothing(itemId);
        },
        onCancel: () => {
          this.closeSheet();
        }
      })
    } else if (this.activeSheet === ActiveSheetType.AVATAR_STUDIO) {
      AvatarStudioSheet({
        currentProfile: this.userAvatar,
        sessionId: this.sheetSessionId,
        onSave: (profile: UserAvatarProfile) => {
          this.handleSaveAvatarProfile(profile);
        },
        onCancel: () => {
          this.closeSheet();
        }
      })
    } else if (this.activeSheet === ActiveSheetType.SLOT_PICKER) {
      ClothingPickerSheet({
        category: this.pickerCategory,
        allItems: this.items,
        currentSelection: this.currentSelection,
        weather: this.getActiveWeather(),
        thermalPreference: this.thermalPreference,
        sessionId: this.sheetSessionId,
        onSelect: (itemId: string) => {
          this.handleSlotChange(this.pickerCategory, itemId);
          this.closeSheet();
        },
        onQuickAdd: (cat: ClothingCategory) => {
          this.editingItem = null;
          this.addInitialCategory = cat;
          this.sheetSessionId += 1;
          this.activeSheet = ActiveSheetType.ADD_EDIT_CLOTHING;
        },
        onClose: () => {
          this.closeSheet();
        }
      })
    } else if (this.activeSheet === ActiveSheetType.CITY_PICKER) {
      CityPickerSheet({
        currentCityName: this.selectedCity.name,
        offlineOnlyMode: this.offlineOnlyMode,
        sessionId: this.sheetSessionId,
        onSelectCity: (city: CityPreset) => {
          this.handleSelectCity(city);
        },
        onDetectGpsCity: () => {
          this.handleDetectGpsCity();
        },
        onClose: () => {
          this.closeSheet();
        }
      })
    } else if (this.activeSheet === ActiveSheetType.OFFLINE_WEATHER) {
      OfflineWeatherSheet({
        currentWeather: this.getActiveWeather(),
        thermalPreference: this.thermalPreference,
        sessionId: this.sheetSessionId,
        onApplyWeather: (w: WeatherInfo) => {
          this.handleApplyManualWeather(w);
        },
        onClose: () => {
          this.closeSheet();
        }
      })
    }
  }
}
