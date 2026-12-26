# PRD · 多站点模式（Multi-Mode）重构

## 1. 项目信息

| 项 | 内容 |
| --- | --- |
| Language | 中文 |
| Programming Language | Flutter 3.24 / Dart 3 / Provider / Material 3（沿用现有栈，新增 Kotlin 原生小组件适配） |
| Project Name | `workbuddy2api_mobile_multi_mode` |
| 原始需求复述 | 「在增加站点支持 https://github.com/ithtelab/workbuddy-manager 这种系统 你可以把数据展示完全重构进行改为多站点模式 每个模式按照仓库名称规定 你只需处理我们当前其他的系统数据直接反射当前展示就行了」 |

**产品意图**：新增 `workbuddy-manager` 后端支持；将站点抽象为「模式（按上游仓库名命名）」，每个模式通过适配层把上游数据**反射映射**到现有统一展示模型与页面，不另起一套 UI；已配置老站点零迁移继续可用。

**现状基线**：仅支持 `yreidev/workbuddy2api-panel`（`/panel/api/*`，`Authorization: Bearer <api_key>`）；7 个主页面（总览/用量/请求/账号/设置/平台账号/积分与到期/运行日志）+ 模型目录 + 多站管理；原生 `WbWidgets.kt` 的 `WbWorker` 直连 `/panel/api/overview` 与 `/panel/api/usage?from=`。

---

## 2. 产品定义

### 2.1 产品目标（3 个正交目标）

1. **多模式兼容**：以「模式 = 上游仓库名」为唯一契约，支持 `workbuddy2api-panel` 与 `workbuddy-manager` 并存，未来新增后端只需新增适配器，不改 UI。
2. **零迁移与零割裂**：老站点数据、密钥、首页布局与小组件继续可用；同类数据（账号、用量、请求、积分）在两种模式下复用同一套页面与交互。
3. **能力边界可感知**：manager 缺失的能力（平台账号、积分包/流水、系统运行日志、部分运维写操作）给出明确降级提示，不出现报错、白屏或误导性数据。

### 2.2 用户故事

1. As a 老用户，I want 升级后原有面板站点无需重新配置就能正常显示，so that 升级零成本、不丢密钥与布局。
2. As a 运维人员，I want 添加 `workbuddy-manager` 站点时自动识别模式并选 `wbt_` Token 或用户名密码登录，so that 一次填完即可连接。
3. As a 运维人员，I want 在总览/用量/请求/账号页看到 manager 的统计、日志与账号池数据，so that 不用切换 App 就能监控两套系统。
4. As a 运维人员，I want 切换站点时看到当前模式标识，且小组件/后台通知按当前模式取数，so that 桌面与通知数据与 App 内一致。
5. As a 用户，I want 进入 manager 不支持的页面时看到清晰的「该模式不支持」说明与替代入口，so that 不会误以为数据加载失败。

---

## 3. 技术规范

### 3.1 模式命名与识别策略

**命名规则**：模式值严格等于上游仓库名（小写 kebab-case），作为 `Site.mode` 持久化：

| 模式值 | 上游仓库 | 接口根 | 鉴权 |
| --- | --- | --- | --- |
| `workbuddy2api-panel` | `yreidev/workbuddy2api-panel` | `/panel/api/*` | `Bearer <api_key>`（可空） |
| `workbuddy-manager` | `ithtelab/workbuddy-manager` | `/api/*` | `Bearer wbt_...` 或 `POST /api/login` 会话 Cookie `wb_session`（必填） |

**自动识别（新增/编辑站点，默认「自动识别」）**：
1. `GET {baseUrl}/api/healthz` 返回 HTTP 200 且 `service == "workbuddy-manager"` → 判定 `workbuddy-manager`；
2. 否则探测 `{baseUrl}/panel/api/overview` 成功 → 判定 `workbuddy2api-panel`；
3. 两者都不命中 → 报错提示「无法识别站点模式，请手动选择」。
   - 注：`healthz` 无需鉴权，须在携带凭据前独立调用，避免 manager 的 401 干扰识别。

**手动选择**：站点表单提供模式下拉「自动识别 / workbuddy2api-panel / workbuddy-manager」；手动选择优先于自动识别，但仍按所选模式执行连通性校验（manager 校验 `/api/stats/summary`，panel 校验 `/panel/api/overview`）。编辑站点时切换模式需二次确认并重新填鉴权。

**老站点兼容**：
- `Site.fromJson` 中 `mode` 缺失时默认 `workbuddy2api-panel`，`baseUrl`/`apiKey` 与 KeyStore 存储 key 完全不变，不强制重配、不弹迁移提示。
- 老站点即使路径含 `/panel` 也按 `normalizeBaseUrl` 原逻辑处理；后台不做破坏性自动模式改写。仅当老站点鉴权失败且 `healthz` 识别为 manager 时，提示「检测到 workbuddy-manager，是否切换模式」。

### 3.2 适配器架构（反射层）

- 新增 `SiteMode` 枚举与 `BackendAdapter` 抽象，统一输出现有 `Overview / UsageData / RequestMetrics / RequestEvent / Account / AiModel / LogEntry / ProvidersData / PackagesData / CreditLogData` 模型。
- `PanelAdapter` 复用现有 `ApiClient`；`ManagerAdapter` 实现下述映射，上层 `AppState` 与 UI 仅通过适配器取数，不按模式分叉渲染。
- `AppState.api` 改为 `BackendAdapter`，`switchSite` / `addSite` / `updateSite` 按 `site.mode` 重建适配器；`SiteFormPage.testSite` 返回「识别出的模式 + 连通结果」。

**核心映射表（manager → 现有模型）**：

| 统一模型 | manager 来源 | 关键字段映射 |
| --- | --- | --- |
| `Overview` | `/api/accounts` + `/api/stats/summary` | `total`=accounts.length；`healthy`=healthy 计数（disabled/manual_disabled/disabled_by_panel→disabled；paused 无则 0）；`cooling`=cooling；`inFlightFull`=Σ in_flight；`version`=`/api/system/versions` 的 `manager`；`accounts` 逐条映射 |
| `Account` | `/api/accounts.accounts[]` | `uid`←uid（保留 `filename` 作写操作主键）、`nickname`/`note`/`credits`/`cooling`/`coolRemainingSec`←cool_remaining_sec/`disabled`←disabled\|\|manual_disabled\|\|disabled_by_panel/`inFlight`/`successCount`/`errTotal`/`consecutiveFails`/`lastSuccess`/`enterprise`←enterprise_id/`checkinDone`←checkin_today/`realm`/`rateLimitedModels`←rate_limited_models（map `reset_at`→until，`model`）；`paused`/`creditsExpiring`/`modelCosts` 无则默认 |
| `UsageData.totals` | `/api/stats/summary` | `requests`←total_requests、`errors`←failures 汇总、`totalTokens`←total_tokens、`credits`←total_credit；区分时间窗用 today_* / week_* |
| `UsageData.series` | `/api/stats/daily?days=N` 或 `/api/stats/hourly?day=` | `t`←day、`requests`←requests、`totalTokens`←prompt_tokens+completion_tokens、`errors`←failed；`credit`←credit |
| `UsageData.byModel / byAccount / byKey` | `/api/stats/by-model?days=N`、`/api/stats/by-account?days=N`、`/api/stats/by-key?days=N` | `key`←name/account、`requests`、`totalTokens`、`credits`←credit；`by-account` 需按 `account` 聚合 `{items,total,truncated}` |
| `UsageTotals.creditUnits` | 同上 `credit` | 单单位（默认 `workbuddy:credits`），不拆分多平台（见 Open Questions Q1） |
| `RequestMetrics` / `RequestEvent` | `/api/logs?page=&size=&status=` | `total`→completed；`ts`→time、`id`→requestId、`account`/`key_name`→account、`model`/`mapped_model`→model、`status`→status、`ok`←status<400、`latency_ms`→durationMs、`first_token_ms`→ttfbMs、`prompt_tokens`/`completion_tokens`/`cache_hit_tokens`/`cache_miss_tokens`/`credit`/`cost`、`ip`→clientIp、`ua`→userAgent、`error`、`key_id`→apiKey、`realm`→target；关键字搜索与筛选在客户端执行 |
| `AiModel` | `/api/models` | `models[]` best-effort 映射（缺字段留空） |
| `LogEntry` | `/api/accounts/task-logs?limit=`、`/api/accounts/checkin-logs` | 映射到「任务 / 签到」频道 |
| 运维写操作 | `POST /api/accounts/checkin-all`、`/{filename}/checkin`、`/{filename}/credits`、`/{filename}/test` | 对应「一键签到 / 单号签到 / 刷新积分 / 测活」 |

**RangePreset → manager 参数**：`today`→`daily?days=1`+`hourly?day=今天`+`summary`；`h24`/`d3`/`d7`/`d30`→`days=1/3/7/30`；`all`→`days=3650`（或后端支持的最大值，见 Q4）；`custom`→按天数差取 `days`。

### 3.3 页面支持矩阵与降级交互

| 页面 / 模块 | `workbuddy2api-panel` | `workbuddy-manager` | 降级交互 |
| --- | --- | --- | --- |
| 总览 · 账号概览 / 用量趋势 / 模型消耗 / 账号健康 / 最近请求 | 完整 | **完整（反射）** | 无 |
| 总览 · 模型限流 `locks` | 完整 | **反射支持（口径简化）**：由 `rate_limited_models` 聚合「模型 / 受限账号数 / 最早 reset_at」 | 无精确 servable/locked 数量时展示「受限账号数」 |
| 总览 · 模型可用量 `capacity` | 完整 | **降级**：缺 `model_costs` 单价 | 隐藏该模块；首页布局编辑中标注「当前模式不支持」 |
| 总览 · 积分到期 `expiry` | 完整 | **降级**：缺积分包/到期时间 | 隐藏该模块 |
| 用量 | 完整 | **完整（反射）**；积分汇总按单单位展示 | 无多平台分单位切换时标注「积分口径以 manager 为准」 |
| 请求明细 | 完整 | **完整（反射）**；分页按 `page/size`，搜索/筛选客户端执行 | 超出后端可查历史时提示 |
| 账号 | 完整 | **完整（反射）**；签到、刷新积分、单号测活可用 | 暂停/恢复/解冻/禁用/备注/优先级无写接口 → 隐藏对应按钮，详情页底部提示「当前模式不支持该操作」；账号标识用 `filename` 而非 `uid` |
| 设置 | 完整 | 完整 + 展示「当前模式」与切换入口 | 无 |
| 平台账号 | 完整 | **降级**：无 `providers` 接口 | 保留 Tab/入口，展示空态「当前模式（workbuddy-manager）不支持平台账号」+「查看账号池」跳转按钮；不弹错误横幅 |
| 积分与到期 | 完整 | **降级**：无 `packages` / `credit_log` | 空态「当前模式不支持积分包与流水」+ 说明；可在 P2 用 `accounts.credits` 提供余额概览 |
| 运行日志 | 完整 | **降级替代（P1）**：展示 `task-logs` / `checkin-logs` | 频道名切换为「任务日志 / 签到日志」；若为空展示空态 |
| 模型目录 | 完整 | **反射支持**：`/api/models` | 字段缺失处显示「—」 |
| 网页版入口 | 打开 `{baseUrl}/panel` | 打开 `{baseUrl}`（见 Q5） | 按模式拼接 URL |

**统一降级组件**：`UnsupportedPanel(icon, title, description, action?)`，文案必须点明「当前模式：`workbuddy-manager`」及「不支持的原因是上游未提供对应接口」，并提供前往可用页面的按钮；刷新时不触发对应请求，避免无意义 404 与告警横幅。

### 3.4 鉴权表单（站点配置 / AuthPage）

- **通用**：站点名称、站点域名、「模式」下拉（默认自动识别）。识别成功后显示「已识别：workbuddy-manager」标签。
- **`workbuddy2api-panel`**：访问密钥 `api_key`（Bearer，可留空），沿用现有交互与错误提示。
- **`workbuddy-manager`**（所有 `/api/*` 必须鉴权，不允许空凭据）：鉴权方式分段控件二选一：
  1. **访问令牌（推荐）**：输入 `wbt_...` Token（在 manager「设置 → 访问令牌」生成），以 `Authorization: Bearer <token>` 发送；
  2. **用户名 / 密码**：提交 `POST /api/login {username, password}`，取响应会话 Cookie `wb_session`，后续请求以 `Cookie: wb_session=...` 发送。
- **安全存储**：Token / Cookie / 用户名密码凭据统一写入 `flutter_secure_storage`（KeyStore），按 `site.id` 分站隔离，密钥不进 `sites_json`；密码仅在登录换取 Cookie 后不落盘（见 Q3）。AuthPage 文案按模式区分「密钥失效」/「会话过期，请重新登录」。
- **401 处理**：`AuthException` 统一触发 `authFailed=true` 与顶部修复横幅；manager 会话模式点击「去更新」进入登录表单。

### 3.5 桌面小组件 / 后台任务

- `WidgetBridge.configure` 扩展字段：`mode`、`authType`（`bearer` / `cookie`）、`token`（Cookie 以 `wb_session=...` 形式传递）；原生 `WbPrefs` 加密保存（见 Q6）。
- `WbWorker` 按 `mode` 分支取数并**归一化为同一快照 JSON**（`pushSnapshot` 结构不变，UI 无需改）：
  - `workbuddy2api-panel`：沿用 `/panel/api/overview` + `/panel/api/usage?from=`；
  - `workbuddy-manager`：`GET /api/stats/summary`、`GET /api/accounts`、`GET /api/stats/daily?days=1`（或 `hourly?day=`），归一化：`total`=账号数、`healthy`/`cooling`/`disabled`/`paused` 按状态映射、`in_flight`=Σin_flight、`today_tokens`=today_tokens、`today_requests`=today_requests、`today_errors`=failures.today_4xx+today_5xx、`success_rate` 由请求/失败计算、`version`=manager 版本、`model`/`capacity` 降级为「今日已用 token」占位（无单价）。
- 三种小组件（账号概览/今日用量/模型可用量）、后台开关、告警通知（全不可用 / 成功率低于阈值 / 冷却占比）均基于归一化快照工作，逻辑不变；manager 模式模型可用量组件显示「该模式不支持可用量估算」并保留今日已用数据。

### 3.6 需求池与验收标准

**P0（Must have）**
| ID | 需求 | 验收标准 |
| --- | --- | --- |
| P0-1 | `Site.mode` 枚举与持久化，老站点默认 `workbuddy2api-panel` | 升级安装后原有站点列表、密钥、首页布局不变，刷新数据与升级前一致，无迁移弹窗 |
| P0-2 | 自动识别（`healthz` + `overview`）与手动选择 | 添加 manager 站点自动显示 `workbuddy-manager`；添加 panel 站点自动显示 `workbuddy2api-panel`；手动选择可覆盖自动识别 |
| P0-3 | `BackendAdapter` + `ManagerAdapter` 反射映射 | 总览/用量/请求/账号四页在 manager 站点展示真实数据，字段对应正确，下拉刷新生效，切站后数据隔离 |
| P0-4 | manager 双鉴权（Bearer `wbt_` / 用户名密码 Cookie）与 KeyStore 安全存储 | 两种登录方式均可连通并访问受保护接口；401 触发修复页；重启后凭据仍在且 `sites_json` 不含明文密钥 |
| P0-5 | 缺失能力降级交互 | manager 模式下平台账号、积分与到期页展示明确不支持提示且无 404 报错横幅；不可用写操作按钮隐藏或提示 |
| P0-6 | 原生 `WbWorker` 按模式取数并归一化快照 | 后台刷新后三种小组件与通知告警在 manager 模式下显示正确数据，与 App 内一致 |

**P1（Should have）**
| ID | 需求 | 验收标准 |
| --- | --- | --- |
| P1-1 | manager 账号运维写操作映射（checkin-all / checkin / credits / test） | 一键签到、单号签到、刷新积分、单号测活成功并刷新页面；失败显示后端错误 |
| P1-2 | manager 运行日志以 `task-logs` / `checkin-logs` 降级替代 | 运行日志页展示两类日志、可按关键字过滤，空数据有空态 |
| P1-3 | 首页 `locks` 模块由 `rate_limited_models` 聚合 | 展示受限模型、受限账号数与恢复时间，与 manager 数据一致 |
| P1-4 | 站点胶囊/多站管理显示模式标签 + 站点设置可切换模式 | 多站共存时清晰区分模式；切换模式后重新鉴权并刷新 |
| P1-5 | 账号页区间消耗、用量页积分消耗在 manager 模式可用 | 展示 today/week/total `credit` 与按模型/账号/密钥的 `credit`，无空数据误判 |

**P2（Nice to have）**
| ID | 需求 | 验收标准 |
| --- | --- | --- |
| P2-1 | 积分与到期页展示 manager `accounts.credits` 余额概览与 `is_expired`/`remain_seconds` | 以只读方式展示账号积分余额与过期状态，明确标注非积分包口径 |
| P2-2 | manager `/api/stats/realtime` 实时并发/RPM 卡片 | 总览可选展示实时并发与 5 分钟 RPM |
| P2-3 | 老站点静默识别为 manager 时的温和切换引导 | 仅在鉴权失败且 `healthz` 命中时提示一次，用户可忽略 |

### 3.7 关键交互与 UI 草稿

- **站点表单**：`站点名称 → 域名 → 模式（自动识别/手动）→ 鉴权区（随模式动态切换：panel 单密钥 / manager 令牌 or 用户名密码）→ 连接测试反馈（识别标签 + 版本/账号数）→ 保存`。
- **顶部导航**：站点胶囊增加模式小标签（如 `manager`），地球按钮 URL 按模式生成；`authFailed` 横幅文案按模式切换。
- **页面降级**：不新增 Tab、不改导航结构，仅在不支持的页面内替换内容区为 `UnsupportedPanel`；首页布局编辑器中不支持的模块灰显并附「当前模式不支持」。
- **刷新**：沿用各页下拉刷新与 `AppState.refresh()` 并发拉取；manager 模式仅请求适配器支持的接口，缺失接口不进入刷新队列。

---

## 4. 待确认问题（Open Questions）

1. **积分口径**：manager 的 `credit` 是否与 panel 的 WorkBuddy 积分同量纲？能否统一归入单一 `workbuddy:credits` 计费单位展示，还是需另立「manager 积分」标签？
2. **`wbt_` Token 作用域**：只读统计/日志/账号与写操作分别需要哪些 scope？App 是否需要在连接测试时校验 scope 并提示权限不足？
3. **会话生命周期**：`/api/login` 的 `wb_session` 有效期与过期表现？是否需要保存用户名密码以支持自动重新登录，还是仅保存 Cookie 并在过期时引导手动登录？
4. **时间范围与分页上限**：`by-*` 接口 `days` 是否有最大值？`/api/logs?page=&size=` 的 `size` 上限与总页数限制（决定「加载更多」与全部历史口径）？
5. **网页版入口**：manager 的 Next.js 前端地址是根路径 `/` 还是需登录页？内置浏览器是否需携带会话 Cookie？
6. **原生凭据安全**：Kotlin `WbPrefs` 当前是否加密存储？Cookie/令牌下发给后台任务前是否需要升级为 `EncryptedSharedPreferences` 并同步发版？
7. **降级形态确认**：不支持的页面是「保留入口 + 不支持空态」（当前方案）还是「直接隐藏入口」？首页不支持模块是隐藏还是灰显占位？
8. **账号主键**：manager 写接口使用 `{filename}`，`uid` 是否全局唯一且稳定？前端展示与本地缓存应以哪个字段为准？
