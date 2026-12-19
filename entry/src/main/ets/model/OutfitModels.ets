import { ClothingCategory, ClothingItem } from './ClothingModels';

export enum ThermalComfortLevel {
  TOO_COLD = 'too_cold',
  SLIGHTLY_COOL = 'slightly_cool',
  IDEAL = 'ideal',
  SLIGHTLY_WARM = 'slightly_warm',
  TOO_HOT = 'too_hot'
}

export const OCCASION_OPTIONS: string[] = [
  '日常通勤',
  '周末休闲',
  '户外运动',
  '约会聚餐',
  '商旅出差',
  '居家舒适'
];

/**
 * 搭配槽位选择（空字符串表示该槽位不穿/留空）
 */
export class OutfitSelection {
  outerwearId: string = '';
  topId: string = '';
  innerId: string = '';
  bottomId: string = '';
  shoesId: string = '';
  accessoryId: string = '';

  getSlotId(category: ClothingCategory): string {
    switch (category) {
      case ClothingCategory.OUTERWEAR:
        return this.outerwearId;
      case ClothingCategory.TOP:
        return this.topId;
      case ClothingCategory.INNER:
        return this.innerId;
      case ClothingCategory.BOTTOM:
        return this.bottomId;
      case ClothingCategory.SHOES:
        return this.shoesId;
      case ClothingCategory.ACCESSORY:
        return this.accessoryId;
    }
  }

  setSlotId(category: ClothingCategory, itemId: string): void {
    switch (category) {
      case ClothingCategory.OUTERWEAR:
        this.outerwearId = itemId;
        break;
      case ClothingCategory.TOP:
        this.topId = itemId;
        break;
      case ClothingCategory.INNER:
        this.innerId = itemId;
        break;
      case ClothingCategory.BOTTOM:
        this.bottomId = itemId;
        break;
      case ClothingCategory.SHOES:
        this.shoesId = itemId;
        break;
      case ClothingCategory.ACCESSORY:
        this.accessoryId = itemId;
        break;
    }
  }

  getSelectedIds(): string[] {
    const ids: string[] = [];
    if (this.outerwearId.length > 0) {
      ids.push(this.outerwearId);
    }
    if (this.topId.length > 0) {
      ids.push(this.topId);
    }
    if (this.innerId.length > 0) {
      ids.push(this.innerId);
    }
    if (this.bottomId.length > 0) {
      ids.push(this.bottomId);
    }
    if (this.shoesId.length > 0) {
      ids.push(this.shoesId);
    }
    if (this.accessoryId.length > 0) {
      ids.push(this.accessoryId);
    }
    return ids;
  }

  hasAnyItem(): boolean {
    return this.getSelectedIds().length > 0;
  }

  clone(): OutfitSelection {
    const copy = new OutfitSelection();
    copy.outerwearId = this.outerwearId;
    copy.topId = this.topId;
    copy.innerId = this.innerId;
    copy.bottomId = this.bottomId;
    copy.shoesId = this.shoesId;
    copy.accessoryId = this.accessoryId;
    return copy;
  }

  clear(): void {
    this.outerwearId = '';
    this.topId = '';
    this.innerId = '';
    this.bottomId = '';
    this.shoesId = '';
    this.accessoryId = '';
  }

  signature(): string {
    return `${this.outerwearId}|${this.topId}|${this.innerId}|${this.bottomId}|${this.shoesId}|${this.accessoryId}`;
  }
}

/**
 * 搭配槽位锁定状态（随机搭配时保持锁定单品不变）
 */
export class OutfitLockState {
  outerwearLocked: boolean = false;
  topLocked: boolean = false;
  innerLocked: boolean = false;
  bottomLocked: boolean = false;
  shoesLocked: boolean = false;
  accessoryLocked: boolean = false;

  isLocked(category: ClothingCategory): boolean {
    switch (category) {
      case ClothingCategory.OUTERWEAR:
        return this.outerwearLocked;
      case ClothingCategory.TOP:
        return this.topLocked;
      case ClothingCategory.INNER:
        return this.innerLocked;
      case ClothingCategory.BOTTOM:
        return this.bottomLocked;
      case ClothingCategory.SHOES:
        return this.shoesLocked;
      case ClothingCategory.ACCESSORY:
        return this.accessoryLocked;
    }
  }

  toggleLock(category: ClothingCategory): void {
    switch (category) {
      case ClothingCategory.OUTERWEAR:
        this.outerwearLocked = !this.outerwearLocked;
        break;
      case ClothingCategory.TOP:
        this.topLocked = !this.topLocked;
        break;
      case ClothingCategory.INNER:
        this.innerLocked = !this.innerLocked;
        break;
      case ClothingCategory.BOTTOM:
        this.bottomLocked = !this.bottomLocked;
        break;
      case ClothingCategory.SHOES:
        this.shoesLocked = !this.shoesLocked;
        break;
      case ClothingCategory.ACCESSORY:
        this.accessoryLocked = !this.accessoryLocked;
        break;
    }
  }

  clone(): OutfitLockState {
    const copy = new OutfitLockState();
    copy.outerwearLocked = this.outerwearLocked;
    copy.topLocked = this.topLocked;
    copy.innerLocked = this.innerLocked;
    copy.bottomLocked = this.bottomLocked;
    copy.shoesLocked = this.shoesLocked;
    copy.accessoryLocked = this.accessoryLocked;
    return copy;
  }
}

/**
 * 穿搭保暖度评估结果
 */
export class OutfitThermalEvaluation {
  baseWarmth: number = 0;
  layerBonus: number = 0;
  totalWarmth: number = 0;
  targetWarmth: number = 0;
  warmthDelta: number = 0;
  suitableTempMin: number = 20;
  suitableTempMax: number = 28;
  comfortLevel: ThermalComfortLevel = ThermalComfortLevel.IDEAL;
  comfortTitle: string = '保暖适宜';
  comfortColor: string = '#2E7D6B';
  comfortBg: string = '#E6F5F1';
  advisories: string[] = [];
}

/**
 * 已保存的穿搭方案
 */
export class SavedOutfit {
  id: string = '';
  name: string = '';
  occasion: string = '日常通勤';
  selection: OutfitSelection = new OutfitSelection();
  totalWarmth: number = 0;
  suitableTempMin: number = 15;
  suitableTempMax: number = 23;
  notes: string = '';
  isFavorite: boolean = false;
  wearCount: number = 0;
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): SavedOutfit {
    const copy = new SavedOutfit();
    copy.id = this.id;
    copy.name = this.name;
    copy.occasion = this.occasion;
    copy.selection = this.selection.clone();
    copy.totalWarmth = this.totalWarmth;
    copy.suitableTempMin = this.suitableTempMin;
    copy.suitableTempMax = this.suitableTempMax;
    copy.notes = this.notes;
    copy.isFavorite = this.isFavorite;
    copy.wearCount = this.wearCount;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}

/**
 * 天气智能推荐结果项
 */
export class RecommendedOutfit {
  selection: OutfitSelection = new OutfitSelection();
  items: ClothingItem[] = [];
  totalWarmth: number = 0;
  layerBonus: number = 0;
  targetWarmth: number = 0;
  matchScore: number = 0;
  comfortLevel: ThermalComfortLevel = ThermalComfortLevel.IDEAL;
  comfortTitle: string = '';
  suitableTempMin: number = 15;
  suitableTempMax: number = 22;
  reasons: string[] = [];
  tags: string[] = [];
}

/**
 * ArkUI @Prop 深拷贝安全辅助函数（避免 @Prop 深拷贝后丢失原型方法）
 */
export function getSelectionSlotId(selection: OutfitSelection, category: ClothingCategory): string {
  switch (category) {
    case ClothingCategory.OUTERWEAR:
      return selection.outerwearId;
    case ClothingCategory.TOP:
      return selection.topId;
    case ClothingCategory.INNER:
      return selection.innerId;
    case ClothingCategory.BOTTOM:
      return selection.bottomId;
    case ClothingCategory.SHOES:
      return selection.shoesId;
    case ClothingCategory.ACCESSORY:
      return selection.accessoryId;
  }
}

export function setSelectionSlotId(selection: OutfitSelection, category: ClothingCategory, itemId: string): void {
  switch (category) {
    case ClothingCategory.OUTERWEAR:
      selection.outerwearId = itemId;
      break;
    case ClothingCategory.TOP:
      selection.topId = itemId;
      break;
    case ClothingCategory.INNER:
      selection.innerId = itemId;
      break;
    case ClothingCategory.BOTTOM:
      selection.bottomId = itemId;
      break;
    case ClothingCategory.SHOES:
      selection.shoesId = itemId;
      break;
    case ClothingCategory.ACCESSORY:
      selection.accessoryId = itemId;
      break;
  }
}

export function cloneOutfitSelection(selection: OutfitSelection): OutfitSelection {
  const copy = new OutfitSelection();
  copy.outerwearId = selection.outerwearId;
  copy.topId = selection.topId;
  copy.innerId = selection.innerId;
  copy.bottomId = selection.bottomId;
  copy.shoesId = selection.shoesId;
  copy.accessoryId = selection.accessoryId;
  return copy;
}

export function selectionHasAnyItem(selection: OutfitSelection): boolean {
  return selection.outerwearId.length > 0 ||
    selection.topId.length > 0 ||
    selection.innerId.length > 0 ||
    selection.bottomId.length > 0 ||
    selection.shoesId.length > 0 ||
    selection.accessoryId.length > 0;
}

export function isCategoryLocked(locks: OutfitLockState, category: ClothingCategory): boolean {
  switch (category) {
    case ClothingCategory.OUTERWEAR:
      return locks.outerwearLocked;
    case ClothingCategory.TOP:
      return locks.topLocked;
    case ClothingCategory.INNER:
      return locks.innerLocked;
    case ClothingCategory.BOTTOM:
      return locks.bottomLocked;
    case ClothingCategory.SHOES:
      return locks.shoesLocked;
    case ClothingCategory.ACCESSORY:
      return locks.accessoryLocked;
  }
}

export function cloneSavedOutfit(src: SavedOutfit): SavedOutfit {
  const copy = new SavedOutfit();
  copy.id = src.id;
  copy.name = src.name;
  copy.occasion = src.occasion;
  copy.selection = cloneOutfitSelection(src.selection);
  copy.totalWarmth = src.totalWarmth;
  copy.suitableTempMin = src.suitableTempMin;
  copy.suitableTempMax = src.suitableTempMax;
  copy.notes = src.notes;
  copy.isFavorite = src.isFavorite;
  copy.wearCount = src.wearCount;
  copy.createdAt = src.createdAt;
  copy.updatedAt = src.updatedAt;
  return copy;
}


