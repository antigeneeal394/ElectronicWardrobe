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
  });
}
