import {
  CATEGORY_ORDER,
  ClothingCategory,
  ClothingItem,
  ColorGroup,
  formatWarmth,
  getColorMeta,
  LaundryStatus
} from '../model/ClothingModels';
import {
  cloneOutfitSelection,
  getSelectionSlotId,
  isCategoryLocked,
  OutfitLockState,
  OutfitSelection,
  RecommendedOutfit,
  setSelectionSlotId,
  ThermalComfortLevel
} from '../model/OutfitModels';
import {
  cloneWeatherInfo,
  DailyForecast,
  getWeatherConditionMeta,
  ThermalPreference,
  WeatherInfo,
  WeatherSource
} from '../model/WeatherModels';
import {
  calculateOutfitWarmth,
  calculateSuitableTempRange,
  calculateTargetWarmth,
  getDiurnalSwing,
  isRainyWeather,
  isWindyWeather,
  roundToHalf,
  TempRange,
  WarmthBreakdown
} from './WarmthCalculator';

interface ScoredCandidate {
  outfit: RecommendedOutfit;
  signature: string;
}

/**
 * 将 OutfitSelection 按标准槽位顺序解析为 ClothingItem 数组
 */
export function resolveSelectionItems(selection: OutfitSelection, allItems: ClothingItem[]): ClothingItem[] {
  const itemMap: Map<string, ClothingItem> = new Map<string, ClothingItem>();
  for (let i = 0; i < allItems.length; i++) {
    itemMap.set(allItems[i].id, allItems[i]);
  }
  const result: ClothingItem[] = [];
  for (let i = 0; i < CATEGORY_ORDER.length; i++) {
    const slotId: string = getSelectionSlotId(selection, CATEGORY_ORDER[i]);
    if (slotId.length > 0) {
      const found: ClothingItem | undefined = itemMap.get(slotId);
      if (found !== undefined) {
        result.push(found);
      }
    }
  }
  return result;
}

/**
 * 按分类获取候选衣物（优先可穿状态，若某分类全部待洗则自动回退全量）
 */
function getCandidatesForCategory(allItems: ClothingItem[], category: ClothingCategory): ClothingItem[] {
  const clean: ClothingItem[] = [];
  const allCat: ClothingItem[] = [];
  for (let i = 0; i < allItems.length; i++) {
    const item: ClothingItem = allItems[i];
    if (item.category === category) {
      allCat.push(item);
      if (item.laundryStatus === LaundryStatus.CLEAN) {
        clean.push(item);
      }
    }
  }
  return clean.length > 0 ? clean : allCat;
}

/**
 * 限制单个分类的搜索分支数量，确保衣柜衣物超过百件时推荐仍毫秒级完成
 */
function trimCategoryCandidates(
  items: ClothingItem[],
  idealWarmth: number,
  wantWaterproof: boolean,
  wantWindproof: boolean,
  limit: number
): ClothingItem[] {
  if (items.length <= limit) {
    return items.slice();
  }
  const sorted: ClothingItem[] = items.slice().sort((a: ClothingItem, b: ClothingItem) => {
    const scoreA: number = scoreSingleItemPriority(a, idealWarmth, wantWaterproof, wantWindproof);
    const scoreB: number = scoreSingleItemPriority(b, idealWarmth, wantWaterproof, wantWindproof);
    return scoreB - scoreA;
  });
  return sorted.slice(0, limit);
}

function scoreSingleItemPriority(
  item: ClothingItem,
  idealWarmth: number,
  wantWaterproof: boolean,
  wantWindproof: boolean
): number {
  let score: number = 100 - Math.abs(item.warmthValue - idealWarmth) * 8;
  if (wantWaterproof && item.isWaterproof) {
    score += 14;
  }
  if (wantWindproof && item.isWindproof) {
    score += 10;
  }
  if (item.isFavorite) {
    score += 4;
  }
  return score;
}

/**
 * 评估整套搭配的色彩和谐度（0 ~ 15 分）
 */
export function evaluateColorHarmony(items: ClothingItem[]): number {
  if (items.length <= 1) {
    return 12;
  }
  let neutralCount: number = 0;
  let warmCount: number = 0;
  let coolCount: number = 0;
  let accentCount: number = 0;
  const distinctColors: Set<string> = new Set<string>();

  for (let i = 0; i < items.length; i++) {
    const meta = getColorMeta(items[i].color);
    distinctColors.add(items[i].color);
    if (meta.group === ColorGroup.NEUTRAL) {
      neutralCount += 1;
    } else if (meta.group === ColorGroup.WARM) {
      warmCount += 1;
    } else if (meta.group === ColorGroup.COOL) {
      coolCount += 1;
    } else {
      accentCount += 1;
    }
  }

  // 过多高饱和点缀色容易显得凌乱
  if (accentCount >= 3) {
    return 6;
  }
  // 经典中性色 + 1 组主色调 / 同色系层次
  if (neutralCount >= items.length - 1) {
    return distinctColors.size >= 2 ? 15 : 13;
  }
  if (accentCount === 1 && neutralCount >= 1) {
    return 14;
  }
  // 暖冷撞色有中性色过渡
  if (warmCount > 0 && coolCount > 0 && neutralCount >= 1 && accentCount <= 1) {
    return 13;
  }
  if (distinctColors.size <= 3) {
    return 13;
  }
  return 10;
}

function buildRecommendedOutfit(
  selection: OutfitSelection,
  items: ClothingItem[],
  weather: WeatherInfo,
  targetWarmth: number,
  nowMs: number
): RecommendedOutfit {
  const breakdown: WarmthBreakdown = calculateOutfitWarmth(items);
  const tempRange: TempRange = calculateSuitableTempRange(breakdown.totalWarmth);
  const delta: number = roundToHalf(breakdown.totalWarmth - targetWarmth);
  const absDelta: number = Math.abs(delta);

  // 1. 保暖匹配分 (0 ~ 55)
  let warmthScore: number = 0;
  if (absDelta <= 0.5) {
    warmthScore = 55;
  } else if (absDelta <= 1.5) {
    warmthScore = 51 - (absDelta - 0.5) * 4;
  } else if (absDelta <= 3.0) {
    warmthScore = 44 - (absDelta - 1.5) * 7;
  } else if (absDelta <= 5.0) {
    warmthScore = 30 - (absDelta - 3.0) * 6;
  } else {
    warmthScore = Math.max(4, 18 - (absDelta - 5.0) * 3);
  }
  // 略偏冷比略偏暖稍微扣分更多（防着凉原则）
  if (delta < -1.5) {
    warmthScore = Math.max(0, warmthScore - 3);
  }

  // 2. 天气防护与层次结构分 (0 ~ 20)
  let protectionScore: number = 6;
  let hasOuter: boolean = false;
  let hasInner: boolean = false;
  let hasAccessory: boolean = false;
  let hasWindproofOuter: boolean = false;
  let hasWaterproof: boolean = false;
  let favoriteCount: number = 0;
  let recentlyWornPenalty: number = 0;

  for (let i = 0; i < items.length; i++) {
    const item: ClothingItem = items[i];
    if (item.category === ClothingCategory.OUTERWEAR) {
      hasOuter = true;
      if (item.isWindproof) {
        hasWindproofOuter = true;
      }
      if (item.isWaterproof) {
        hasWaterproof = true;
      }
    } else if (item.category === ClothingCategory.INNER) {
      hasInner = true;
    } else if (item.category === ClothingCategory.ACCESSORY) {
      hasAccessory = true;
    } else if (item.category === ClothingCategory.SHOES && item.isWaterproof) {
      hasWaterproof = true;
    }
    if (item.isFavorite) {
      favoriteCount += 1;
    }
    if (item.lastWornAt > 0 && nowMs - item.lastWornAt < 86400000 * 2) {
      recentlyWornPenalty += 1.5;
    }
  }

  const rainy: boolean = isRainyWeather(weather);
  const windy: boolean = isWindyWeather(weather);
  const swing: number = getDiurnalSwing(weather);

  const tags: string[] = [];
  const reasons: string[] = [];

  if (absDelta <= 1.5) {
    tags.push('精准控温');
  } else if (delta > 1.5) {
    tags.push('偏暖保守');
  } else {
    tags.push('轻便清爽');
  }

  if (rainy) {
    if (hasWaterproof) {
      protectionScore += 5;
      tags.push('防雨优先');
      reasons.push('包含防水防泼水单品，适合降水天气');
    } else {
      protectionScore -= 3;
    }
  }

  if (windy && targetWarmth >= 7.0) {
    if (hasWindproofOuter) {
      protectionScore += 4;
      tags.push('防风抗寒');
      reasons.push(`风速 ${Math.round(weather.windSpeedKmh)}km/h，防风外套有效减少风寒效应`);
    } else if (!hasOuter) {
      protectionScore -= 3;
    }
  }

  if (swing >= 8 && targetWarmth >= 6.5) {
    if (hasOuter) {
      protectionScore += 3;
      tags.push('洋葱叠穿');
      reasons.push(`昼夜温差 ${swing}°C，外套方便午间穿脱调节`);
    } else {
      protectionScore -= 3;
    }
  }

  if (targetWarmth <= 5.5 && hasOuter) {
    // 炎热天气不推荐多余外套
    protectionScore -= 4;
  }

  if (targetWarmth >= 18.0) {
    if (hasInner) {
      protectionScore += 4;
      tags.push('三层锁温');
      reasons.push('内搭+中层+外套三层锁温结构，保暖效率更高');
    } else if (targetWarmth >= 24.0) {
      protectionScore -= 3;
    }
  }

  if (targetWarmth >= 15.0 && hasAccessory) {
    protectionScore += 2;
  }

  protectionScore = Math.max(0, Math.min(20, protectionScore));

  // 3. 色彩和谐分 (0 ~ 15)
  const colorScore: number = evaluateColorHarmony(items);
  if (colorScore >= 14) {
    tags.push('配色和谐');
  }

  // 4. 新鲜度与偏好分 (0 ~ 10)
  const freshnessScore: number = Math.max(
    0,
    Math.min(10, 6 + Math.min(4, favoriteCount * 1.5) - recentlyWornPenalty)
  );

  const totalScore: number = Math.max(10, Math.min(99, Math.round(warmthScore + protectionScore + colorScore + freshnessScore)));

  let comfortLevel: ThermalComfortLevel = ThermalComfortLevel.IDEAL;
  let comfortTitle: string = '保暖刚好';
  if (delta < -3.5) {
    comfortLevel = ThermalComfortLevel.TOO_COLD;
    comfortTitle = '明显偏冷';
  } else if (delta < -1.5) {
    comfortLevel = ThermalComfortLevel.SLIGHTLY_COOL;
    comfortTitle = '略微偏凉';
  } else if (delta <= 2.0) {
    comfortLevel = ThermalComfortLevel.IDEAL;
    comfortTitle = '保暖刚好';
  } else if (delta <= 4.0) {
    comfortLevel = ThermalComfortLevel.SLIGHTLY_WARM;
    comfortTitle = '略微偏暖';
  } else {
    comfortLevel = ThermalComfortLevel.TOO_HOT;
    comfortTitle = '明显偏热';
  }

  reasons.unshift(
    `总保暖值 ${formatWarmth(breakdown.totalWarmth)}（目标 ${formatWarmth(targetWarmth)}），适宜 ${tempRange.minTemp}°C~${tempRange.maxTemp}°C`
  );
  if (breakdown.layerBonus > 0) {
    reasons.push(`含叠穿锁温加成 +${formatWarmth(breakdown.layerBonus)}`);
  }

  const rec = new RecommendedOutfit();
  rec.selection = selection;
  rec.items = items;
  rec.totalWarmth = breakdown.totalWarmth;
  rec.layerBonus = breakdown.layerBonus;
  rec.targetWarmth = targetWarmth;
  rec.matchScore = totalScore;
  rec.comfortLevel = comfortLevel;
  rec.comfortTitle = comfortTitle;
  rec.suitableTempMin = tempRange.minTemp;
  rec.suitableTempMax = tempRange.maxTemp;
  rec.reasons = reasons;
  rec.tags = tags.slice(0, 3);
  return rec;
}

/**
 * 智能天气穿搭推荐主引擎：基于天气目标保暖值、温差、风雨防护与色彩和谐度输出 Top-N 多样化搭配
 */
export function recommendOutfits(
  allItems: ClothingItem[],
  weather: WeatherInfo,
  preference: ThermalPreference,
  maxCount: number = 4
): RecommendedOutfit[] {
  if (allItems.length === 0) {
    return [];
  }

  const targetWarmth: number = calculateTargetWarmth(weather, preference);
  const rainy: boolean = isRainyWeather(weather);
  const windy: boolean = isWindyWeather(weather);
  const swing: number = getDiurnalSwing(weather);
  const nowMs: number = Date.now();

  const rawTops: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.TOP);
  const rawBottoms: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.BOTTOM);
  const rawShoes: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.SHOES);
  const rawOuters: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.OUTERWEAR);
  const rawInners: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.INNER);
  const rawAccessories: ClothingItem[] = getCandidatesForCategory(allItems, ClothingCategory.ACCESSORY);

  const tops: (ClothingItem | null)[] = rawTops.length > 0
    ? trimCategoryCandidates(rawTops, Math.min(7.0, targetWarmth * 0.32), false, false, 6)
    : [null];
  const bottoms: (ClothingItem | null)[] = rawBottoms.length > 0
    ? trimCategoryCandidates(rawBottoms, Math.min(6.0, targetWarmth * 0.24), false, windy, 5)
    : [null];
  const shoes: (ClothingItem | null)[] = rawShoes.length > 0
    ? trimCategoryCandidates(rawShoes, Math.min(3.5, targetWarmth * 0.12), rainy, false, 4)
    : [null];

  // 外套分支：热天可留空，温差大或较冷时引入外套选项
  const outerOptions: (ClothingItem | null)[] = [];
  if (targetWarmth < 13.0) {
    outerOptions.push(null);
  }
  if (rawOuters.length > 0 && (targetWarmth >= 6.5 || swing >= 8 || rainy || windy)) {
    const trimmedOuters: ClothingItem[] = trimCategoryCandidates(
      rawOuters,
      Math.max(2.0, targetWarmth * 0.44),
      rainy,
      windy,
      6
    );
    for (let i = 0; i < trimmedOuters.length; i++) {
      outerOptions.push(trimmedOuters[i]);
    }
  }
  if (outerOptions.length === 0) {
    outerOptions.push(null);
  }

  // 内搭分支：中低温天气考虑加穿内搭
  const innerOptions: (ClothingItem | null)[] = [null];
  if (rawInners.length > 0 && targetWarmth >= 11.0) {
    const trimmedInners: ClothingItem[] = trimCategoryCandidates(
      rawInners,
      targetWarmth >= 19.0 ? 3.5 : 2.0,
      false,
      false,
      3
    );
    for (let i = 0; i < trimmedInners.length; i++) {
      innerOptions.push(trimmedInners[i]);
    }
  }

  // 配饰分支：寒冷或大太阳/大风时探索配饰
  const accessoryOptions: (ClothingItem | null)[] = [null];
  if (rawAccessories.length > 0 && (targetWarmth >= 15.0 || targetWarmth <= 4.5)) {
    const idealAccWarmth: number = targetWarmth >= 15.0 ? 2.5 : 0.5;
    const trimmedAcc: ClothingItem[] = trimCategoryCandidates(rawAccessories, idealAccWarmth, false, windy, 2);
    for (let i = 0; i < trimmedAcc.length; i++) {
      accessoryOptions.push(trimmedAcc[i]);
    }
  }

  const candidates: ScoredCandidate[] = [];

  for (let o = 0; o < outerOptions.length; o++) {
    const outer: ClothingItem | null = outerOptions[o];
    for (let t = 0; t < tops.length; t++) {
      const top: ClothingItem | null = tops[t];
      for (let inn = 0; inn < innerOptions.length; inn++) {
        const inner: ClothingItem | null = innerOptions[inn];
        for (let b = 0; b < bottoms.length; b++) {
          const bottom: ClothingItem | null = bottoms[b];
          for (let s = 0; s < shoes.length; s++) {
            const shoe: ClothingItem | null = shoes[s];
            for (let a = 0; a < accessoryOptions.length; a++) {
              const acc: ClothingItem | null = accessoryOptions[a];
              const selection = new OutfitSelection();
              const chosenItems: ClothingItem[] = [];
              if (outer !== null) {
                selection.outerwearId = outer.id;
                chosenItems.push(outer);
              }
              if (top !== null) {
                selection.topId = top.id;
                chosenItems.push(top);
              }
              if (inner !== null) {
                selection.innerId = inner.id;
                chosenItems.push(inner);
              }
              if (bottom !== null) {
                selection.bottomId = bottom.id;
                chosenItems.push(bottom);
              }
              if (shoe !== null) {
                selection.shoesId = shoe.id;
                chosenItems.push(shoe);
              }
              if (acc !== null) {
                selection.accessoryId = acc.id;
                chosenItems.push(acc);
              }
              if (chosenItems.length === 0) {
                continue;
              }
              const rec: RecommendedOutfit = buildRecommendedOutfit(
                selection,
                chosenItems,
                weather,
                targetWarmth,
                nowMs
              );
              candidates.push({
                outfit: rec,
                signature: selection.signature()
              });
            }
          }
        }
      }
    }
  }

  // 按综合匹配分降序，其次按保暖绝对误差升序
  candidates.sort((c1: ScoredCandidate, c2: ScoredCandidate) => {
    if (c2.outfit.matchScore !== c1.outfit.matchScore) {
      return c2.outfit.matchScore - c1.outfit.matchScore;
    }
    const err1: number = Math.abs(c1.outfit.totalWarmth - targetWarmth);
    const err2: number = Math.abs(c2.outfit.totalWarmth - targetWarmth);
    return err1 - err2;
  });

  // 多样性筛选：尽量推荐不同的外套/上装组合
  const picked: RecommendedOutfit[] = [];
  const usedSignatures: Set<string> = new Set<string>();
  const usedHeroPairs: Set<string> = new Set<string>();

  for (let i = 0; i < candidates.length && picked.length < maxCount; i++) {
    const cand: ScoredCandidate = candidates[i];
    if (usedSignatures.has(cand.signature)) {
      continue;
    }
    const heroPair: string = `${cand.outfit.selection.outerwearId}|${cand.outfit.selection.topId}`;
    if (picked.length > 0 && usedHeroPairs.has(heroPair)) {
      continue;
    }
    picked.push(cand.outfit);
    usedSignatures.add(cand.signature);
    usedHeroPairs.add(heroPair);
  }

  // 若多样化过滤后不足 maxCount，则放松 heroPair 限制补足
  for (let i = 0; i < candidates.length && picked.length < maxCount; i++) {
    const cand: ScoredCandidate = candidates[i];
    if (usedSignatures.has(cand.signature)) {
      continue;
    }
    picked.push(cand.outfit);
    usedSignatures.add(cand.signature);
  }

  return picked;
}

/**
 * 在搭配台执行一键智能随机（保留锁定槽位，可选按当前天气目标保暖值加权匹配）
 */
export function shuffleOutfit(
  allItems: ClothingItem[],
  currentSelection: OutfitSelection,
  locks: OutfitLockState,
  weather: WeatherInfo,
  preference: ThermalPreference,
  matchWeather: boolean
): OutfitSelection {
  const result: OutfitSelection = cloneOutfitSelection(currentSelection);
  const currentSig: string = `${currentSelection.outerwearId}|${currentSelection.topId}|${currentSelection.innerId}|${currentSelection.bottomId}|${currentSelection.shoesId}|${currentSelection.accessoryId}`;
  const targetWarmth: number = calculateTargetWarmth(weather, preference);

  if (matchWeather) {
    const recommendations: RecommendedOutfit[] = recommendOutfits(allItems, weather, preference, 8);
    const matchingRecs: RecommendedOutfit[] = [];
    for (let i = 0; i < recommendations.length; i++) {
      const recSel: OutfitSelection = recommendations[i].selection;
      let respectsLocks: boolean = true;
      for (let c = 0; c < CATEGORY_ORDER.length; c++) {
        const cat: ClothingCategory = CATEGORY_ORDER[c];
        if (isCategoryLocked(locks, cat) && getSelectionSlotId(recSel, cat) !== getSelectionSlotId(currentSelection, cat)) {
          respectsLocks = false;
          break;
        }
      }
      if (respectsLocks && recSel.signature() !== currentSig) {
        matchingRecs.push(recommendations[i]);
      }
    }
    if (matchingRecs.length > 0) {
      const idx: number = Math.floor(Math.random() * matchingRecs.length);
      return cloneOutfitSelection(matchingRecs[idx].selection);
    }
  }

  // 通用随机 + 锁定槽位保护
  for (let c = 0; c < CATEGORY_ORDER.length; c++) {
    const cat: ClothingCategory = CATEGORY_ORDER[c];
    if (isCategoryLocked(locks, cat)) {
      continue;
    }
    const pool: ClothingItem[] = getCandidatesForCategory(allItems, cat);
    if (pool.length === 0) {
      setSelectionSlotId(result, cat, '');
      continue;
    }

    // 可选槽位在热天允许留空
    if (cat === ClothingCategory.OUTERWEAR && matchWeather && targetWarmth < 7.0) {
      setSelectionSlotId(result, cat, '');
      continue;
    }
    if (cat === ClothingCategory.INNER && matchWeather && targetWarmth < 12.0) {
      setSelectionSlotId(result, cat, '');
      continue;
    }
    if (cat === ClothingCategory.ACCESSORY && matchWeather && targetWarmth < 15.0 && targetWarmth > 4.5) {
      setSelectionSlotId(result, cat, '');
      continue;
    }

    const randomIdx: number = Math.floor(Math.random() * pool.length);
    setSelectionSlotId(result, cat, pool[randomIdx].id);
  }

  return result;
}

/**
 * 将缓存的 7 日预报中某一天转为 WeatherInfo（支持完全离线查看未来几天穿搭推荐）
 */
export function buildWeatherForForecastDay(baseWeather: WeatherInfo, dayIndex: number): WeatherInfo {
  if (dayIndex <= 0 || dayIndex >= baseWeather.dailyForecasts.length) {
    return cloneWeatherInfo(baseWeather);
  }
  const day: DailyForecast = baseWeather.dailyForecasts[dayIndex];
  const next: WeatherInfo = cloneWeatherInfo(baseWeather);
  const avgTemp: number = Math.round((day.tempMin + day.tempMax) / 2.0);
  next.currentTemp = avgTemp;
  next.feelsLikeTemp = day.windSpeedKmh >= 20 ? avgTemp - 2 : avgTemp;
  next.tempMin = day.tempMin;
  next.tempMax = day.tempMax;
  next.windSpeedKmh = day.windSpeedKmh;
  next.precipProb = day.precipProb;
  next.condition = day.condition;
  next.conditionText = getWeatherConditionMeta(day.condition).label;
  next.forecastDate = day.date;
  if (baseWeather.source === WeatherSource.ONLINE_API) {
    next.source = WeatherSource.CACHED_FORECAST;
  }
  return next;
}
