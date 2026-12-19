# 暖衣阁（ElectronicWardrobe）— HarmonyOS NEXT 离线电子衣柜应用

基于 **HarmonyOS NEXT (API 12, Stage 模型, ArkTS + ArkUI)** 开发的**离线优先电子衣柜与温感穿搭推荐应用**。

## 核心功能

### 1. 真人抠脸与衣物自动离线抠图（我的衣柜 & 头像工作台）
- **真人头像上传与端侧离线自动抠脸**：上传真人正面照后，端侧自动调用 `@kit.CoreVisionKit`（`faceDetector` 人脸框定位 + `subjectSegmentation` 发丝级人像主体分割）并叠加下颌平滑淡出蒙版，精准抠出她的脸与发型（自动切除原照片背景与衣领）输出透明 PNG 存入应用私有沙箱 `filesDir/avatar/`；在无端侧 AI 能力的设备/模拟器上自动无缝降级为纯 ArkTS 离线背景剥离与羽化抠脸算法。支持在「真人头像与试衣模特」工作台自由微调头像缩放比例、上下位置、模特身形比例与试衣镜背景氛围。
- **衣物入库自动抠图存库**：通过 `@kit.MediaLibraryKit` `PhotoViewPicker` 拍照或选图入库时，端侧自动抠出衣物主体并裁去透明白边保存为透明 PNG 至 `filesDir/clothing_images/`，同时保留原图支持一键切换「✨ 透明抠图 / 📷 保留原图」、AI 重抠、容差微调，以及在设置页对历史未抠图实拍衣物一键批量补抠。
- **精细化保温度数值（0.5 ~ 15.0）与快捷筛选**：每件衣物具备可量化保暖值（每 `1.0` 点约抵御 `1.15°C` 降温），支持 6 大部位分类、12 种色系、防风/防水开关、洗护状态以及「★ 收藏 / ✓ 可穿 / ✨ 已抠图」快捷筛选，删除衣物与穿搭方案均带防误删二次确认弹窗。
- **开箱即用**：首次启动自动预置 20 件四季示例衣物与 3 套示范搭配，无需联网即可立即体验全部流程。

### 2. 真人试衣镜（左右滑动 / 点击换装）与多模态选择器（试衣搭配）
- **交互式真人试衣镜**：顶部展示自动抠出的真人头像，下方分「上身（支持外套 / 上装 / 内搭叠穿切层与伴随层透视）」「下装」「鞋履」「配饰」四区，全区支持 **左右滑动（`PanGesture`）流畅换装 + 两侧 `‹/›` 箭头切款 + 点击打开可视化选图弹窗**，自动抠出的透明 PNG 衣物直接去背景悬浮试穿。
- **双视图与三重选择器**：可一键在「🪞 真人试衣镜」与「⊞ 6 格平铺画布」间切换，并保留底部 6 部位快捷切款器、可视化选择器弹窗与鸿蒙原生滚轮选择器（`TextPickerDialog`）。
- **一键锁选 / 解锁 + 随天气随机**：支持单部位锁定或一键锁选全部已选单品，再对其余槽位按当前天气目标保暖值智能随机搭配。
- **实时保暖仪表盘**：自动计算基础保暖值 + 科学叠穿锁温空气层加成（`内搭+上装 +0.5`、`上装+外套 +0.5`），输出适宜温度区间与防风/防雨/温差提醒。
- **方案保存与穿着打卡**：支持按场合保存至本地穿搭库，一键记录“今日穿这套”统计单品穿着频次。

### 3. 天气获取与智能温感推荐（今日推荐）
- **科学温感模型**：综合实时体感温度、全天高低温均温、风寒效应、降水湿冷效应以及用户个人体感偏好（`偏怕冷 +2.0` / `标准 0` / `偏怕热 -2.0`）计算当日**目标保暖值**。
- **多目标推荐算法**：综合保暖精准度（55 分）、风雨与大温差叠穿防护（20 分）、色彩和谐度（15 分）、收藏与新鲜度（10 分）输出多样化 Top-4 方案，并提供清晰中文推荐理由与一键「🪞 去试衣镜搭配」入口。
- **未来 7 天离线预报预演**：点击未来任意一天即可切换该日气候并预演穿搭方案。

### 4. 全链路离线使用与鸿蒙原生换机 / 云备份设计
- **全量本地存储**：衣物目录（含抠图/原图路径与自动 SQLite 列迁移）、穿搭方案与 7 天天气缓存全部持久化于本地 SQLite（`@kit.ArkData` `relationalStore`），真人头像配置与偏好持久化于 `preferences`，所有抠图均在端侧离线完成，照片永不上传云端。
- **本地变动静默自动快照（无需云空间会员）**：默认开启，每次新增/编辑/删除衣物、抠图、保存穿搭或修改偏好后 1.2 秒防抖静默刷新 `backups/auto_local_snapshot.json` 与 SQLite 单文件快照，支持在设置页随时开关、查看最近落盘时间并一键从最新本地快照回滚恢复。
- **外部文件管理器完整导入导出（`DocumentViewPicker` + Schema v4 便携包）**：无需敏感存储权限，一键导出单文件 `.json` 备份包到系统「文件管理」（自动以 Base64 内嵌透明抠图、原图与真人抠脸头像，按展示图优先与安全体积上限打包），可存网盘、发微信或跨账号导入任意新机并自动还原全部图片与路径自愈。
- **鸿蒙原生换机克隆与系统整机云备份（`BackupExtensionAbility`）**：
  - 通过 `backup_config.json` 显式声明 `database/`、`files/`、`preferences/` 与 `haps/*/files/` 备份范围，自动覆盖 SQLite 衣柜与穿搭库、衣物原图与透明抠图、真人抠脸头像、温感与离线偏好设置。
  - `EntryBackupAbility.onBackupEx` 在系统打包前自动执行 SQLite `PRAGMA wal_checkpoint(TRUNCATE)`、生成一致性单文件 RDB 快照并写入 Schema v3 全量 JSON 兜底清单。
  - `EntryBackupAbility.onRestoreEx` 在手机克隆或系统云端恢复后自动执行表结构迁移、RDB 快照与多份本地/系统清单择优重建、跨机沙箱路径规整与断图自愈（抠图缺失自动降级原图或矢量色卡），并阻止新机首次启动用示例数据覆盖已恢复的个人衣柜。
  - 在「穿搭与离线」页提供「自动备份与换机同步」状态看板，展示本地自动快照、系统快照与换机恢复记录，并支持一键「立即落盘换机 / 云备份快照」。
- **三层离线天气回退**：
  1. **离线 7 天预报自动对齐**：有网时从免 Key 的 Open-Meteo 获取实时+未来 7 天天气并写入 SQLite；之后断网数日仍可自动匹配当天预报。
  2. **离线调温与 6 大气候情景模拟**：完全无网也可通过温度/温差/风速滑块与天气图标手动设定气候，实时获取推荐。
  3. **纯离线运行开关**：在「穿搭与离线」页一键开启后，应用完全禁止任何网络请求；同时内置 34 城离线坐标库及本地/外部备份恢复（支持 Schema v4 便携包、v3 系统/自动清单并向下兼容 v1/v2）。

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
├── code-linter.json5                  # ArkTS 代码规范配置
└── entry/
    └── src/
        ├── main/
        │   ├── module.json5           # 权限（网络/网络状态/可选粗定位）、EntryAbility 与 EntryBackupAbility
        │   ├── resources/             # 中英文字符串、配色、启动图、路由配置与 backup_config.json
        │   └── ets/
        │       ├── entryability/      # EntryAbility 生命周期与状态栏沉浸配置
        │       ├── entrybackupability/# EntryBackupAbility（手机克隆 + 系统整机云备份 onBackupEx/onRestoreEx）
        │       ├── model/             # ClothingModels / OutfitModels / WeatherModels / AvatarModels
        │       ├── engine/            # WarmthCalculator / OutfitRecommender / CutoutProcessor
        │       ├── data/              # WardrobeDatabase(SQLite) / PreferencesManager / BackupMigrationHelper / SeedData / Serializer
        │       ├── service/           # CutoutService / ImageStorageService / WeatherService / WeatherParser
        │       ├── components/        # VirtualTryOnStage / AvatarStudioSheet / GarmentVisualCard / AddEditClothingSheet / ClothingPickerSheet / WeatherControlsSheet
        │       ├── views/             # RecommendView / OutfitBuilderView / WardrobeView / OutfitsAndSettingsView
        │       └── pages/             # Index.ets（四标签主框架与统一 Sheet 调度）
        └── test/                      # Hypium 单元测试（WardrobeEngine.test.ets）
```

## 在 DevEco Studio 中运行

1. 使用 **DevEco Studio 5.0.0 及以上版本**（配套 HarmonyOS NEXT API 12+ SDK）打开本项目根目录。
2. 等待 Hvigor 自动同步依赖（Sync Now）。
3. 连接 HarmonyOS NEXT 真机或启动官方模拟器，点击 **Run (`entry`)** 即可安装体验（也可直接使用 Previewer 预览 `entry/src/main/ets/pages/Index.ets`）。
4. 可在 `entry/src/test/WardrobeEngine.test.ets` 中右键运行 Hypium 单元测试验证温感计算、离线缓存与推荐引擎。
