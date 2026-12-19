import {
  ClothingCategory,
  ClothingColor,
  ClothingItem,
  LaundryStatus,
  SeasonTag
} from '../model/ClothingModels';
import { OutfitSelection, SavedOutfit } from '../model/OutfitModels';
import { calculateOutfitWarmth, calculateSuitableTempRange, TempRange, WarmthBreakdown } from '../engine/WarmthCalculator';

function makeItem(
  id: string,
  name: string,
  category: ClothingCategory,
  subType: string,
  warmthValue: number,
  color: ClothingColor,
  season: SeasonTag,
  material: string,
  isWindproof: boolean,
  isWaterproof: boolean,
  brand: string,
  notes: string,
  isFavorite: boolean,
  nowMs: number,
  offsetIndex: number
): ClothingItem {
  const item = new ClothingItem();
  item.id = id;
  item.name = name;
  item.category = category;
  item.subType = subType;
  item.warmthValue = warmthValue;
  item.color = color;
  item.season = season;
  item.material = material;
  item.isWindproof = isWindproof;
  item.isWaterproof = isWaterproof;
  item.imagePath = '';
  item.brand = brand;
  item.notes = notes;
  item.laundryStatus = LaundryStatus.CLEAN;
  item.isFavorite = isFavorite;
  item.wearCount = offsetIndex % 5;
  item.lastWornAt = 0;
  item.createdAt = nowMs - offsetIndex * 3600000;
  item.updatedAt = nowMs - offsetIndex * 3600000;
  return item;
}

/**
 * 首次启动内置的 18 件四季示例衣柜（涵盖轻薄夏装至严寒羽绒服，离线即可立即体验推荐与搭配）
 */
export function createDemoWardrobeItems(): ClothingItem[] {
  const now: number = Date.now();
  return [
    // 外套 (5件)
    makeItem(
      'seed_outer_1', '冰丝轻薄防晒皮肤衣', ClothingCategory.OUTERWEAR, '轻薄防晒衣',
      1.5, ClothingColor.MIST_BLUE, SeasonTag.SUMMER, '化纤混纺', true, false,
      '蕉下', '夏日通勤挡风防晒，空调房也适用', false, now, 1
    ),
    makeItem(
      'seed_outer_2', '复古水洗牛仔夹克', ClothingCategory.OUTERWEAR, '牛仔/工装夹克',
      4.5, ClothingColor.DENIM_BLUE, SeasonTag.SPRING, '牛仔布', true, false,
      'Levi’s', '春秋百搭短款夹克，配白T或卫衣都很利落', true, now, 2
    ),
    makeItem(
      'seed_outer_3', '卡其色防泼水长风衣', ClothingCategory.OUTERWEAR, '休闲西装/风衣',
      5.5, ClothingColor.KHAKI, SeasonTag.AUTUMN, '防风冲锋面料', true, true,
      'MUJI', '阴雨大风通勤主力，带防泼水涂层', true, now, 3
    ),
    makeItem(
      'seed_outer_4', '燕麦色双面羊毛呢大衣', ClothingCategory.OUTERWEAR, '羊毛呢大衣',
      8.5, ClothingColor.BEIGE, SeasonTag.WINTER, '羊毛/羊绒', true, false,
      'COS', '初冬约会与正式通勤，版型挺括保暖', true, now, 4
    ),
    makeItem(
      'seed_outer_5', '曜石黑高蓬松防风羽绒服', ClothingCategory.OUTERWEAR, '长款厚羽绒服',
      12.0, ClothingColor.BLACK, SeasonTag.WINTER, '羽绒', true, true,
      '波司登', '800蓬鹅绒，防风防雪，零下严寒无压力', true, now, 5
    ),

    // 上装 (5件)
    makeItem(
      'seed_top_1', '重磅纯棉白色短袖T恤', ClothingCategory.TOP, '短袖T恤',
      1.5, ClothingColor.WHITE, SeasonTag.SUMMER, '纯棉', false, false,
      'Uniqlo U', '260g不易透，单穿或做夹克内中层都合适', true, now, 6
    ),
    makeItem(
      'seed_top_2', '浅灰蓝牛津纺长袖衬衫', ClothingCategory.TOP, '牛津纺长袖衬衫',
      3.0, ClothingColor.MIST_BLUE, SeasonTag.SPRING, '纯棉', false, false,
      'Ralph Lauren', '通勤休闲两相宜，春夏秋三季可穿', false, now, 7
    ),
    makeItem(
      'seed_top_3', '复古军绿连帽卫衣', ClothingCategory.TOP, '连帽卫衣',
      4.5, ClothingColor.OLIVE, SeasonTag.AUTUMN, '精梳棉', false, false,
      'Champion', '微凉天气单穿刚好，也可叠穿风衣', false, now, 8
    ),
    makeItem(
      'seed_top_4', '焦糖色圆领羊绒毛衣', ClothingCategory.TOP, '羊绒/粗针毛衣',
      6.5, ClothingColor.CARAMEL, SeasonTag.WINTER, '羊毛/羊绒', false, false,
      '鄂尔多斯', '轻盈柔软锁温强，配大衣极具冬日氛围', true, now, 9
    ),
    makeItem(
      'seed_top_5', '高级灰半拉链摇粒绒卫衣', ClothingCategory.TOP, '加绒卫衣',
      5.5, ClothingColor.GRAY, SeasonTag.WINTER, '摇粒绒', false, false,
      'Patagonia', '保暖透气，户外与日常都能胜任', false, now, 10
    ),

    // 内搭 (2件)
    makeItem(
      'seed_inner_1', '米白色纯棉长袖打底衫', ClothingCategory.INNER, '长袖纯棉打底衫',
      2.0, ClothingColor.BEIGE, SeasonTag.AUTUMN, '纯棉', false, false,
      '内外', '亲肤透气，适合叠穿毛衣和卫衣', false, now, 11
    ),
    makeItem(
      'seed_inner_2', '黑色高领德绒保暖内衣', ClothingCategory.INNER, '高领德绒保暖内衣',
      3.5, ClothingColor.BLACK, SeasonTag.WINTER, '化纤混纺', false, false,
      '优衣库 HEATTECH', '超暖型发热打底，零度以下必备', true, now, 12
    ),

    // 下装 (3件)
    makeItem(
      'seed_bottom_1', '浅卡其透气休闲短裤', ClothingCategory.BOTTOM, '休闲短裤/薄裙',
      1.0, ClothingColor.KHAKI, SeasonTag.SUMMER, '亚麻/天丝', false, false,
      'MUJI', '盛夏清爽百搭', false, now, 13
    ),
    makeItem(
      'seed_bottom_2', '深海蓝直筒原牛牛仔裤', ClothingCategory.BOTTOM, '直筒牛仔裤',
      3.0, ClothingColor.NAVY, SeasonTag.ALL, '牛仔布', true, false,
      'Uniqlo', '四季主力裤型，耐穿且略带防风性', true, now, 14
    ),
    makeItem(
      'seed_bottom_3', '曜石黑防风加绒直筒裤', ClothingCategory.BOTTOM, '加绒防风长裤',
      5.5, ClothingColor.BLACK, SeasonTag.WINTER, '摇粒绒', true, false,
      '迪卡侬', '内里细绒不显臃肿，寒冬腿部保暖神器', true, now, 15
    ),

    // 鞋履 (3件)
    makeItem(
      'seed_shoes_1', '云朵白轻量复古跑鞋', ClothingCategory.SHOES, '经典运动跑鞋',
      1.0, ClothingColor.WHITE, SeasonTag.ALL, '化纤混纺', false, false,
      'New Balance', '脚感轻弹，适合晴朗与日常出行', true, now, 16
    ),
    makeItem(
      'seed_shoes_2', '黑色防水切尔西马丁靴', ClothingCategory.SHOES, '防水切尔西/马丁靴',
      2.0, ClothingColor.BLACK, SeasonTag.AUTUMN, '真皮/翻毛皮', true, true,
      'Dr. Martens', '防滑防雨，配风衣与大衣气场十足', true, now, 17
    ),
    makeItem(
      'seed_shoes_3', '焦糖翻毛皮加厚雪地靴', ClothingCategory.SHOES, '加毛雪地靴',
      3.5, ClothingColor.CARAMEL, SeasonTag.WINTER, '真皮/翻毛皮', true, true,
      'UGG', '内里厚毛保暖，雨雪严寒天气优选', false, now, 18
    ),

    // 配饰 (2件)
    makeItem(
      'seed_acc_1', '深藏青纯棉遮阳棒球帽', ClothingCategory.ACCESSORY, '棒球帽/遮阳帽',
      0.5, ClothingColor.NAVY, SeasonTag.ALL, '纯棉', false, false,
      'MLB', '晴日防晒点缀造型', false, now, 19
    ),
    makeItem(
      'seed_acc_2', '勃艮第红羊绒长围巾', ClothingCategory.ACCESSORY, '羊绒围巾',
      2.0, ClothingColor.BURGUNDY, SeasonTag.WINTER, '羊毛/羊绒', true, false,
      'Acne Studios', '冬日亮色点缀，防风护颈提升保暖度', true, now, 20
    )
  ];
}

function buildSeedOutfit(
  id: string,
  name: string,
  occasion: string,
  selection: OutfitSelection,
  allItems: ClothingItem[],
  notes: string,
  now: number
): SavedOutfit {
  const itemMap: Map<string, ClothingItem> = new Map<string, ClothingItem>();
  for (let i = 0; i < allItems.length; i++) {
    itemMap.set(allItems[i].id, allItems[i]);
  }
  const chosen: ClothingItem[] = [];
  const ids: string[] = selection.getSelectedIds();
  for (let i = 0; i < ids.length; i++) {
    const found: ClothingItem | undefined = itemMap.get(ids[i]);
    if (found !== undefined) {
      chosen.push(found);
    }
  }
  const breakdown: WarmthBreakdown = calculateOutfitWarmth(chosen);
  const range: TempRange = calculateSuitableTempRange(breakdown.totalWarmth);

  const outfit = new SavedOutfit();
  outfit.id = id;
  outfit.name = name;
  outfit.occasion = occasion;
  outfit.selection = selection;
  outfit.totalWarmth = breakdown.totalWarmth;
  outfit.suitableTempMin = range.minTemp;
  outfit.suitableTempMax = range.maxTemp;
  outfit.notes = notes;
  outfit.isFavorite = true;
  outfit.wearCount = 2;
  outfit.createdAt = now;
  outfit.updatedAt = now;
  return outfit;
}

export function createDemoSavedOutfits(items: ClothingItem[]): SavedOutfit[] {
  const now: number = Date.now();

  const autumnSel = new OutfitSelection();
  autumnSel.outerwearId = 'seed_outer_3';
  autumnSel.topId = 'seed_top_2';
  autumnSel.bottomId = 'seed_bottom_2';
  autumnSel.shoesId = 'seed_shoes_2';

  const winterSel = new OutfitSelection();
  winterSel.outerwearId = 'seed_outer_5';
  winterSel.topId = 'seed_top_4';
  winterSel.innerId = 'seed_inner_2';
  winterSel.bottomId = 'seed_bottom_3';
  winterSel.shoesId = 'seed_shoes_2';
  winterSel.accessoryId = 'seed_acc_2';

  const summerSel = new OutfitSelection();
  summerSel.topId = 'seed_top_1';
  summerSel.bottomId = 'seed_bottom_1';
  summerSel.shoesId = 'seed_shoes_1';
  summerSel.accessoryId = 'seed_acc_1';

  return [
    buildSeedOutfit('seed_outfit_1', '秋雨干练风衣通勤', '日常通勤', autumnSel, items, '防风防雨，适合10~17°C多变秋日', now - 7200000),
    buildSeedOutfit('seed_outfit_2', '严寒三层极暖御冷', '周末休闲', winterSel, items, '德绒+羊绒+鹅绒三层锁温，零下无忧', now - 3600000),
    buildSeedOutfit('seed_outfit_3', '盛夏极简清爽出行', '周末休闲', summerSel, items, '轻薄透气组合，适合26°C以上晴热天', now)
  ];
}
