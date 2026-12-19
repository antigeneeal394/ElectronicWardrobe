import {
  clampWarmthValue,
  ClothingCategory,
  ClothingColor,
  ClothingItem,
  LaundryStatus,
  SeasonTag
} from '../model/ClothingModels';
import { OutfitSelection, SavedOutfit } from '../model/OutfitModels';

export interface SerializedClothingItem {
  id: string;
  name: string;
  category: string;
  subType: string;
  warmthValue: number;
  color: string;
  season: string;
  material: string;
  isWindproof: boolean;
  isWaterproof: boolean;
  imagePath: string;
  rawImagePath?: string;
  isCutout?: boolean;
  brand: string;
  notes: string;
  laundryStatus: string;
  isFavorite: boolean;
  wearCount: number;
  lastWornAt: number;
  createdAt: number;
  updatedAt: number;
}

export interface SerializedSavedOutfit {
  id: string;
  name: string;
  occasion: string;
  outerwearId: string;
  topId: string;
  innerId: string;
  bottomId: string;
  shoesId: string;
  accessoryId: string;
  totalWarmth: number;
  suitableTempMin: number;
  suitableTempMax: number;
  notes: string;
  isFavorite: boolean;
  wearCount: number;
  createdAt: number;
  updatedAt: number;
}

export interface WardrobeBackupPayload {
  schemaVersion: number;
  exportedAt: number;
  items: SerializedClothingItem[];
  outfits: SerializedSavedOutfit[];
}

export interface DeserializedBackup {
  items: ClothingItem[];
  outfits: SavedOutfit[];
}

export function parseCategorySafe(raw: string): ClothingCategory {
  switch (raw) {
    case ClothingCategory.OUTERWEAR:
      return ClothingCategory.OUTERWEAR;
    case ClothingCategory.TOP:
      return ClothingCategory.TOP;
    case ClothingCategory.INNER:
      return ClothingCategory.INNER;
    case ClothingCategory.BOTTOM:
      return ClothingCategory.BOTTOM;
    case ClothingCategory.SHOES:
      return ClothingCategory.SHOES;
    case ClothingCategory.ACCESSORY:
      return ClothingCategory.ACCESSORY;
    default:
      return ClothingCategory.TOP;
  }
}

export function parseColorSafe(raw: string): ClothingColor {
  switch (raw) {
    case ClothingColor.BLACK:
      return ClothingColor.BLACK;
    case ClothingColor.WHITE:
      return ClothingColor.WHITE;
    case ClothingColor.GRAY:
      return ClothingColor.GRAY;
    case ClothingColor.BEIGE:
      return ClothingColor.BEIGE;
    case ClothingColor.KHAKI:
      return ClothingColor.KHAKI;
    case ClothingColor.NAVY:
      return ClothingColor.NAVY;
    case ClothingColor.DENIM_BLUE:
      return ClothingColor.DENIM_BLUE;
    case ClothingColor.MIST_BLUE:
      return ClothingColor.MIST_BLUE;
    case ClothingColor.OLIVE:
      return ClothingColor.OLIVE;
    case ClothingColor.BURGUNDY:
      return ClothingColor.BURGUNDY;
    case ClothingColor.CARAMEL:
      return ClothingColor.CARAMEL;
    case ClothingColor.DUSTY_PINK:
      return ClothingColor.DUSTY_PINK;
    default:
      return ClothingColor.WHITE;
  }
}

export function parseSeasonSafe(raw: string): SeasonTag {
  switch (raw) {
    case SeasonTag.SPRING:
      return SeasonTag.SPRING;
    case SeasonTag.SUMMER:
      return SeasonTag.SUMMER;
    case SeasonTag.AUTUMN:
      return SeasonTag.AUTUMN;
    case SeasonTag.WINTER:
      return SeasonTag.WINTER;
    default:
      return SeasonTag.ALL;
  }
}

export function parseLaundrySafe(raw: string): LaundryStatus {
  return raw === LaundryStatus.WASHING ? LaundryStatus.WASHING : LaundryStatus.CLEAN;
}

export function serializeWardrobeBackup(items: ClothingItem[], outfits: SavedOutfit[]): string {
  const sItems: SerializedClothingItem[] = [];
  for (let i = 0; i < items.length; i++) {
    const it: ClothingItem = items[i];
    sItems.push({
      id: it.id,
      name: it.name,
      category: it.category,
      subType: it.subType,
      warmthValue: it.warmthValue,
      color: it.color,
      season: it.season,
      material: it.material,
      isWindproof: it.isWindproof,
      isWaterproof: it.isWaterproof,
      imagePath: it.imagePath,
      rawImagePath: it.rawImagePath,
      isCutout: it.isCutout,
      brand: it.brand,
      notes: it.notes,
      laundryStatus: it.laundryStatus,
      isFavorite: it.isFavorite,
      wearCount: it.wearCount,
      lastWornAt: it.lastWornAt,
      createdAt: it.createdAt,
      updatedAt: it.updatedAt
    });
  }

  const sOutfits: SerializedSavedOutfit[] = [];
  for (let i = 0; i < outfits.length; i++) {
    const o: SavedOutfit = outfits[i];
    sOutfits.push({
      id: o.id,
      name: o.name,
      occasion: o.occasion,
      outerwearId: o.selection.outerwearId,
      topId: o.selection.topId,
      innerId: o.selection.innerId,
      bottomId: o.selection.bottomId,
      shoesId: o.selection.shoesId,
      accessoryId: o.selection.accessoryId,
      totalWarmth: o.totalWarmth,
      suitableTempMin: o.suitableTempMin,
      suitableTempMax: o.suitableTempMax,
      notes: o.notes,
      isFavorite: o.isFavorite,
      wearCount: o.wearCount,
      createdAt: o.createdAt,
      updatedAt: o.updatedAt
    });
  }

  const payload: WardrobeBackupPayload = {
    schemaVersion: 2,
    exportedAt: Date.now(),
    items: sItems,
    outfits: sOutfits
  };
  return JSON.stringify(payload, null, 2);
}

export function deserializeWardrobeBackup(jsonText: string): DeserializedBackup | null {
  try {
    const payload: WardrobeBackupPayload = JSON.parse(jsonText) as WardrobeBackupPayload;
    const items: ClothingItem[] = [];
    if (payload.items !== undefined) {
      for (let i = 0; i < payload.items.length; i++) {
        const raw: SerializedClothingItem = payload.items[i];
        const it = new ClothingItem();
        it.id = raw.id;
        it.name = raw.name;
        it.category = parseCategorySafe(raw.category);
        it.subType = raw.subType ?? '';
        it.warmthValue = clampWarmthValue(raw.warmthValue ?? 3.0);
        it.color = parseColorSafe(raw.color);
        it.season = parseSeasonSafe(raw.season);
        it.material = raw.material ?? '纯棉';
        it.isWindproof = raw.isWindproof ?? false;
        it.isWaterproof = raw.isWaterproof ?? false;
        it.imagePath = raw.imagePath ?? '';
        it.rawImagePath = raw.rawImagePath ?? '';
        it.isCutout = raw.isCutout ?? false;
        it.brand = raw.brand ?? '';
        it.notes = raw.notes ?? '';
        it.laundryStatus = parseLaundrySafe(raw.laundryStatus);
        it.isFavorite = raw.isFavorite ?? false;
        it.wearCount = raw.wearCount ?? 0;
        it.lastWornAt = raw.lastWornAt ?? 0;
        it.createdAt = raw.createdAt ?? Date.now();
        it.updatedAt = raw.updatedAt ?? Date.now();
        items.push(it);
      }
    }

    const outfits: SavedOutfit[] = [];
    if (payload.outfits !== undefined) {
      for (let i = 0; i < payload.outfits.length; i++) {
        const raw: SerializedSavedOutfit = payload.outfits[i];
        const o = new SavedOutfit();
        o.id = raw.id;
        o.name = raw.name;
        o.occasion = raw.occasion ?? '日常通勤';
        const sel = new OutfitSelection();
        sel.outerwearId = raw.outerwearId ?? '';
        sel.topId = raw.topId ?? '';
        sel.innerId = raw.innerId ?? '';
        sel.bottomId = raw.bottomId ?? '';
        sel.shoesId = raw.shoesId ?? '';
        sel.accessoryId = raw.accessoryId ?? '';
        o.selection = sel;
        o.totalWarmth = raw.totalWarmth ?? 0;
        o.suitableTempMin = raw.suitableTempMin ?? 15;
        o.suitableTempMax = raw.suitableTempMax ?? 23;
        o.notes = raw.notes ?? '';
        o.isFavorite = raw.isFavorite ?? false;
        o.wearCount = raw.wearCount ?? 0;
        o.createdAt = raw.createdAt ?? Date.now();
        o.updatedAt = raw.updatedAt ?? Date.now();
        outfits.push(o);
      }
    }

    return { items: items, outfits: outfits };
  } catch (_err) {
    return null;
  }
}
