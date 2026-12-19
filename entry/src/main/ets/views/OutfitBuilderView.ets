import {
  CATEGORY_ORDER,
  ClothingCategory,
  ClothingItem,
  formatWarmth,
  getCategoryMeta,
  getColorMeta
} from '../model/ClothingModels';
import {
  getSelectionSlotId,
  isCategoryLocked,
  OCCASION_OPTIONS,
  OutfitLockState,
  OutfitSelection,
  OutfitThermalEvaluation,
  selectionHasAnyItem
} from '../model/OutfitModels';
import {
  getWeatherConditionMeta,
  ThermalPreference,
  WeatherInfo
} from '../model/WeatherModels';
import { evaluateOutfitForWeather } from '../engine/WarmthCalculator';
import { resolveSelectionItems } from '../engine/OutfitRecommender';
import { UserAvatarProfile } from '../model/AvatarModels';
import { GarmentVisualCard } from '../components/GarmentVisualCard';
import { VirtualTryOnStage } from '../components/VirtualTryOnStage';

/**
 * Tab 2：真人头像试衣镜 + 选择器互动穿搭搭配台
 * - 支持「🪞 真人试衣镜（左右滑动 / 点击换装）」与「⊞ 6格平铺画布」自由切换
 * - 为外套/上装/内搭/下装/鞋履/配饰 6 个部位提供滑动快切、点击可视化选图、鸿蒙原生滚轮选择器与锁定功能
 * - 实时计算当前搭配总保暖数值、叠穿加成、适宜温度与当前天气契合评估
 */
@Component
export struct OutfitBuilderView {
  @Prop items: ClothingItem[] = [];
  @Prop selection: OutfitSelection = new OutfitSelection();
  @Prop locks: OutfitLockState = new OutfitLockState();
  @Prop activeWeather: WeatherInfo = new WeatherInfo();
  @Prop thermalPreference: ThermalPreference = ThermalPreference.STANDARD;
  @Prop avatarProfile: UserAvatarProfile = new UserAvatarProfile();

  onSlotChange: (category: ClothingCategory, itemId: string) => void = () => {};
  onToggleLock: (category: ClothingCategory) => void = () => {};
  onToggleLockAll: (lockSelected: boolean) => void = () => {};
  onOpenSlotPicker: (category: ClothingCategory) => void = () => {};
  onOpenAvatarStudio: () => void = () => {};
  onSmartShuffle: (matchWeather: boolean) => void = () => {};
  onApplyBestRecommend: () => void = () => {};
  onClearSelection: () => void = () => {};
  onSaveOutfit: (name: string, occasion: string, notes: string) => void = () => {};
  onWearCurrentOutfit: () => void = () => {};

  @State stageMode: string = 'mirror';
  @State showSaveSheet: boolean = false;
  @State outfitNameInput: string = '';
  @State selectedOccasion: string = '日常通勤';
  @State outfitNotesInput: string = '';

  private getSelectedItems(): ClothingItem[] {
    return resolveSelectionItems(this.selection, this.items);
  }

  private getEvaluation(): OutfitThermalEvaluation {
    return evaluateOutfitForWeather(this.getSelectedItems(), this.activeWeather, this.thermalPreference);
  }

  private getItemsByCategory(category: ClothingCategory): ClothingItem[] {
    const list: ClothingItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].category === category) {
        list.push(this.items[i]);
      }
    }
    return list;
  }

  private findItemById(itemId: string): ClothingItem | null {
    if (itemId.length === 0) {
      return null;
    }
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === itemId) {
        return this.items[i];
      }
    }
    return null;
  }

  private hasAnyLockedSlot(): boolean {
    for (let i = 0; i < CATEGORY_ORDER.length; i++) {
      if (isCategoryLocked(this.locks, CATEGORY_ORDER[i])) {
        return true;
      }
    }
    return false;
  }

  private getSlotRenderKey(cat: ClothingCategory, includeLock: boolean): string {
    const slotId: string = getSelectionSlotId(this.selection, cat);
    const chosen: ClothingItem | null = this.findItemById(slotId);
    const rev: number = chosen !== null ? chosen.updatedAt : 0;
    const poolCount: number = this.getItemsByCategory(cat).length;
    if (includeLock) {
      return `${cat}_${slotId}_${rev}_${poolCount}_${isCategoryLocked(this.locks, cat)}`;
    }
    return `${cat}_${slotId}_${rev}`;
  }

  /**
   * 槽位左右一键切款（循环切换：留空 <-> 各件衣物；若该品类暂无衣物则直接打开选图弹窗引导快速入库）
   */
  private cycleSlot(category: ClothingCategory, step: number): void {
    const pool: ClothingItem[] = this.getItemsByCategory(category);
    if (pool.length === 0) {
      this.onOpenSlotPicker(category);
      return;
    }
    const optionIds: string[] = [''];
    for (let i = 0; i < pool.length; i++) {
      optionIds.push(pool[i].id);
    }
    const currentId: string = getSelectionSlotId(this.selection, category);
    let currentIdx: number = optionIds.indexOf(currentId);
    if (currentIdx < 0) {
      currentIdx = 0;
    }
    const nextIdx: number = (currentIdx + step + optionIds.length) % optionIds.length;
    this.onSlotChange(category, optionIds[nextIdx]);
  }

  /**
   * 调用鸿蒙原生滚轮选择器 TextPickerDialog 选择该部位衣物（空品类或预览环境异常时自动降级打开可视化弹窗）
   */
  private openNativeWheelPicker(category: ClothingCategory): void {
    const pool: ClothingItem[] = this.getItemsByCategory(category);
    if (pool.length === 0) {
      this.onOpenSlotPicker(category);
      return;
    }
    const labels: string[] = [`不穿${getCategoryMeta(category).label}（留空）`];
    const ids: string[] = [''];
    for (let i = 0; i < pool.length; i++) {
      const it: ClothingItem = pool[i];
      labels.push(`${it.name}（保暖 ${formatWarmth(it.warmthValue)}）`);
      ids.push(it.id);
    }

    const currentId: string = getSelectionSlotId(this.selection, category);
    let selectedIndex: number = ids.indexOf(currentId);
    if (selectedIndex < 0) {
      selectedIndex = 0;
    }

    const pickerOptions: TextPickerDialogOptions = {
      range: labels,
      selected: selectedIndex,
      canLoop: false,
      onAccept: (result: TextPickerResult) => {
        const pickedIdx: number = typeof result.index === 'number' ? result.index : 0;
        if (pickedIdx >= 0 && pickedIdx < ids.length) {
          this.onSlotChange(category, ids[pickedIdx]);
        }
      }
    };
    try {
      this.getUIContext().showTextPickerDialog(pickerOptions);
    } catch (_err) {
      this.onOpenSlotPicker(category);
    }
  }

  private openSaveDialog(): void {
    const ev: OutfitThermalEvaluation = this.getEvaluation();
    this.outfitNameInput = `${this.activeWeather.conditionText} ${ev.suitableTempMin}~${ev.suitableTempMax}°C 搭配`;
    this.outfitNotesInput = '';
    this.showSaveSheet = true;
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 14 }) {
          // 顶部标题与天气速览
          Row() {
            Column({ space: 2 }) {
              Text('穿搭搭配台')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F1D1A')
              Text('左右滑动或点击自由搭配，实时测算整套保暖度')
                .fontSize(12)
                .fontColor('#7D7870')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .margin({ right: 8 })
            .alignItems(HorizontalAlign.Start)

            Row({ space: 4 }) {
              Text(getWeatherConditionMeta(this.activeWeather.condition).iconText).fontSize(14)
              Text(`${Math.round(this.activeWeather.currentTemp)}°C`)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F1D1A')
            }
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF')
            .borderRadius(99)
            .border({ width: 1, color: '#ECE7DF' })
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Center)

          // 1. 实时保暖度仪表盘卡片
          this.ThermalGaugeCard(this.getEvaluation())

          // 2. 搭配快捷操作栏（随天气随机 / 今日最佳 / 锁定切换 / 清空）
          Row({ space: 6 }) {
            Button('🎲 随天气搭', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#C86D51')
              .borderRadius(12)
              .padding({ left: 4, right: 4 })
              .onClick(() => this.onSmartShuffle(true))

            Button('✨ 今日最佳', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(38)
              .fontSize(12)
              .fontColor('#3D3A35')
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E6E0D6' })
              .borderRadius(12)
              .padding({ left: 4, right: 4 })
              .onClick(() => this.onApplyBestRecommend())

            Button(this.hasAnyLockedSlot() ? '🔓 解锁' : '🔒 锁选', { type: ButtonType.Normal })
              .height(38)
              .fontSize(11)
              .fontColor(this.hasAnyLockedSlot() ? '#FFFFFF' : '#57534C')
              .backgroundColor(this.hasAnyLockedSlot() ? '#2F2C28' : '#FFFFFF')
              .border({ width: 1, color: this.hasAnyLockedSlot() ? '#2F2C28' : '#E6E0D6' })
              .borderRadius(12)
              .padding({ left: 9, right: 9 })
              .onClick(() => this.onToggleLockAll(!this.hasAnyLockedSlot()))

            Button('清空', { type: ButtonType.Normal })
              .height(38)
              .fontSize(11)
              .fontColor('#6E6A63')
              .backgroundColor('#EFECE6')
              .borderRadius(12)
              .padding({ left: 10, right: 10 })
              .onClick(() => this.onClearSelection())
          }
          .width('100%')

          // 3. 展示视图切换条：真人试衣镜（左右滑+点击） vs 6格平铺画布
          Row({ space: 8 }) {
            Text('🪞 真人试衣镜')
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .maxLines(1)
              .fontWeight(this.stageMode === 'mirror' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.stageMode === 'mirror' ? '#FFFFFF' : '#57534C')
              .padding({ top: 8, bottom: 8 })
              .backgroundColor(this.stageMode === 'mirror' ? '#2F2C28' : '#FFFFFF')
              .borderRadius(12)
              .border({ width: 1, color: this.stageMode === 'mirror' ? '#2F2C28' : '#ECE7DF' })
              .onClick(() => {
                this.stageMode = 'mirror';
              })

            Text('⊞ 6 格平铺画布')
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .maxLines(1)
              .fontWeight(this.stageMode === 'grid' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.stageMode === 'grid' ? '#FFFFFF' : '#57534C')
              .padding({ top: 8, bottom: 8 })
              .backgroundColor(this.stageMode === 'grid' ? '#2F2C28' : '#FFFFFF')
              .borderRadius(12)
              .border({ width: 1, color: this.stageMode === 'grid' ? '#2F2C28' : '#ECE7DF' })
              .onClick(() => {
                this.stageMode = 'grid';
              })
          }
          .width('100%')

          if (this.stageMode === 'mirror') {
            VirtualTryOnStage({
              items: this.items,
              selection: this.selection,
              locks: this.locks,
              avatarProfile: this.avatarProfile,
              onCycleSlot: (cat: ClothingCategory, step: number) => {
                this.cycleSlot(cat, step);
              },
              onOpenSlotPicker: (cat: ClothingCategory) => {
                this.onOpenSlotPicker(cat);
              },
              onOpenAvatarStudio: () => {
                this.onOpenAvatarStudio();
              }
            })
          } else {
            // 可视化平铺搭配画布（3x2 展板）
            Column({ space: 10 }) {
              Row() {
                Text('搭配全景画布')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#1F1D1A')
                Text(`已选 ${this.getSelectedItems().length} / 6 件 · 点任意槽位可更换`)
                  .fontSize(11)
                  .fontColor('#8A847B')
              }
              .width('100%')
              .justifyContent(FlexAlign.SpaceBetween)
              .alignItems(VerticalAlign.Center)

              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(CATEGORY_ORDER, (cat: ClothingCategory) => {
                  this.CollageSlotTile(cat)
                }, (cat: ClothingCategory) => this.getSlotRenderKey(cat, false))
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(18)
            .border({ width: 1, color: '#ECE7DF' })
          }

          // 4. 六大部位衣物选择器列表（支持整行选图 + 左右快切 + 原生滚轮选择器 + 锁定）
          Column({ space: 10 }) {
            Column({ space: 2 }) {
              Text('分部位衣物选择器')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#1F1D1A')
              Text('点击单品行打开图选弹窗，或用下方按钮快切 / 滚轮 / 锁定')
                .fontSize(11)
                .fontColor('#8A847B')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            ForEach(CATEGORY_ORDER, (cat: ClothingCategory) => {
              this.SlotSelectorRow(cat)
            }, (cat: ClothingCategory) => this.getSlotRenderKey(cat, true))
          }
          .width('100%')

          // 5. 底部保存与穿着按钮
          Row({ space: 10 }) {
            Button('💾 保存穿搭方案', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#2F2C28')
              .borderRadius(14)
              .enabled(selectionHasAnyItem(this.selection))
              .opacity(selectionHasAnyItem(this.selection) ? 1.0 : 0.45)
              .onClick(() => this.openSaveDialog())

            Button('✓ 今日穿这套', { type: ButtonType.Normal })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#C86D51')
              .borderRadius(14)
              .enabled(selectionHasAnyItem(this.selection))
              .opacity(selectionHasAnyItem(this.selection) ? 1.0 : 0.45)
              .onClick(() => this.onWearCurrentOutfit())
          }
          .width('100%')
          .margin({ top: 4 })

          Blank().height(20)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 16 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
    .bindSheet($$this.showSaveSheet, this.SaveOutfitSheetBuilder(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      showClose: false,
      backgroundColor: '#F6F5F1'
    })
  }

  @Builder
  ThermalGaugeCard(ev: OutfitThermalEvaluation) {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text('当前总保暖值')
              .fontSize(12)
              .fontColor('#7D7870')
            if (ev.layerBonus > 0) {
              Text(`叠穿 +${formatWarmth(ev.layerBonus)}`)
                .fontSize(10)
                .fontColor('#2B7A67')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor('#E6F5F0')
                .borderRadius(8)
            }
          }
          Row({ space: 6 }) {
            Text(`🔥 ${formatWarmth(ev.totalWarmth)}`)
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
            Text(`/ 目标 ${formatWarmth(ev.targetWarmth)}`)
              .fontSize(12)
              .fontColor('#8A847B')
              .margin({ top: 7 })
          }
        }
        .layoutWeight(1)
        .margin({ right: 8 })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 4 }) {
          Text(ev.comfortTitle)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(ev.comfortColor)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(ev.comfortBg)
            .borderRadius(12)
          Text(`适宜 ${ev.suitableTempMin}°C ~ ${ev.suitableTempMax}°C`)
            .fontSize(11)
            .fontColor('#6E6A63')
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Progress({
        value: Math.min(ev.totalWarmth, 30),
        total: Math.max(ev.targetWarmth * 1.25, ev.totalWarmth, 10),
        type: ProgressType.Linear
      })
        .width('100%')
        .height(7)
        .color(ev.comfortColor)
        .backgroundColor('#EFECE6')
        .borderRadius(4)

      if (ev.advisories.length > 0) {
        Column({ space: 3 }) {
          ForEach(ev.advisories, (tip: string, idx: number) => {
            Text(`• ${tip}`)
              .fontSize(11)
              .fontColor('#5E5A53')
              .lineHeight(16)
              .width('100%')
          }, (tip: string, idx: number) => `${idx}_${tip}`)
        }
        .width('100%')
        .padding(10)
        .backgroundColor('#FAF8F4')
        .borderRadius(12)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
    .border({ width: 1, color: '#ECE7DF' })
  }

  @Builder
  CollageSlotTile(cat: ClothingCategory) {
    Column({ space: 4 }) {
      if (this.findItemById(getSelectionSlotId(this.selection, cat)) !== null) {
        GarmentVisualCard({
          item: this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem,
          cardHeight: 82,
          compact: true
        })
        Text((this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).name)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1F1D1A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      } else {
        Column({ space: 4 }) {
          Text(getCategoryMeta(cat).iconText)
            .fontSize(22)
            .opacity(0.45)
          Text(`+ ${getCategoryMeta(cat).label}`)
            .fontSize(11)
            .fontColor('#8A847B')
        }
        .width('100%')
        .height(82)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#FAF8F4')
        .borderRadius(12)
        .border({ width: 1, color: '#E2DDD4', style: BorderStyle.Dashed })

        Text('未选择')
          .fontSize(11)
          .fontColor('#A39D94')
      }
    }
    .width('31.5%')
    .margin({ bottom: 8 })
    .alignItems(HorizontalAlign.Start)
    .onClick(() => this.onOpenSlotPicker(cat))
  }

  /**
   * 部位选择器卡片（两行清晰分层）：
   * - 上半行整行可点（含左侧品类图标与名称）打开可视化衣物选择器
   * - 下半行独立操作条提供「上一件 / 下一件 / 原生滚轮 / 锁定」，大热区、不挤压文字、无嵌套冒泡
   */
  @Builder
  SlotSelectorRow(cat: ClothingCategory) {
    Column({ space: 8 }) {
      // 第一行：完整可读的当前已选单品区（整行响应点击打开可视化选择器）
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(getCategoryMeta(cat).iconText).fontSize(18)
          Text(getCategoryMeta(cat).shortLabel)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor('#4E4A44')
        }
        .width(44)
        .padding({ top: 4, bottom: 4 })
        .backgroundColor('#F7F5F0')
        .borderRadius(10)
        .alignItems(HorizontalAlign.Center)

        Column({ space: 3 }) {
          if (this.findItemById(getSelectionSlotId(this.selection, cat)) !== null) {
            Row({ space: 5 }) {
              Row()
                .width(9)
                .height(9)
                .borderRadius(4.5)
                .backgroundColor(getColorMeta((this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).color).hex)
                .border({ width: 1, color: '#00000022' })
              Text((this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).name)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1F1D1A')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')

            Row({ space: 8 }) {
              Text(`🔥 保暖 ${formatWarmth((this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).warmthValue)}`)
                .fontSize(11)
                .fontColor('#C86D51')
                .fontWeight(FontWeight.Medium)
              Text(`${getColorMeta((this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).color).label} · ${(this.findItemById(getSelectionSlotId(this.selection, cat)) as ClothingItem).material}`)
                .fontSize(11)
                .fontColor('#8A847B')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
          } else {
            Text(`未选${getCategoryMeta(cat).label}（点击选择）`)
              .fontSize(14)
              .fontColor('#7D7870')
            Text(`衣柜可选 ${this.getItemsByCategory(cat).length} 件`)
              .fontSize(11)
              .fontColor('#ABA59B')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('更换 ›')
          .fontSize(12)
          .fontColor('#9C968C')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.onOpenSlotPicker(cat))

      Divider().color('#F4F1EA')

      // 第二行：独立触控操作栏（ButtonType.Normal 确保圆角与 0 内边距生效，大热区不截断文字）
      Row({ space: 8 }) {
        Button('‹ 上一件', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#3D3A35')
          .backgroundColor('#F4F1EA')
          .borderRadius(9)
          .padding(0)
          .onClick(() => this.cycleSlot(cat, -1))

        Button('下一件 ›', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#3D3A35')
          .backgroundColor('#F4F1EA')
          .borderRadius(9)
          .padding(0)
          .onClick(() => this.cycleSlot(cat, 1))

        Button('滚轮快选', { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .fontColor('#C86D51')
          .backgroundColor('#FCECE7')
          .borderRadius(9)
          .padding(0)
          .onClick(() => this.openNativeWheelPicker(cat))

        Button(isCategoryLocked(this.locks, cat) ? '🔒 已锁' : '🔓 锁定', { type: ButtonType.Normal })
          .width(72)
          .height(34)
          .fontSize(11)
          .fontColor(isCategoryLocked(this.locks, cat) ? '#FFFFFF' : '#57534C')
          .backgroundColor(isCategoryLocked(this.locks, cat) ? '#2F2C28' : '#F4F1EA')
          .borderRadius(9)
          .padding(0)
          .onClick(() => this.onToggleLock(cat))
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(15)
    .border({
      width: isCategoryLocked(this.locks, cat) ? 1.2 : 1,
      color: isCategoryLocked(this.locks, cat) ? '#2F2C28' : '#ECE7DF'
    })
  }

  @Builder
  SaveOutfitSheetBuilder() {
    Column() {
      Row() {
        Text('保存当前穿搭方案')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
        Button('取消')
          .fontSize(14)
          .fontColor('#6E6A63')
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showSaveSheet = false;
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 18, right: 18, top: 14, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          TextInput({ text: this.outfitNameInput, placeholder: '给这套搭配起个名字，如 初冬通勤风衣装' })
            .height(44)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .onChange((val: string) => {
              this.outfitNameInput = val;
            })

          Text('适用场合')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3D3A35')
            .width('100%')

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(OCCASION_OPTIONS, (occ: string) => {
              Text(occ)
                .fontSize(12)
                .fontColor(this.selectedOccasion === occ ? '#FFFFFF' : '#4E4A44')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.selectedOccasion === occ ? '#C86D51' : '#FFFFFF')
                .borderRadius(14)
                .border({ width: 1, color: this.selectedOccasion === occ ? '#C86D51' : '#ECE7DF' })
                .onClick(() => {
                  this.selectedOccasion = occ;
                })
            }, (occ: string) => `${occ}_${this.selectedOccasion === occ ? 1 : 0}`)
          }
          .width('100%')

          TextInput({ text: this.outfitNotesInput, placeholder: '搭配备注（选填）' })
            .height(42)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .onChange((val: string) => {
              this.outfitNotesInput = val;
            })

          Button('确认保存到本地穿搭库', { type: ButtonType.Normal })
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor('#C86D51')
            .borderRadius(14)
            .onClick(() => {
              const finalName: string = this.outfitNameInput.trim().length > 0
                ? this.outfitNameInput.trim()
                : `${this.selectedOccasion}搭配`;
              this.onSaveOutfit(finalName, this.selectedOccasion, this.outfitNotesInput.trim());
              this.showSaveSheet = false;
            })

          Blank().height(16)
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 6, bottom: 18 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
