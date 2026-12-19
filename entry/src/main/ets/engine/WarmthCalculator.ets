import { ClothingCategory, ClothingItem, formatWarmth } from '../model/ClothingModels';
import { OutfitThermalEvaluation, ThermalComfortLevel } from '../model/OutfitModels';
import {
  getThermalPreferenceOffset,
  ThermalPreference,
  WeatherCondition,
  WeatherInfo
} from '../model/WeatherModels';

export interface WarmthBreakdown {
  baseWarmth: number;
  layerBonus: number;
  totalWarmth: number;
}

export interface TempRange {
  minTemp: number;
  maxTemp: number;
  optimalTemp: number;
}

const BASE_COMFORT_TEMP_C: number = 27.0;
const TEMP_PER_WARMTH_UNIT: number = 1.15;

export function roundToHalf(value: number): number {
  return Math.round(value * 2) / 2;
}

/**
 * 计算当前天气的综合体感温度（综合实时体感、昼夜均温、风寒与湿冷效应）
 */
export function calculateEffectiveTemperature(weather: WeatherInfo): number {
  const dailyMidTemp: number = (weather.tempMin + weather.tempMax) / 2.0;
  let effective: number = weather.feelsLikeTemp * 0.55 + dailyMidTemp * 0.45;

  if (weather.windSpeedKmh >= 30) {
    effective -= 2.5;
  } else if (weather.windSpeedKmh >= 20) {
    effective -= 1.5;
  } else if (weather.windSpeedKmh >= 15) {
    effective -= 0.8;
  }

  if (weather.condition === WeatherCondition.SNOWY) {
    effective -= 2.0;
  } else if (weather.condition === WeatherCondition.HEAVY_RAIN) {
    effective -= 1.5;
  } else if (weather.condition === WeatherCondition.RAINY) {
    effective -= 1.0;
  }

  return Math.round(effective * 10) / 10;
}

/**
 * 根据天气与个人体感偏好计算今日目标保暖数值（范围 2.0 ~ 30.0）
 */
export function calculateTargetWarmth(weather: WeatherInfo, preference: ThermalPreference): number {
  const effectiveTemp: number = calculateEffectiveTemperature(weather);
  const offset: number = getThermalPreferenceOffset(preference);
  const raw: number = (BASE_COMFORT_TEMP_C - effectiveTemp) / TEMP_PER_WARMTH_UNIT + offset;
  const rounded: number = roundToHalf(raw);
  if (rounded < 2.0) {
    return 2.0;
  }
  if (rounded > 30.0) {
    return 30.0;
  }
  return rounded;
}

/**
 * 计算整套穿搭的总保暖值（含科学叠穿空气隔热层加成）
 */
export function calculateOutfitWarmth(items: ClothingItem[]): WarmthBreakdown {
  let baseWarmth: number = 0;
  let hasInner: boolean = false;
  let hasTop: boolean = false;
  let hasOuterwear: boolean = false;

  for (let i = 0; i < items.length; i++) {
    const item: ClothingItem = items[i];
    baseWarmth += item.warmthValue;
    if (item.category === ClothingCategory.INNER) {
      hasInner = true;
    } else if (item.category === ClothingCategory.TOP) {
      hasTop = true;
    } else if (item.category === ClothingCategory.OUTERWEAR) {
      hasOuterwear = true;
    }
  }

  let layerBonus: number = 0;
  if (hasInner && hasTop) {
    layerBonus += 0.5;
  }
  if (hasTop && hasOuterwear) {
    layerBonus += 0.5;
  }

  const roundedBase: number = roundToHalf(baseWarmth);
  const totalWarmth: number = roundToHalf(roundedBase + layerBonus);
  return {
    baseWarmth: roundedBase,
    layerBonus: layerBonus,
    totalWarmth: totalWarmth
  };
}

/**
 * 将总保暖数值映射为适宜气温区间
 */
export function calculateSuitableTempRange(totalWarmth: number): TempRange {
  if (totalWarmth <= 0) {
    return { minTemp: 24, maxTemp: 35, optimalTemp: 28 };
  }
  const optimal: number = Math.round(BASE_COMFORT_TEMP_C - totalWarmth * TEMP_PER_WARMTH_UNIT);
  const minTemp: number = optimal - 3;
  const maxTemp: number = totalWarmth <= 4.0 ? Math.max(optimal + 8, 34) : optimal + 4;
  return {
    minTemp: minTemp,
    maxTemp: maxTemp,
    optimalTemp: optimal
  };
}

/**
 * 判断天气是否需要防雨或防风
 */
export function isRainyWeather(weather: WeatherInfo): boolean {
  return weather.condition === WeatherCondition.RAINY ||
    weather.condition === WeatherCondition.HEAVY_RAIN ||
    weather.precipProb >= 60;
}

export function isWindyWeather(weather: WeatherInfo): boolean {
  return weather.condition === WeatherCondition.WINDY || weather.windSpeedKmh >= 20;
}

export function getDiurnalSwing(weather: WeatherInfo): number {
  return Math.max(0, Math.round(weather.tempMax - weather.tempMin));
}

/**
 * 综合评估一套穿搭在指定天气下的保暖舒适度与实用建议
 */
export function evaluateOutfitForWeather(
  items: ClothingItem[],
  weather: WeatherInfo,
  preference: ThermalPreference
): OutfitThermalEvaluation {
  const result = new OutfitThermalEvaluation();
  const breakdown: WarmthBreakdown = calculateOutfitWarmth(items);
  const targetWarmth: number = calculateTargetWarmth(weather, preference);
  const tempRange: TempRange = calculateSuitableTempRange(breakdown.totalWarmth);

  result.baseWarmth = breakdown.baseWarmth;
  result.layerBonus = breakdown.layerBonus;
  result.totalWarmth = breakdown.totalWarmth;
  result.targetWarmth = targetWarmth;
  result.warmthDelta = roundToHalf(breakdown.totalWarmth - targetWarmth);
  result.suitableTempMin = tempRange.minTemp;
  result.suitableTempMax = tempRange.maxTemp;

  const advisories: string[] = [];

  if (items.length === 0) {
    result.comfortLevel = ThermalComfortLevel.TOO_COLD;
    result.comfortTitle = '待选择衣物';
    result.comfortColor = '#6E6A63';
    result.comfortBg = '#EFECE6';
    advisories.push(`当前天气建议总保暖值约 ${formatWarmth(targetWarmth)}，请使用下方选择器挑选衣物`);
    result.advisories = advisories;
    return result;
  }

  let hasOuterwear: boolean = false;
  let hasTop: boolean = false;
  let hasBottom: boolean = false;
  let hasWaterproofOuterOrShoes: boolean = false;
  let hasWindproofOuter: boolean = false;

  for (let i = 0; i < items.length; i++) {
    const item: ClothingItem = items[i];
    if (item.category === ClothingCategory.OUTERWEAR) {
      hasOuterwear = true;
      if (item.isWindproof) {
        hasWindproofOuter = true;
      }
      if (item.isWaterproof) {
        hasWaterproofOuterOrShoes = true;
      }
    } else if (item.category === ClothingCategory.TOP) {
      hasTop = true;
    } else if (item.category === ClothingCategory.BOTTOM) {
      hasBottom = true;
    } else if (item.category === ClothingCategory.SHOES && item.isWaterproof) {
      hasWaterproofOuterOrShoes = true;
    }
  }

  const delta: number = result.warmthDelta;
  if (delta < -3.5) {
    result.comfortLevel = ThermalComfortLevel.TOO_COLD;
    result.comfortTitle = '明显偏冷';
    result.comfortColor = '#2F5E94';
    result.comfortBg = '#E6F0FA';
    advisories.push(`比目标保暖值低 ${formatWarmth(Math.abs(delta))}，建议加穿外套、保暖内搭或换成更厚单品`);
  } else if (delta < -1.5) {
    result.comfortLevel = ThermalComfortLevel.SLIGHTLY_COOL;
    result.comfortTitle = '略微偏凉';
    result.comfortColor = '#3E729E';
    result.comfortBg = '#ECF4FB';
    advisories.push(`略低于目标值 ${formatWarmth(Math.abs(delta))}，早晚时段可加配围巾或轻薄外套`);
  } else if (delta <= 2.0) {
    result.comfortLevel = ThermalComfortLevel.IDEAL;
    result.comfortTitle = '保暖刚好';
    result.comfortColor = '#2B7A67';
    result.comfortBg = '#E6F5F0';
    advisories.push(`总保暖值 ${formatWarmth(breakdown.totalWarmth)} 与天气目标 ${formatWarmth(targetWarmth)} 高度契合`);
  } else if (delta <= 4.0) {
    result.comfortLevel = ThermalComfortLevel.SLIGHTLY_WARM;
    result.comfortTitle = '略微偏暖';
    result.comfortColor = '#B87224';
    result.comfortBg = '#FDF3E4';
    advisories.push(`高于目标值 ${formatWarmth(delta)}，进入暖气房或午间活动可能稍热`);
  } else {
    result.comfortLevel = ThermalComfortLevel.TOO_HOT;
    result.comfortTitle = '明显偏热';
    result.comfortColor = '#C4473A';
    result.comfortBg = '#FDECEB';
    advisories.push(`超出目标保暖值 ${formatWarmth(delta)}，建议精简外层或更换轻薄透气款`);
  }

  if (!hasTop || !hasBottom) {
    advisories.push('建议同时选择上装与下装以构成完整日常搭配');
  }

  const swing: number = getDiurnalSwing(weather);
  if (swing >= 8 && !hasOuterwear && targetWarmth >= 6.0) {
    advisories.push(`今日昼夜温差达 ${swing}°C，建议增加可穿脱外套（洋葱式叠穿）`);
  }

  if (isRainyWeather(weather) && !hasWaterproofOuterOrShoes) {
    advisories.push('降水概率较高，建议搭配防水外套或防水靴并携带雨具');
  }

  if (isWindyWeather(weather) && !hasWindproofOuter && targetWarmth >= 8.0) {
    advisories.push(`风速 ${Math.round(weather.windSpeedKmh)} km/h，换用防风外套体感会更暖和`);
  }

  if (breakdown.layerBonus > 0) {
    advisories.push(`多层次叠穿提供额外 +${formatWarmth(breakdown.layerBonus)} 锁温空气层加成`);
  }

  result.advisories = advisories;
  return result;
}
