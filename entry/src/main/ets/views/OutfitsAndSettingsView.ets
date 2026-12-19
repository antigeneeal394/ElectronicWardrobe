import { promptAction } from '@kit.ArkUI';
import { ClothingItem, formatWarmth } from '../model/ClothingModels';
import { OCCASION_OPTIONS, OutfitSelection, SavedOutfit } from '../model/OutfitModels';
import { ThermalPreference } from '../model/WeatherModels';
import { UserAvatarProfile } from '../model/AvatarModels';
import { resolveSelectionItems } from '../engine/OutfitRecommender';
import { ImageStorageService } from '../service/ImageStorageService';
import { formatSyncTimestamp, SystemSyncMeta } from '../data/BackupMigrationHelper';

interface ThermalPrefOption {
  pref: ThermalPreference;
  title: string;
  desc: string;
}

const THERMAL_PREF_OPTIONS: ThermalPrefOption[] = [
  { pref: ThermalPreference.FEEL_COLD, title: '偏怕冷', desc: '目标保暖 +2.0' },
  { pref: ThermalPreference.STANDARD, title: '标准体感', desc: '基准推荐 0' },
  { pref: ThermalPreference.FEEL_WARM, title: '偏怕热', desc: '目标保暖 -2.0' }
];

const SYSTEM_BACKUP_SCOPES: string[] = [
  '✓ SQLite 衣柜与穿搭',
  '✓ 衣物原图与透明抠图',
  '✓ 真人抠脸头像',
  '✓ 温感与离线偏好'
];

/**
 * Tab 4：已保存穿搭库 + 真人头像抠图管理 + 离线设置与原生换机/云备份管理页
 */
@Component
export struct OutfitsAndSettingsView {
  @Prop items: ClothingItem[] = [];
  @Prop savedOutfits: SavedOutfit[] = [];
  @Prop offlineOnlyMode: boolean = false;
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop isRdbPersistent: boolean = true;
  @Prop cachedWeatherCities: number = 0;
  @Prop avatarProfile: UserAvatarProfile = new UserAvatarProfile();
  @Prop isBatchCutting: boolean = false;
  @Prop systemSyncMeta: SystemSyncMeta = new SystemSyncMeta();
  @Prop isPreparingSystemBackup: boolean = false;
  @Prop autoLocalBackupEnabled: boolean = true;
  @Prop isTransferringExternalBackup: boolean = false;

  onLoadOutfitToBuilder: (selection: OutfitSelection) => void = () => {};
  onWearSavedOutfit: (outfit: SavedOutfit) => void = () => {};
  onDeleteSavedOutfit: (outfitId: string) => void = () => {};
  onToggleOfflineOnly: (enabled: boolean) => void = () => {};
  onToggleAutoLocalBackup: (enabled: boolean) => void = () => {};
  onChangeThermalPreference: (pref: ThermalPreference) => void = () => {};
  onOpenAvatarStudio: () => void = () => {};
  onBatchCutoutPhotos: () => void = () => {};
  onPrepareSystemBackup: () => void = () => {};
  onExportToFileManager: () => void = () => {};
  onImportFromFileManager: () => void = () => {};
  onExportOfflineBackup: () => void = () => {};
  onImportOfflineBackup: () => void = () => {};
  onSeedDemoData: () => void = () => {};

  @State occasionFilter: string = '全部';

  private getAvatarUri(): string {
    if (this.avatarProfile.faceCutoutPath.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(this.avatarProfile.faceCutoutPath);
  }

  private getCutoutGarmentCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].isCutout && this.items[i].imagePath.length > 0) {
        count += 1;
      }
    }
    return count;
  }

  private getPendingCutoutCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].imagePath.length > 0 && !this.items[i].isCutout) {
        count += 1;
      }
    }
    return count;
  }

  private async confirmDeleteOutfit(outfit: SavedOutfit): Promise<void> {
    try {
      const res: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: '删除穿搭方案',
        message: `确定删除「${outfit.name}」吗？（不会删除衣柜里的单品）`,
        buttons: [
          { text: '取消', color: '#6E6A63' },
          { text: '删除', color: '#C4473A' }
        ]
      });
      if (res.index === 1) {
        this.onDeleteSavedOutfit(outfit.id);
      }
    } catch (_err) {
      // 用户关闭弹窗时不误删
    }
  }

  private getFilteredOutfits(): SavedOutfit[] {
    if (this.occasionFilter === '全部') {
      return this.savedOutfits;
    }
    const result: SavedOutfit[] = [];
    for (let i = 0; i < this.savedOutfits.length; i++) {
      if (this.savedOutfits[i].occasion === this.occasionFilter) {
        result.push(this.savedOutfits[i]);
      }
    }
    return result;
  }

  private getOutfitItemNames(outfit: SavedOutfit): string[] {
    const resolved: ClothingItem[] = resolveSelectionItems(outfit.selection, this.items);
    const names: string[] = [];
    for (let i = 0; i < resolved.length; i++) {
      names.push(`${resolved[i].name} (${formatWarmth(resolved[i].warmthValue)})`);
    }
    return names;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('穿搭方案与离线设置')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .width('100%')

        // 0. 真人头像抠脸与衣物自动抠图工作台入口卡片
        Column({ space: 12 }) {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.getAvatarUri().length > 0) {
                Image(this.getAvatarUri())
                  .width(50)
                  .height(54)
                  .objectFit(ImageFit.Contain)
              } else {
                Text('👩').fontSize(26)
              }
            }
            .width(56)
            .height(56)
            .backgroundColor('#FAF6EE')
            .borderRadius(16)
            .border({ width: 1, color: '#EAE2D6' })
            .onClick(() => this.onOpenAvatarStudio())

            Column({ space: 3 }) {
              Text('真人试衣头像 · 端侧离线抠图')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F1D1A')
              Text(this.getAvatarUri().length > 0
                ? `已抠出真人头像 · 已抠图衣物 ${this.getCutoutGarmentCount()} 件`
                : `上传照片自动抠脸试穿 · 已抠图衣物 ${this.getCutoutGarmentCount()} 件`)
                .fontSize(11)
                .fontColor('#7D7870')
                .lineHeight(16)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            Button(this.getAvatarUri().length > 0 ? '👩 更换 / 微调头像' : '📷 上传真人头像抠脸', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#C86D51')
              .borderRadius(12)
              .onClick(() => this.onOpenAvatarStudio())

            Button(
              this.isBatchCutting
                ? '批量抠图中...'
                : (this.getPendingCutoutCount() > 0 ? `✨ 补抠 ${this.getPendingCutoutCount()} 件` : '✨ 检查补抠'),
              { type: ButtonType.Normal }
            )
              .height(38)
              .fontSize(12)
              .fontColor('#2B7A67')
              .backgroundColor('#E6F5F0')
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .enabled(!this.isBatchCutting)
              .onClick(() => this.onBatchCutoutPhotos())
          }
          .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        // 1. 已保存搭配库
        Column({ space: 10 }) {
          Row() {
            Text(`已收藏穿搭方案 (${this.savedOutfits.length})`)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              Text('全部')
                .fontSize(12)
                .fontColor(this.occasionFilter === '全部' ? '#FFFFFF' : '#4E4A44')
                .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                .backgroundColor(this.occasionFilter === '全部' ? '#2F2C28' : '#FFFFFF')
                .borderRadius(14)
                .border({ width: 1, color: this.occasionFilter === '全部' ? '#2F2C28' : '#ECE7DF' })
                .onClick(() => {
                  this.occasionFilter = '全部';
                })

              ForEach(OCCASION_OPTIONS, (occ: string) => {
                Text(occ)
                  .fontSize(12)
                  .fontColor(this.occasionFilter === occ ? '#FFFFFF' : '#4E4A44')
                  .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                  .backgroundColor(this.occasionFilter === occ ? '#C86D51' : '#FFFFFF')
                  .borderRadius(14)
                  .border({ width: 1, color: this.occasionFilter === occ ? '#C86D51' : '#ECE7DF' })
                  .onClick(() => {
                    this.occasionFilter = occ;
                  })
              }, (occ: string) => `${occ}_${this.occasionFilter === occ ? 1 : 0}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .width('100%')

          if (this.getFilteredOutfits().length === 0) {
            Column({ space: 6 }) {
              Text('暂无保存的穿搭方案')
                .fontSize(14)
                .fontColor('#7D7870')
              Text('在「试衣搭配」挑选满意衣物后点击保存，即可建立个人离线灵感库')
                .fontSize(12)
                .fontColor('#9C968C')
            }
            .width('100%')
            .padding(24)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
          } else {
            ForEach(this.getFilteredOutfits(), (outfit: SavedOutfit) => {
              this.SavedOutfitCard(outfit)
            }, (outfit: SavedOutfit) => `${outfit.id}_${outfit.wearCount}_${outfit.updatedAt}_${this.getOutfitItemNames(outfit).join('|')}`)
          }
        }
        .width('100%')

        // 2. 离线与个人温感偏好设置
        Column({ space: 14 }) {
          Text('离线模式与温感校准')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
            .width('100%')

          // 纯离线开关
          Row() {
            Column({ space: 3 }) {
              Text('纯离线运行模式')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
              Text('开启后完全禁止网络请求，仅使用本地 SQLite 缓存与手动调温')
                .fontSize(11)
                .fontColor('#7D7870')
                .lineHeight(16)
            }
            .layoutWeight(1)
            .margin({ right: 10 })
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.offlineOnlyMode })
              .selectedColor('#2B7A67')
              .onChange((isOn: boolean) => this.onToggleOfflineOnly(isOn))
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Divider().color('#F2EEE7')

          // 个人体感偏好
          Column({ space: 8 }) {
            Text('个人怕冷 / 怕热体感偏好')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1F1D1A')
              .width('100%')
            Text('影响天气目标保暖值的自动偏移量，立即作用于所有推荐与搭配评估')
              .fontSize(11)
              .fontColor('#7D7870')
              .width('100%')

            Row({ space: 8 }) {
              ForEach(THERMAL_PREF_OPTIONS, (opt: ThermalPrefOption) => {
                Column({ space: 2 }) {
                  Text(opt.title)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.thermalPreference === opt.pref ? '#FFFFFF' : '#1F1D1A')
                  Text(opt.desc)
                    .fontSize(10)
                    .fontColor(this.thermalPreference === opt.pref ? '#FFE7DB' : '#8A847B')
                }
                .layoutWeight(1)
                .padding({ top: 10, bottom: 10 })
                .backgroundColor(this.thermalPreference === opt.pref ? '#C86D51' : '#F6F4EF')
                .borderRadius(12)
                .onClick(() => this.onChangeThermalPreference(opt.pref))
              }, (opt: ThermalPrefOption) => `${opt.pref}_${this.thermalPreference === opt.pref ? 1 : 0}`)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        // 3. 自动备份与鸿蒙原生换机 / 云同步状态卡片
        Column({ space: 12 }) {
          Row() {
            Text('自动备份与换机同步')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ right: 8 })
            Text(this.autoLocalBackupEnabled ? '本地+系统双保护' : '已接入系统备份')
              .fontSize(11)
              .fontColor('#2B7A67')
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor('#E6F5F0')
              .borderRadius(10)
              .flexShrink(0)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)

          // 本地变动静默自动快照开关（不依赖云空间会员）
          Row() {
            Column({ space: 3 }) {
              Text('本地变动静默自动快照')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
              Text('每次新增/修改衣物、穿搭或头像后，静默刷新本地快照与 SQLite 备份，无需云空间会员')
                .fontSize(11)
                .fontColor('#7D7870')
                .lineHeight(16)
            }
            .layoutWeight(1)
            .margin({ right: 10 })
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.autoLocalBackupEnabled })
              .selectedColor('#2B7A67')
              .onChange((isOn: boolean) => this.onToggleAutoLocalBackup(isOn))
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(SYSTEM_BACKUP_SCOPES, (scope: string) => {
              Text(scope)
                .fontSize(11)
                .fontColor('#3F5D54')
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor('#F2F7F5')
                .borderRadius(8)
            }, (scope: string) => scope)
          }
          .width('100%')

          Column({ space: 6 }) {
            Row() {
              Text('本地静默自动快照')
                .fontSize(11)
                .fontColor('#7D7870')
              Text(formatSyncTimestamp(this.systemSyncMeta.lastAutoBackupAt))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            if (this.systemSyncMeta.lastAutoBackupSummary.length > 0) {
              Text(this.systemSyncMeta.lastAutoBackupSummary)
                .fontSize(10)
                .fontColor('#6E6A63')
                .lineHeight(15)
                .width('100%')
            }

            Divider().color('#EFEAE0')

            Row() {
              Text('系统换机 / 云备份快照')
                .fontSize(11)
                .fontColor('#7D7870')
              Text(formatSyncTimestamp(this.systemSyncMeta.lastSystemBackupAt))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            if (this.systemSyncMeta.lastBackupSummary.length > 0) {
              Text(this.systemSyncMeta.lastBackupSummary)
                .fontSize(10)
                .fontColor('#6E6A63')
                .lineHeight(15)
                .width('100%')
            }

            Divider().color('#EFEAE0')

            Row() {
              Text('最近换机 / 云端恢复')
                .fontSize(11)
                .fontColor('#7D7870')
              Text(formatSyncTimestamp(this.systemSyncMeta.lastSystemRestoreAt))
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            if (this.systemSyncMeta.lastRestoreSummary.length > 0) {
              Text(this.systemSyncMeta.lastRestoreSourceVersion.length > 0
                ? `${this.systemSyncMeta.lastRestoreSummary} · 来源 v${this.systemSyncMeta.lastRestoreSourceVersion}`
                : this.systemSyncMeta.lastRestoreSummary)
                .fontSize(10)
                .fontColor('#2B7A67')
                .lineHeight(15)
                .width('100%')
            }
          }
          .width('100%')
          .padding(10)
          .backgroundColor('#FAF8F4')
          .borderRadius(12)

          Button(
            this.isPreparingSystemBackup ? '正在落盘校验快照...' : '☁️ 立即落盘换机 / 云备份快照',
            { type: ButtonType.Normal }
          )
            .width('100%')
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor('#2B7A67')
            .borderRadius(12)
            .enabled(!this.isPreparingSystemBackup)
            .onClick(() => this.onPrepareSystemBackup())

          Text('华为「手机克隆」换机时按需自动迁移；「云空间云备份」由系统在充电锁屏连 Wi-Fi 时按 1~7 天周期自动执行（三方应用数据需云空间会员）。')
            .fontSize(11)
            .fontColor('#7D7870')
            .lineHeight(16)
            .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        // 4. 本地数据库与外部文件导入导出
        Column({ space: 12 }) {
          Row() {
            Text('本地数据库与文件备份')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ right: 8 })
            Text(this.isRdbPersistent ? 'SQLite 已就绪' : '预览内存模式')
              .fontSize(11)
              .fontColor(this.isRdbPersistent ? '#2B7A67' : '#B87224')
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor(this.isRdbPersistent ? '#E6F5F0' : '#FDF3E4')
              .borderRadius(10)
              .flexShrink(0)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            this.StatMiniBox('入库衣物', `${this.items.length} 件`)
            this.StatMiniBox('穿搭方案', `${this.savedOutfits.length} 套`)
            this.StatMiniBox('离线城市缓存', `${this.cachedWeatherCities} 城`)
          }
          .width('100%')

          Row({ space: 8 }) {
            Button(
              this.isTransferringExternalBackup ? '处理中...' : '📤 导出到文件管理',
              { type: ButtonType.Normal }
            )
              .layoutWeight(1)
              .height(40)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#2B7A67')
              .backgroundColor('#E6F5F0')
              .borderRadius(12)
              .enabled(!this.isTransferringExternalBackup)
              .onClick(() => this.onExportToFileManager())

            Button(
              this.isTransferringExternalBackup ? '处理中...' : '📥 从外部文件导入',
              { type: ButtonType.Normal }
            )
              .layoutWeight(1)
              .height(40)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3D3A35')
              .backgroundColor('#F2EFE9')
              .borderRadius(12)
              .enabled(!this.isTransferringExternalBackup)
              .onClick(() => this.onImportFromFileManager())
          }
          .width('100%')

          Text(this.systemSyncMeta.lastExternalExportAt > 0
            ? `最近外部导出：${formatSyncTimestamp(this.systemSyncMeta.lastExternalExportAt)}${this.systemSyncMeta.lastExternalExportSummary.length > 0 ? ' · ' + this.systemSyncMeta.lastExternalExportSummary : ''}`
            : '导出单文件完整备份包（内嵌透明抠图与真人头像），可存网盘、发微信或跨账号导入新机')
            .fontSize(11)
            .fontColor('#7D7870')
            .lineHeight(16)
            .width('100%')

          Row({ space: 8 }) {
            Button('保存沙箱副本', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor('#555049')
              .backgroundColor('#F7F5F0')
              .borderRadius(12)
              .onClick(() => this.onExportOfflineBackup())

            Button('从本地快照恢复', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(36)
              .fontSize(12)
              .fontColor('#555049')
              .backgroundColor('#F7F5F0')
              .borderRadius(12)
              .onClick(() => this.onImportOfflineBackup())
          }
          .width('100%')

          Button('补充内置 20 件四季示例衣物（便于演示）', { type: ButtonType.Normal })
            .width('100%')
            .height(38)
            .fontSize(12)
            .fontColor('#C86D51')
            .backgroundColor('#FCECE7')
            .borderRadius(12)
            .onClick(() => this.onSeedDemoData())
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 1, color: '#ECE7DF' })

        Blank().height(20)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .backgroundColor('#F6F5F1')
    .scrollBar(BarState.Off)
  }

  @Builder
  StatMiniBox(label: string, value: string) {
    Column({ space: 2 }) {
      Text(value)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1F1D1A')
      Text(label)
        .fontSize(10)
        .fontColor('#8A847B')
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .backgroundColor('#FAF8F4')
    .borderRadius(12)
  }

  @Builder
  SavedOutfitCard(outfit: SavedOutfit) {
    Column({ space: 8 }) {
      Row() {
        Row({ space: 6 }) {
          Text(outfit.name)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F1D1A')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Text(outfit.occasion)
            .fontSize(10)
            .fontColor('#C86D51')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#FCECE7')
            .borderRadius(8)
            .flexShrink(0)
        }
        .layoutWeight(1)
        .margin({ right: 8 })
        .alignItems(VerticalAlign.Center)

        Text(`🔥 ${formatWarmth(outfit.totalWarmth)}`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#C86D51')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Text(`适宜气温 ${outfit.suitableTempMin}°C ~ ${outfit.suitableTempMax}°C · 已穿 ${outfit.wearCount} 次`)
        .fontSize(11)
        .fontColor('#7D7870')
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.getOutfitItemNames(outfit), (label: string, idx: number) => {
          Text(label)
            .fontSize(11)
            .fontColor('#4E4A44')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .margin({ right: 6, bottom: 6 })
            .backgroundColor('#F5F2EB')
            .borderRadius(8)
        }, (label: string, idx: number) => `${outfit.id}_item_${idx}_${label}`)
      }
      .width('100%')

      if (outfit.notes.length > 0) {
        Text(outfit.notes)
          .fontSize(11)
          .fontColor('#8A847B')
          .width('100%')
      }

      Row({ space: 8 }) {
        Button('载入搭配台', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#3D3A35')
          .backgroundColor('#F2EFE9')
          .borderRadius(10)
          .onClick(() => this.onLoadOutfitToBuilder(outfit.selection))

        Button('今日穿这套', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(10)
          .onClick(() => this.onWearSavedOutfit(outfit))

        Button('删除', { type: ButtonType.Normal })
          .height(34)
          .fontSize(12)
          .fontColor('#C4473A')
          .backgroundColor('#FDECEB')
          .borderRadius(10)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.confirmDeleteOutfit(outfit);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .border({ width: 1, color: '#ECE7DF' })
  }
}
