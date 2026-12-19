/**
 * 衣物分类（对应搭配台的 6 个衣物选择器槽位）
 */
export enum ClothingCategory {
  OUTERWEAR = 'outerwear',
  TOP = 'top',
  INNER = 'inner',
  BOTTOM = 'bottom',
  SHOES = 'shoes',
  ACCESSORY = 'accessory'
}

/**
 * 常用服装色系
 */
export enum ClothingColor {
  BLACK = 'black',
  WHITE = 'white',
  GRAY = 'gray',
  BEIGE = 'beige',
  KHAKI = 'khaki',
  NAVY = 'navy',
  DENIM_BLUE = 'denim_blue',
  MIST_BLUE = 'mist_blue',
  OLIVE = 'olive',
  BURGUNDY = 'burgundy',
  CARAMEL = 'caramel',
  DUSTY_PINK = 'dusty_pink'
}

export enum ColorGroup {
  NEUTRAL = 'neutral',
  WARM = 'warm',
  COOL = 'cool',
  ACCENT = 'accent'
}

export enum SeasonTag {
  SPRING = 'spring',
  SUMMER = 'summer',
  AUTUMN = 'autumn',
  WINTER = 'winter',
  ALL = 'all'
}

export enum LaundryStatus {
  CLEAN = 'clean',
  WASHING = 'washing'
}

export interface CategoryMeta {
  category: ClothingCategory;
  label: string;
  shortLabel: string;
  iconText: string;
  optional: boolean;
  defaultWarmth: number;
  minWarmth: number;
  maxWarmth: number;
  description: string;
}

export interface ColorMeta {
  color: ClothingColor;
  label: string;
  hex: string;
  lightHex: string;
  textOnColor: string;
  group: ColorGroup;
}

export interface SeasonMeta {
  season: SeasonTag;
  label: string;
}

export interface SubTypePreset {
  name: string;
  category: ClothingCategory;
  defaultWarmth: number;
  defaultMaterial: string;
  defaultWindproof: boolean;
  defaultWaterproof: boolean;
  defaultSeason: SeasonTag;
}

export interface WarmthLevelInfo {
  label: string;
  badgeColor: string;
  badgeBg: string;
  desc: string;
}

/**
 * 单件衣物数据模型
 */
export class ClothingItem {
  id: string = '';
  name: string = '';
  category: ClothingCategory = ClothingCategory.TOP;
  subType: string = '';
  /** 保温度数值：0.5 ~ 15.0（每 1.0 点约抵御 1.15°C 降温） */
  warmthValue: number = 3.0;
  color: ClothingColor = ClothingColor.WHITE;
  season: SeasonTag = SeasonTag.ALL;
  material: string = '纯棉';
  isWindproof: boolean = false;
  isWaterproof: boolean = false;
  /** 应用沙箱本地图片相对或绝对路径，离线可访问；空字符串时展示矢量配色卡片 */
  imagePath: string = '';
  brand: string = '';
  notes: string = '';
  laundryStatus: LaundryStatus = LaundryStatus.CLEAN;
  isFavorite: boolean = false;
  wearCount: number = 0;
  lastWornAt: number = 0;
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): ClothingItem {
    const copy = new ClothingItem();
    copy.id = this.id;
    copy.name = this.name;
    copy.category = this.category;
    copy.subType = this.subType;
    copy.warmthValue = this.warmthValue;
    copy.color = this.color;
    copy.season = this.season;
    copy.material = this.material;
    copy.isWindproof = this.isWindproof;
    copy.isWaterproof = this.isWaterproof;
    copy.imagePath = this.imagePath;
    copy.brand = this.brand;
    copy.notes = this.notes;
    copy.laundryStatus = this.laundryStatus;
    copy.isFavorite = this.isFavorite;
    copy.wearCount = this.wearCount;
    copy.lastWornAt = this.lastWornAt;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}

export const CATEGORY_ORDER: ClothingCategory[] = [
  ClothingCategory.OUTERWEAR,
  ClothingCategory.TOP,
  ClothingCategory.INNER,
  ClothingCategory.BOTTOM,
  ClothingCategory.SHOES,
  ClothingCategory.ACCESSORY
];

export const CATEGORY_META_LIST: CategoryMeta[] = [
  {
    category: ClothingCategory.OUTERWEAR,
    label: '外套',
    shortLabel: '外套',
    iconText: '🧥',
    optional: true,
    defaultWarmth: 6.5,
    minWarmth: 1.0,
    maxWarmth: 15.0,
    description: '夹克、风衣、大衣、羽绒服等外层防风保暖'
  },
  {
    category: ClothingCategory.TOP,
    label: '上装',
    shortLabel: '上装',
    iconText: '👕',
    optional: false,
    defaultWarmth: 3.5,
    minWarmth: 0.5,
    maxWarmth: 10.0,
    description: 'T恤、衬衫、针织衫、卫衣、毛衣等主体上衣'
  },
  {
    category: ClothingCategory.INNER,
    label: '内搭',
    shortLabel: '内搭',
    iconText: '🎽',
    optional: true,
    defaultWarmth: 2.0,
    minWarmth: 0.5,
    maxWarmth: 6.0,
    description: '背心、打底衫、秋衣、德绒保暖内衣'
  },
  {
    category: ClothingCategory.BOTTOM,
    label: '下装',
    shortLabel: '下装',
    iconText: '👖',
    optional: false,
    defaultWarmth: 3.0,
    minWarmth: 0.5,
    maxWarmth: 8.0,
    description: '短裤、牛仔裤、西裤、加绒裤、半身裙'
  },
  {
    category: ClothingCategory.SHOES,
    label: '鞋履',
    shortLabel: '鞋履',
    iconText: '👟',
    optional: false,
    defaultWarmth: 1.5,
    minWarmth: 0.5,
    maxWarmth: 4.5,
    description: '凉鞋、运动鞋、皮鞋、马丁靴、雪地靴'
  },
  {
    category: ClothingCategory.ACCESSORY,
    label: '配饰',
    shortLabel: '配饰',
    iconText: '🧣',
    optional: true,
    defaultWarmth: 1.5,
    minWarmth: 0.5,
    maxWarmth: 4.0,
    description: '围巾、针织帽、遮阳帽、保暖手套'
  }
];

export const COLOR_META_LIST: ColorMeta[] = [
  { color: ClothingColor.BLACK, label: '曜石黑', hex: '#232325', lightHex: '#E9E9EB', textOnColor: '#FFFFFF', group: ColorGroup.NEUTRAL },
  { color: ClothingColor.WHITE, label: '云朵白', hex: '#F7F6F2', lightHex: '#F3F1EC', textOnColor: '#232325', group: ColorGroup.NEUTRAL },
  { color: ClothingColor.GRAY, label: '高级灰', hex: '#8A8D93', lightHex: '#ECEEF0', textOnColor: '#FFFFFF', group: ColorGroup.NEUTRAL },
  { color: ClothingColor.BEIGE, label: '燕麦米', hex: '#DDD3C2', lightHex: '#F6F2EA', textOnColor: '#2E2A24', group: ColorGroup.NEUTRAL },
  { color: ClothingColor.KHAKI, label: '大地卡其', hex: '#B4946E', lightHex: '#F4EDE4', textOnColor: '#FFFFFF', group: ColorGroup.WARM },
  { color: ClothingColor.NAVY, label: '深海藏青', hex: '#283B5B', lightHex: '#E6ECF5', textOnColor: '#FFFFFF', group: ColorGroup.COOL },
  { color: ClothingColor.DENIM_BLUE, label: '牛仔蓝', hex: '#4B74A6', lightHex: '#E8F0FA', textOnColor: '#FFFFFF', group: ColorGroup.COOL },
  { color: ClothingColor.MIST_BLUE, label: '雾霾浅蓝', hex: '#8CA8C2', lightHex: '#EDF3F8', textOnColor: '#1E2C3A', group: ColorGroup.COOL },
  { color: ClothingColor.OLIVE, label: '复古军绿', hex: '#5E6E52', lightHex: '#ECF0E8', textOnColor: '#FFFFFF', group: ColorGroup.COOL },
  { color: ClothingColor.BURGUNDY, label: '勃艮第红', hex: '#8B3242', lightHex: '#F7E7EA', textOnColor: '#FFFFFF', group: ColorGroup.ACCENT },
  { color: ClothingColor.CARAMEL, label: '焦糖琥珀', hex: '#C67038', lightHex: '#FBF0E6', textOnColor: '#FFFFFF', group: ColorGroup.WARM },
  { color: ClothingColor.DUSTY_PINK, label: '烟粉浅紫', hex: '#C89EA9', lightHex: '#F8EFF2', textOnColor: '#3A232A', group: ColorGroup.ACCENT }
];

export const SEASON_META_LIST: SeasonMeta[] = [
  { season: SeasonTag.ALL, label: '四季通用' },
  { season: SeasonTag.SPRING, label: '春季' },
  { season: SeasonTag.SUMMER, label: '夏季' },
  { season: SeasonTag.AUTUMN, label: '秋季' },
  { season: SeasonTag.WINTER, label: '冬季' }
];

export const MATERIAL_PRESETS: string[] = [
  '纯棉',
  '精梳棉',
  '羊毛/羊绒',
  '羽绒',
  '牛仔布',
  '摇粒绒',
  '亚麻/天丝',
  '防风冲锋面料',
  '化纤混纺',
  '真皮/翻毛皮'
];

export const SUBTYPE_PRESETS: SubTypePreset[] = [
  // 外套
  { name: '轻薄防晒衣', category: ClothingCategory.OUTERWEAR, defaultWarmth: 1.5, defaultMaterial: '化纤混纺', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.SUMMER },
  { name: '牛仔/工装夹克', category: ClothingCategory.OUTERWEAR, defaultWarmth: 4.5, defaultMaterial: '牛仔布', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.SPRING },
  { name: '休闲西装/风衣', category: ClothingCategory.OUTERWEAR, defaultWarmth: 5.0, defaultMaterial: '化纤混纺', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.AUTUMN },
  { name: '冲锋衣/防雨外套', category: ClothingCategory.OUTERWEAR, defaultWarmth: 6.5, defaultMaterial: '防风冲锋面料', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.AUTUMN },
  { name: '摇粒绒/抓绒外套', category: ClothingCategory.OUTERWEAR, defaultWarmth: 6.0, defaultMaterial: '摇粒绒', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.AUTUMN },
  { name: '羊毛呢大衣', category: ClothingCategory.OUTERWEAR, defaultWarmth: 8.5, defaultMaterial: '羊毛/羊绒', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },
  { name: '短款羽绒服', category: ClothingCategory.OUTERWEAR, defaultWarmth: 10.5, defaultMaterial: '羽绒', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.WINTER },
  { name: '长款厚羽绒服', category: ClothingCategory.OUTERWEAR, defaultWarmth: 13.0, defaultMaterial: '羽绒', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.WINTER },

  // 上装
  { name: '短袖T恤', category: ClothingCategory.TOP, defaultWarmth: 1.5, defaultMaterial: '纯棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SUMMER },
  { name: '亚麻/薄衬衫', category: ClothingCategory.TOP, defaultWarmth: 2.0, defaultMaterial: '亚麻/天丝', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SUMMER },
  { name: '牛津纺长袖衬衫', category: ClothingCategory.TOP, defaultWarmth: 3.0, defaultMaterial: '纯棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SPRING },
  { name: '薄针织开衫', category: ClothingCategory.TOP, defaultWarmth: 3.5, defaultMaterial: '羊毛/羊绒', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SPRING },
  { name: '连帽卫衣', category: ClothingCategory.TOP, defaultWarmth: 4.5, defaultMaterial: '精梳棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.AUTUMN },
  { name: '加绒卫衣', category: ClothingCategory.TOP, defaultWarmth: 5.5, defaultMaterial: '摇粒绒', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },
  { name: '羊绒/粗针毛衣', category: ClothingCategory.TOP, defaultWarmth: 6.5, defaultMaterial: '羊毛/羊绒', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },

  // 内搭
  { name: '莫代尔背心', category: ClothingCategory.INNER, defaultWarmth: 1.0, defaultMaterial: '亚麻/天丝', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.ALL },
  { name: '长袖纯棉打底衫', category: ClothingCategory.INNER, defaultWarmth: 2.0, defaultMaterial: '纯棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.AUTUMN },
  { name: '高领德绒保暖内衣', category: ClothingCategory.INNER, defaultWarmth: 3.5, defaultMaterial: '化纤混纺', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },

  // 下装
  { name: '休闲短裤/薄裙', category: ClothingCategory.BOTTOM, defaultWarmth: 1.0, defaultMaterial: '纯棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SUMMER },
  { name: '垂感西裤/薄长裤', category: ClothingCategory.BOTTOM, defaultWarmth: 2.0, defaultMaterial: '化纤混纺', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SPRING },
  { name: '直筒牛仔裤', category: ClothingCategory.BOTTOM, defaultWarmth: 3.0, defaultMaterial: '牛仔布', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.ALL },
  { name: '重磅运动卫裤', category: ClothingCategory.BOTTOM, defaultWarmth: 3.5, defaultMaterial: '精梳棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.AUTUMN },
  { name: '加绒防风长裤', category: ClothingCategory.BOTTOM, defaultWarmth: 5.5, defaultMaterial: '摇粒绒', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },

  // 鞋履
  { name: '透气凉鞋/乐福鞋', category: ClothingCategory.SHOES, defaultWarmth: 0.5, defaultMaterial: '真皮/翻毛皮', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.SUMMER },
  { name: '经典运动跑鞋', category: ClothingCategory.SHOES, defaultWarmth: 1.0, defaultMaterial: '化纤混纺', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.ALL },
  { name: '防水切尔西/马丁靴', category: ClothingCategory.SHOES, defaultWarmth: 2.0, defaultMaterial: '真皮/翻毛皮', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.AUTUMN },
  { name: '加毛雪地靴', category: ClothingCategory.SHOES, defaultWarmth: 3.5, defaultMaterial: '真皮/翻毛皮', defaultWindproof: true, defaultWaterproof: true, defaultSeason: SeasonTag.WINTER },

  // 配饰
  { name: '棒球帽/遮阳帽', category: ClothingCategory.ACCESSORY, defaultWarmth: 0.5, defaultMaterial: '纯棉', defaultWindproof: false, defaultWaterproof: false, defaultSeason: SeasonTag.ALL },
  { name: '羊绒围巾', category: ClothingCategory.ACCESSORY, defaultWarmth: 2.0, defaultMaterial: '羊毛/羊绒', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER },
  { name: '毛线针织帽+手套', category: ClothingCategory.ACCESSORY, defaultWarmth: 2.5, defaultMaterial: '羊毛/羊绒', defaultWindproof: true, defaultWaterproof: false, defaultSeason: SeasonTag.WINTER }
];

export function getCategoryMeta(category: ClothingCategory): CategoryMeta {
  for (let i = 0; i < CATEGORY_META_LIST.length; i++) {
    if (CATEGORY_META_LIST[i].category === category) {
      return CATEGORY_META_LIST[i];
    }
  }
  return CATEGORY_META_LIST[1];
}

export function getColorMeta(color: ClothingColor): ColorMeta {
  for (let i = 0; i < COLOR_META_LIST.length; i++) {
    if (COLOR_META_LIST[i].color === color) {
      return COLOR_META_LIST[i];
    }
  }
  return COLOR_META_LIST[1];
}

export function getSeasonLabel(season: SeasonTag): string {
  for (let i = 0; i < SEASON_META_LIST.length; i++) {
    if (SEASON_META_LIST[i].season === season) {
      return SEASON_META_LIST[i].label;
    }
  }
  return '四季通用';
}

export function getSubTypePresetsForCategory(category: ClothingCategory): SubTypePreset[] {
  const result: SubTypePreset[] = [];
  for (let i = 0; i < SUBTYPE_PRESETS.length; i++) {
    if (SUBTYPE_PRESETS[i].category === category) {
      result.push(SUBTYPE_PRESETS[i]);
    }
  }
  return result;
}

export function getWarmthLevelInfo(warmth: number): WarmthLevelInfo {
  if (warmth <= 2.0) {
    return {
      label: '轻薄透气',
      badgeColor: '#2E7D6B',
      badgeBg: '#E6F5F1',
      desc: '清爽轻薄，适合温暖或室内打底'
    };
  }
  if (warmth <= 4.5) {
    return {
      label: '春秋适中',
      badgeColor: '#B87624',
      badgeBg: '#FDF3E3',
      desc: '日常主力厚度，适合春秋或叠穿中层'
    };
  }
  if (warmth <= 8.0) {
    return {
      label: '厚实锁温',
      badgeColor: '#C85B3C',
      badgeBg: '#FCECE7',
      desc: '显著保暖，适合微寒与初冬出行'
    };
  }
  return {
    label: '严寒御冷',
    badgeColor: '#2F5E94',
    badgeBg: '#E7F0FA',
    desc: '高蓬松重度保暖，应对低温寒潮'
  };
}

export function clampWarmthValue(value: number): number {
  const rounded: number = Math.round(value * 2) / 2;
  if (rounded < 0.5) {
    return 0.5;
  }
  if (rounded > 15.0) {
    return 15.0;
  }
  return rounded;
}

export function formatWarmth(value: number): string {
  const rounded: number = Math.round(value * 10) / 10;
  return rounded % 1 === 0 ? `${rounded.toFixed(0)}.0` : rounded.toFixed(1);
}

export function cloneClothingItem(src: ClothingItem): ClothingItem {
  const copy = new ClothingItem();
  copy.id = src.id;
  copy.name = src.name;
  copy.category = src.category;
  copy.subType = src.subType;
  copy.warmthValue = src.warmthValue;
  copy.color = src.color;
  copy.season = src.season;
  copy.material = src.material;
  copy.isWindproof = src.isWindproof;
  copy.isWaterproof = src.isWaterproof;
  copy.imagePath = src.imagePath;
  copy.brand = src.brand;
  copy.notes = src.notes;
  copy.laundryStatus = src.laundryStatus;
  copy.isFavorite = src.isFavorite;
  copy.wearCount = src.wearCount;
  copy.lastWornAt = src.lastWornAt;
  copy.createdAt = src.createdAt;
  copy.updatedAt = src.updatedAt;
  return copy;
}

