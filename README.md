# 暖衣阁（ElectronicWardrobe）— HarmonyOS NEXT 离线电子衣柜应用

基于 **HarmonyOS NEXT (API 12, Stage 模型, ArkTS + ArkUI)** 开发的**离线优先电子衣柜与温感穿搭推荐应用**。

## 核心功能

### 1. 衣物入库与保温度数值管理（我的衣柜）
- **本地沙箱实拍入库**：调用系统安全相册/相机选择器（`@kit.MediaLibraryKit` `PhotoViewPicker`）选择衣物照片并自动拷贝至应用私有沙箱 `filesDir/clothing_images/`，断网或原相册删除后仍可长期离线展示；无照片时自动生成基于真实色系的配色品类卡片。
- **精细化保温度数值（0.5 ~ 15.0）**：每件衣物具备可量化保暖值（每 `1.0` 点约抵御 `1.15°C` 降温），入库时可按款式模板自动估算初始值，并通过 `0.5` 步进滑块与微调按钮精确校准。
- **完整属性体系**：支持 6 大部位分类（外套、上装、内搭、下装、鞋履、配饰）、12 种常用色系、适用季节、面料、**防风 / 防水特性开关**、常穿收藏以及**可穿 / 待洗**状态（待洗衣物推荐时自动跳过）。
- **开箱即用**：首次启动自动预置 20 件四季示例衣物与 3 套示范搭配，无需联网即可立即体验全部流程。

### 2. 多模态选择器穿搭搭配台（搭配台）
- **6 大槽位三重选择器**：
  1. **可视化选择器弹窗**：点击任意部位查看所有单品，并实时预览“换穿此件后的整套总保暖值与体感等级”。
  2. **快捷切款器（`‹` / `›`）**：一键顺序循环切换单品或留空。
  3. **鸿蒙原生滚轮选择器（`TextPickerDialog`）**：快速滚动挑选并直观对比每件衣物的保暖值。
- **锁定单品 + 随天气随机**：支持锁定心仪单品（`🔒`），对其余槽位执行随当前天气目标保暖值加权的智能随机搭配。
- **实时保暖仪表盘**：自动计算基础保暖值 + 科学叠穿锁温空气层加成（`内搭+上装 +0.5`、`上装+外套 +0.5`），输出适宜温度区间与防风/防雨/温差提醒。
- **方案保存与穿着打卡**：支持按场合保存至本地穿搭库，一键记录“今日穿这套”统计单品穿着频次。

### 3. 天气获取与智能温感推荐（今日推荐）
- **科学温感模型**：综合实时体感温度、全天高低温均温、风寒效应、降水湿冷效应以及用户个人体感偏好（`偏怕冷 +2.0` / `标准 0` / `偏怕热 -2.0`）计算当日**目标保暖值**。
- **多目标推荐算法**：综合保暖精准度（55 分）、风雨与大温差叠穿防护（20 分）、色彩和谐度（15 分）、收藏与新鲜度（10 分）输出多样化 Top-4 方案，并提供清晰中文推荐理由。
- **未来 7 天离线预报预演**：点击未来任意一天即可切换该日气候并预演穿搭方案。

### 4. 全链路离线使用设计
- **全量本地存储**：衣物目录、穿搭方案与 7 天天气缓存全部持久化于本地 SQLite 关系型数据库（`@kit.ArkData` `relationalStore`），设置持久化于 `preferences`，零云端账号依赖。
- **三层离线天气回退**：
  1. **离线 7 天预报自动对齐**：有网时从免 Key 的 Open-Meteo 获取实时+未来 7 天天气并写入 SQLite；之后断网数日仍可自动匹配当天预报。
  2. **离线调温与 6 大气候情景模拟**：完全无网也可通过温度/温差/风速滑块与天气图标手动设定气候，实时获取推荐。
  3. **纯离线运行开关**：在「穿搭与离线」页一键开启后，应用完全禁止任何网络请求；同时内置 34 城离线坐标库及本地 JSON 备份/恢复。

## 保温度参考刻度

| 衣物示例 | 参考保暖值 | 组合示例总保暖值 | 适宜气温区间 |
| --- | :---: | :---: | :---: |
| 短袖T恤 / 短裤 / 运动鞋 | 1.5 / 1.0 / 1.0 | 3.5 | 20°C ~ 34°C |
| 长袖衬衫 + 牛仔裤 + 跑鞋 | 3.0 / 3.0 / 1.0 | 7.0 | 16°C ~ 23°C |
| 连帽卫衣 + 风衣 + 牛仔裤 + 马丁靴 | 4.5 / 5.5 / 3.0 / 2.0 (+0.5叠穿) | 15.5 | 6°C ~ 13°C |
| 德绒内搭 + 羊绒毛衣 + 厚羽绒服 + 加绒裤 + 靴子 + 围巾 | 3.5 / 6.5 / 12.0 / 5.5 / 2.0 / 2.0 (+1.0叠穿) | 32.5 | -10°C ~ -3°C |

## 目录结构

```text
ElectronicWardrobe/
├── AppScope/                          # 应用级配置与全局图标资源
├── hvigor/                            # DevEco Studio 5.0+ 构建配置
├── build-profile.json5                # HarmonyOS NEXT 5.0.0(12) 构建配置
└── entry/
    └── src/
        ├── main/
        │   ├── module.json5           # 权限（网络/网络状态/可选粗定位）与入口 Ability
        │   ├── resources/             # 中英文字符串、配色、启动图与路由配置
        │   └── ets/
        │       ├── entryability/      # EntryAbility 生命周期与状态栏沉浸配置
        │       ├── model/             # ClothingModels / OutfitModels / WeatherModels
        │       ├── engine/            # WarmthCalculator / OutfitRecommender
        │       ├── data/              # WardrobeDatabase(SQLite) / PreferencesManager / SeedData / Serializer
        │       ├── service/           # WeatherService / WeatherParser / ImageStorageService
        │       ├── components/        # GarmentVisualCard / AddEditClothingSheet / ClothingPickerSheet / WeatherControlsSheet
        │       ├── views/             # RecommendView / OutfitBuilderView / WardrobeView / OutfitsAndSettingsView
        │       └── pages/             # Index.ets（四标签主框架与统一 Sheet 调度）
        └── test/                      # Hypium 单元测试（WardrobeEngine.test.ets）
```

## 在 DevEco Studio 中运行

1. 使用 **DevEco Studio 5.0.0 及以上版本**（配套 HarmonyOS NEXT API 12+ SDK）打开本项目根目录。
2. 等待 Hvigor 自动同步依赖（Sync Now）。
3. 连接 HarmonyOS NEXT 真机或启动官方模拟器，点击 **Run (`entry`)** 即可安装体验（也可直接使用 Previewer 预览 `entry/src/main/ets/pages/Index.ets`）。
4. 可在 `entry/src/test/WardrobeEngine.test.ets` 中右键运行 Hypium 单元测试验证温感计算、离线缓存与推荐引擎。
