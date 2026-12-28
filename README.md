# WorkBuddy 面板 · Android

**WorkBuddy 面板的原生安卓客户端** —— 打开即连，随时随地看账号池、用量、请求明细；支持桌面小组件、后台刷新与异常通知。

> 同时支持两套后端，按仓库名区分模式，数据反射到同一套页面：
> - [`yreidev/workbuddy2api-panel`](https://github.com/yreidev/workbuddy2api-panel)（AGPL-3.0，`/panel/api/*`）
> - [`ithtelab/workbuddy-manager`](https://github.com/ithtelab/workbuddy-manager)（MIT，`/api/*`）
> 本仓库只包含客户端，直连你的面板，不内置任何服务端逻辑。

![Flutter](https://img.shields.io/badge/Flutter-3.24-02569B?logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/Android-6.0%2B-3DDC84?logo=android&logoColor=white)
![Material 3](https://img.shields.io/badge/Material-3-7C4DFF)
![License](https://img.shields.io/badge/License-MIT-blue)

---

## 截图

| 总览 | 用量 |
| --- | --- |
| ![总览](docs/screenshots/01_home.png) | ![用量](docs/screenshots/02_usage.png) |

| 请求明细 | 账号 |
| --- | --- |
| ![请求](docs/screenshots/03_requests.png) | ![账号](docs/screenshots/04_accounts.png) |

| 设置 | 首次配置 |
| --- | --- |
| ![设置](docs/screenshots/05_settings.png) | ![引导](docs/screenshots/06_onboarding.png) |

| 模型目录 | 应用内更新 |
| --- | --- |
| ![模型](docs/screenshots/07_models.png) | ![更新](docs/screenshots/08_update.png) |

| 平台账号 | 积分到期 |
| --- | --- |
| ![平台账号](docs/screenshots/10_providers.png) | ![积分到期](docs/screenshots/11_credits.png) |

| 积分流水 | 运行日志 |
| --- | --- |
| ![积分流水](docs/screenshots/12_credit_log.png) | ![运行日志](docs/screenshots/13_logs.png) |

| 账号详情 | 浅色主题 |
| --- | --- |
| ![账号详情](docs/screenshots/14_account_sheet.png) | ![浅色](docs/screenshots/09_home_light.png) |

| 积分消耗 | 模型消耗积分 |
| --- | --- |
| ![积分消耗](docs/screenshots/15_usage_credit.png) | ![模型消耗积分](docs/screenshots/16_home_models.png) |

| workbuddy-manager 模式 | 用量明细（含消耗积分） |
| --- | --- |
| ![manager 模式](docs/screenshots/18_manager_home.png) | ![用量明细](docs/screenshots/17_usage_breakdown.png) |

---

## 多站点模式

每个站点绑定一个「模式」，模式值即上游仓库名；添加站点时自动识别，也可手动指定。老站点（无模式字段）默认 `workbuddy2api-panel`，**零迁移**、密钥与首页布局保持不变。

| 模式 | 上游仓库 | 接口根 | 鉴权 |
| --- | --- | --- | --- |
| `workbuddy2api-panel` | `yreidev/workbuddy2api-panel` | `/panel/api/*` | `api_key`（Bearer，可留空） |
| `workbuddy-manager` | `ithtelab/workbuddy-manager` | `/api/*` | `wbt_...` 访问令牌，或用户名 / 密码登录换取会话 Cookie |

- **自动识别**：先无鉴权请求 `/api/healthz` 命中 `service: workbuddy-manager`，否则探测 `/panel/api/overview`。
- **反射展示**：manager 的账号、用量、请求明细、模型与积分数据通过 `ManagerAdapter` 映射到现有模型与页面，不另起一套 UI；桌面小组件与后台告警按当前模式取数并归一化快照。
- **能力边界**：manager 未提供的平台账号、积分包 / 流水、可用量估算与部分写操作按 `supports(Capability)` 降级为明确的「当前模式不支持」提示，不产生 404 告警；运行日志页以任务日志 / 签到日志替代。
- 详细设计见 [PRD](docs/prd-multi-mode.md) 与 [架构设计](docs/architecture-multi-mode.md)。

## 功能

### 数据总览
- **模型可用量**：按选定模型的实测单价（`model_costs`）折算全站剩余积分能产出多少 token，展示「预计 X 亿 token / 今日已用 Y」、剩余积分 / **今日消耗积分** / 中位单价 / 可撑天数。
- **账号概览**：总数、健康、冷却、暂停、禁用、并发、黏性会话与版本号，一条分布条看清池子状态。
- **用量趋势**：今日 token 与近 7 天曲线，成功率 / 延迟 / 缓存命中 / 平均速度；卡片内直接展示**今日消耗积分**（多平台按计费单位分开统计）。
- **模型消耗**：近 7 天按模型展示 token 与对应消耗积分。
- **积分到期**：3 天内 / 4–7 天内到期积分与最早到期账号倒计时，点击进入积分与到期页。
- **账号健康 / 最近请求 / 模型限流**：首页即可扫一眼。
- 卡片**长按拖动排序**，布局编辑器挪到了设置页，不再占用首页空间。

### 用量分析
- 今天 / 24 小时 / 3 天 / 7 天 / 30 天 / 全部历史。
- 按模型、账号、密钥三个维度聚合，含占比条、请求数、**消耗积分**。
- **积分消耗卡片**：汇总所选日期区间的总消耗积分与已扣费样本，按计费平台（WorkBuddy / TraeWork / Qoder / 商汤小浣熊等）分开统计、互不相加；支持按账号 / 按模型查看明细、积分 / 1M token，并可展开全部。多平台同时存在时不会再因为口径不同而显示为空。
- 所有页面**下拉刷新**，不再需要单独的刷新按钮。

### 请求明细
- 默认展示最近请求，支持关键字搜索（模型 / 账号 / IP / UA / 请求 ID）与结果筛选。
- 点击查看完整明细：状态、耗时、TTFB、token、积分、缓存命中、平台、密钥、代理、UA、错误原因。
- 分页加载至最近 1000 条。

### 账号运维
- 搜索 + 状态筛选（正常 / 冷却 / 暂停 / 禁用）。
- 单号操作：刷新余额、签到、暂停 / 恢复选号、解冻、禁用，以及**测活**、**编辑备注**、**调整优先级**。
- 卡片标签展示临期积分、模型级限额数、代理受限与分组；详情展示冷却原因、最近测活、模型级限额（`rate_limited_models`）与屏蔽模型（手动 / 自动）。
- **区间消耗**：账号页顶部可切换今日 / 近 7 天 / 近 30 天 / 全部，汇总全站消耗积分；每张账号卡片与账号详情显示对应区间消耗，支持按账号查看扣费明细。
- 一键全量签到。
- 统计口径跟进后端：全站剩余积分、可用 token 估算与积分流水均排除已禁用账号。

### 平台账号（跟进后端 1.16.0）
- 统一的平台账号页：按平台（含**商汤小浣熊 `raccoon:cn`**、Trae 等）筛选，展示状态、额度进度与模型数。
- 单号与批量操作：测活、刷新额度、签到、领取移动分（`mobile_reward`）。
- 详情面板展示额度包构成、测活模型（可选模型重测）、最近签到 / 移动分与屏蔽模型。
- 卡片与详情显示平台历史累计消耗（`providers.usage` 的 `charge` / `charge_known`，不受时间范围影响）。

### 积分与到期
- **到期构成**：全站剩余积分、3 天内 / 4–7 天内到期积分、可估算账号数，逐账号列出积分包与到期倒计时（≤3 天红色、≤7 天橙色）。
- **积分流水**：区间内领取合计、按来源汇总（签到 / 任务 / 补偿 / 旅行 / 赠礼 / 兑换），支持按来源筛选与逐笔查看。

### 运行日志
- 任务 / 系统两个频道，关键字搜索与日志级别筛选（警告及以上 / 仅错误），最新日志置顶。

### 多站管理
- 导航栏站点胶囊按钮快速切换；密钥分站保存，写入系统 KeyStore。
- 导航栏地球按钮用内置浏览器直接打开当前站点的网页版。

### 桌面小组件（3 种）
| 组件 | 内容 |
| --- | --- |
| 账号概览 `4×2` | 健康 / 总数、冷却·暂停·禁用、健康度进度条 |
| 今日用量 `4×2` | 今日 token、请求数、成功率 |
| 模型可用量 `2×2` | 选定模型的预计可用 token 与已用比例 |

- 刷新频率可在设置里选 15 分钟 / 30 分钟 / 1 小时 / 3 小时 / 6 小时 / 12 小时。
- 数据由 WorkManager 在后台拉取，App 不打开也会更新（受系统省电策略影响）。

### 后台与通知
- 后台自动刷新开关；关闭后不产生任何后台网络请求。
- 紧急通知：账号全部不可用、成功率低于阈值（默认 80%）、超过 60% 账号冷却时推送高优先级通知，同一告警 30 分钟内不重复。

### 应用内更新
- 启动时自动检查 GitHub 仓库的 `update.json`，有新版弹窗展示版本号与更新内容，**重点条目高亮**。
- 内置下载（默认走 `gh-proxy.com` 加速，失败自动回退直连）→ 调起系统安装器。
- 可跳过某个版本；设置页可手动检查。

### 体验
- Material 3 + Material You 动态取色，深色优先，浅色可用。
- 数字等宽、卡片渐变、微动效与骨架屏；页面标题统一放在导航栏。

---

## 安装

1. 到 [Releases](https://github.com/Mr-losfer/workbuddy2api-mobile/releases) 下载最新的 `wb-panel-x.y.z.apk`。
2. 允许「安装未知应用」后安装（Android 8.0+ 会引导授权）。
3. 首次打开填写：
   - **面板域名**：如 `https://panel.example.com`（可带端口；`http://` 也支持）
   - **站点模式**：默认自动识别，也可手动选 `workbuddy2api-panel` / `workbuddy-manager`
   - **凭据**：panel 填 `config.json` 里的 `api_key`（未启用鉴权可留空）；manager 填 `wbt_...` 访问令牌，或选「用户名 / 密码」登录换取会话 Cookie
4. 连接成功后进入总览。

> 应用不经过任何第三方服务器，所有请求直连你的面板；密钥保存在本机 KeyStore。

---

## 更新记录

- **v1.2.1**（2026-12-29）修复 manager 请求记录时间与账号余额积分显示；首页模型可用量改为「今日用量积分」置顶 + 总积分 / 预估能用（双平台支持）；manager 模式新增实时并发 / RPM 卡片。详见 [update.json](update.json)。
- **v1.2.0**（2026-12-27）多站点模式重构：新增 `ithtelab/workbuddy-manager` 支持（按仓库名区分模式、自动识别、双鉴权、数据反射到现有页面、后台小组件归一化、能力降级提示），老站点零迁移。详见 [update.json](update.json)。
- **v1.1.1**（2026-12-15）补齐消耗积分：首页今日消耗积分、用量页积分消耗卡片（按区间 / 平台 / 账号 / 模型）、账号页区间消耗；修复多平台计费单位不同时消耗积分不显示的问题。详见 [update.json](update.json)。
- **v1.1.0**（2026-12-15）跟进后端 1.16.0-beta.14：平台账号管理（含商汤小浣熊）、积分到期与流水、运行日志、账号测活 / 备注 / 优先级、模型级限额与屏蔽模型、积分统计排除禁用账号。详见 [update.json](update.json)。
- **v1.0.0**（2026-12-09）首个正式版：总览 / 用量 / 请求 / 账号 / 多站 / 3 种桌面小组件 / 后台通知 / 应用内更新。

## 构建

环境：Flutter 3.24.5 / Dart 3.5.4、JDK 17、Android SDK 34。

```bash
flutter pub get
flutter build apk --release
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

签名配置在 `android/key.properties`，证书在 `android/keystore/`（**仓库内自带，用于保证升级签名一致**；自行分发请替换为你自己的证书）。

单元测试（模型解析 / 平台映射 / 状态判定）：

```bash
flutter test test/models_test.dart
```

生成截图（golden test，需要 `test/fonts/NotoSansSC-Regular.otf`）：

```bash
flutter test test/screenshots_test.dart --update-goldens
```

联调测试（对着真的面板跑，校验接口字段映射，默认跳过）：

```bash
WB_TEST_BASE=http://127.0.0.1:7863 WB_TEST_KEY=test_key \
  flutter test test/api_live_test.dart
```

CI：推送 `v*` 标签会触发 `.github/workflows/android-release.yml`，自动构建并创建 Release。

### 发版流程

1. 改 `pubspec.yaml` 的 `version`（如 `1.0.1+2`）；
2. 改 `update.json`：`version` / `versionCode` / `date` / `size` / `changelog`（重要条目 `"highlight": true` 会高亮）；
3. `git commit` 后打标签 `git tag v1.0.1 && git push origin main --tags`；
4. CI 构建并发布 Release；手动发版则把 `wb-panel-x.y.z.apk` 传上去，再把 `apk_url` 改成新地址；
5. 老版本 App 下次打开会自动读到 `update.json` 并弹窗提示更新。

---

## 目录结构

```
lib/
├── core/          # API 客户端、数据模型、本地存储、格式化
├── services/      # 应用更新、原生桥（小组件 / 通知 / 安装器）
├── state/         # 全局状态、可用量估算
└── ui/
    ├── pages/     # 总览 / 用量 / 请求 / 账号 / 平台账号 / 积分 / 日志 / 设置 / 站点 / 模型 / 更新
    ├── widgets/   # 卡片、图表、通用组件
    └── theme/     # Material 3 主题与语义色
android/
└── app/src/main/kotlin/.../WbWidgets.kt   # 小组件、后台任务、通知
```

---

## 致谢

- 后端与 Web 面板：[**@yreidev / workbuddy2api-panel**](https://github.com/yreidev/workbuddy2api-panel) 与 [**@ithtelab / workbuddy-manager**](https://github.com/ithtelab/workbuddy-manager)，本项目的所有数据接口都来自它们。请先给原项目点一个 Star。
- [Flutter](https://flutter.dev) · [fl_chart](https://github.com/imaNNeo/fl_chart) · [dio](https://github.com/cfug/dio) · [webview_flutter](https://pub.dev/packages/webview_flutter)
- 图标与字体：Material Symbols、Noto Sans CJK

## 免责声明

本项目是第三方客户端，与 WorkBuddy 官方无关；请遵守你所在地区的法律法规与上游服务条款。后端能力与数据口径以原项目为准。

## License

客户端代码 MIT；`workbuddy2api-panel` 为 AGPL-3.0、`workbuddy-manager` 为 MIT，各自独立分发。
