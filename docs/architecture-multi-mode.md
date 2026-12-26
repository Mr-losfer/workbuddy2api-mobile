# 系统架构设计 + 任务分解 · 多站点模式（Multi-Mode）

> 基于 `docs/prd-multi-mode.md` 与现有 Flutter 工程，已核实上游 `/root/work/workbuddy-manager`（`server/routers/{auth,stats,accounts,logs,models,system}.py`、`web/lib/types.ts`）的真实端点与字段。
> 设计目标：**反射映射到现有模型与页面、老站点零迁移、17 张 golden / 14 个单测 / 8 个联调用例零回归、新增源文件 ≤ 4 个**。

---

## Part A · 系统架构设计

### 1. 实现方案与关键决策

| 难点 | 决策 |
| --- | --- |
| 多后端共存且不另起 UI | 引入 `BackendAdapter` 抽象，统一输出既有 `Overview/UsageData/RequestMetrics/RequestEvent/Account/AiModel/LogEntry/...`；`PanelAdapter` 委托现有 `ApiClient`，`ManagerAdapter` 做 HTTP→模型的反射映射。`AppState` 仅把 `api` 字段类型改为 `BackendAdapter`，页面主体零重写 |
| 老站点零迁移 | `Site.mode`/`authType` 为新增可选字段，`Site.fromJson` 缺省 `workbuddy2api-panel` / `bearer`；凭据继续复用 `Site.apiKey` 与 KeyStore 键 `apikey_<site.id>`，`sites_json` 结构仅附加两字段；`ApiClient` 构造新增可选参数，旧调用签名不变 |
| 双鉴权与 dio Cookie | `ApiClient` 按 `authType` 生成 `Authorization: Bearer <token>` 或 `Cookie: wb_session=...`；`loginManager` 用独立 `Dio` POST `/api/login`，从 `Response.headers['set-cookie']`（`List<String>`）正则提取 `wb_session=([^;]+)`；dio 默认不持久化 Cookie，故每次请求显式带 `Cookie` 头，避免依赖 `cookie_jar` |
| 站点识别不受 401 干扰 | `ApiClient.detectMode` 先**无鉴权**调用 `/api/healthz`（`service == "workbuddy-manager"` → manager），再探测 `/panel/api/overview`（200 → panel），否则抛 `ApiException` 要求手动选择 |
| 能力边界可感知 | `BackendAdapter.supports(Capability)` + `UnsupportedException`；UI 只在不支持处替换内容区为 `UnsupportedPanel`，不进入刷新队列、不产生 404 横幅 |
| golden 零回归 | panel 单站点下**不新增任何可见元素**：模式胶囊标签仅在 manager 或存在多模式时显示；站点表单模式下拉仅在域名非空时显示；设置页「当前模式」行仅 manager 显示；`_seed()` 无需改动 |
| 原生小组件一致性 | `WbWorker` 按 `mode` 分支取数并归一化为**同一快照 JSON**（`pushSnapshot` 结构不变），`WbWidgetUpdater` / `maybeNotify` 逻辑不动 |

架构模式：Adapter（反射层）+ Repository/State（`AppState` 单 Provider）+ 原生桥（MethodChannel）。不引入新依赖包。

---

### 2. 文件清单

**新增源文件（仅 4 个）**

| 路径 | 职责 |
| --- | --- |
| `lib/core/adapter.dart` | `Capability`、`UnsupportedException`、`BackendAdapter`、`PanelAdapter` |
| `lib/core/manager_adapter.dart` | `ManagerAdapter` 及全部 HTTP→模型映射函数 |
| `lib/ui/widgets/unsupported_panel.dart` | `UnsupportedPanel`、`ModeBadge` |
| `test/manager_adapter_test.dart` | 模拟 JSON 覆盖 manager 映射与降级 |

**修改文件**

| 路径 | 改动摘要 |
| --- | --- |
| `lib/core/models.dart` | `SiteMode`、`Site.mode/authType`、`Account.filename` |
| `lib/core/api.dart` | `root`/`authType`/`authHeader`、`detectMode`、`loginManager`、`requestGet`/`requestPost` |
| `lib/core/store.dart` | `sites_json` 读写 `mode`/`authType`（凭据键不变） |
| `lib/state/app_state.dart` | `api: BackendAdapter?`、`buildAdapter`、`probeSite`、文案与 `syncNative` |
| `lib/services/widget_bridge.dart` | `configure` 增加 `mode`/`authType`/`token` |
| `lib/ui/pages/onboarding_page.dart` | 模式下拉、manager 双鉴权、`AuthPage` 文案 |
| `lib/ui/pages/shell_page.dart` | 模式标签、地球 URL、横幅文案 |
| `lib/ui/pages/settings_page.dart` | 当前模式行、网页版 URL、版本文案 |
| `lib/ui/pages/home_page.dart` | 隐藏 manager 不支持模块 |
| `lib/ui/pages/accounts_page.dart` | 写按钮按 `supports` 隐藏、账号标识 |
| `lib/ui/pages/logs_page.dart` | manager 频道切换 |
| `lib/ui/pages/providers_page.dart` | manager 空态 `UnsupportedPanel` |
| `lib/ui/pages/credits_page.dart` | manager 空态 `UnsupportedPanel` |
| `lib/ui/pages/layout_editor_page.dart` | 不支持模块灰显 |
| `android/app/src/main/kotlin/com/losfer/wb_panel/WbWidgets.kt` | `WbPrefs`/`WbWorker` 分支与快照归一化 |
| `test/models_test.dart` | 增补 `SiteMode`/`Site` 解析用例 |
| `test/api_live_test.dart` | 增加 manager 联调说明 |

---

### 3. 数据结构与接口（classDiagram）

```mermaid
classDiagram
    class SiteMode {
        <<enumeration>>
        panel
        manager
        +String value
        +String label
        +String webPath
        +fromValue(String? v) SiteMode
    }
    class Capability {
        <<enumeration>>
        providers
        packages
        creditLog
        capacity
        expiry
        accountNote
        accountPriority
        accountPause
        accountResume
        accountRevive
        accountDisable
        accountRemove
        logs
    }
    class UnsupportedException {
        +String capability
        +SiteMode mode
        +toString() String
    }
    class Site {
        +String id
        +String name
        +String baseUrl
        +String apiKey
        +String mode
        +String authType
        +SiteMode siteMode
        +bool isManager
        +toJson() Map
        +fromJson(Map) Site
    }
    class Account {
        +String uid
        +String? filename
        +String? nickname
        +String? note
        +double? credits
        +bool cooling
        +bool disabled
        +int inFlight
        +List~RateLimitedModel~ rateLimitedModels
        +fromJson(Map) Account
    }
    class BackendAdapter {
        <<interface>>
        +SiteMode mode
        +bool supports(Capability c)
        +overview() Future~Overview~
        +usage(preset, from, to) Future~UsageData~
        +requestMetrics() Future~RequestMetrics~
        +requestLogs(limit, from, to, outcome, model) Future~List~RequestEvent~~
        +models() Future~List~AiModel~~
        +version() Future~Map~
        +accountAction(uid, action) Future~void~
        +checkinAll() Future~void~
        +accountNote(uid, note) Future~void~
        +accountPriority(uid, priority) Future~void~
        +accountLiveness(uid) Future~dynamic~
        +providers() Future~ProvidersData~
        +providerAction(id, action, body) Future~dynamic~
        +providerBatch(ids, action) Future~dynamic~
        +packages() Future~PackagesData~
        +creditLog(limit, uid, source) Future~CreditLogData~
        +logs() Future~List~LogEntry~~
        +testConnection() Future~Overview~
    }
    class PanelAdapter {
        +ApiClient client
        +SiteMode mode
        +supports(Capability c) bool
    }
    class ManagerAdapter {
        +ApiClient client
        +String authType
        +SiteMode mode
        -Map~String,String~ _filenameByUid
        +supports(Capability c) bool
        -_mapOverview(accounts, summary, versions) Overview
        -_mapAccount(Map j) Account
        -_aggregateLocks(List~Account~) List~ModelLock~
        -_mapUsage(summary, series, byModel, byAccount, byKey, preset) UsageData
        -_mapRequestEvent(Map j) RequestEvent
        -_mapLogEntry(Map j, String ch) LogEntry
        -_rangeDays(RangePreset preset, from, to) int
        -_filenameOf(String uid) String
    }
    class ApiClient {
        +String baseUrl
        +String apiKey
        +String root
        +String authType
        +String authHeader
        +requestGet(path, query) Future~dynamic~
        +requestPost(path, data, receiveTimeout) Future~dynamic~
        +detectMode(baseUrl) Future~SiteMode~$
        +loginManager(baseUrl, username, password) Future~String~$
    }
    class AppState {
        +List~Site~ sites
        +Site? site
        +BackendAdapter? api
        +buildAdapter(Site s) BackendAdapter
        +probeSite(...) Future~SiteProbeResult~
        +refresh(silent) Future~void~
        +syncNative() Future~void~
        +debugInjected bool
        +debugUsageCache Map~String,UsageData~
    }
    class WidgetBridge {
        +configure(site, intervalMinutes, background, notify, notifyRate, notificationsGranted, mode, authType, token)$
        +pushSnapshot(site, overview, today, modelId, capacityTokens, usedTokens)$
    }

    SiteMode <.. Site : mode.value
    Site --> "1" AppState : current
    AppState --> "0..1" BackendAdapter : api
    BackendAdapter <|.. PanelAdapter
    BackendAdapter <|.. ManagerAdapter
    PanelAdapter --> ApiClient : delegate
    ManagerAdapter --> ApiClient : requestGet/Post
    BackendAdapter ..> UnsupportedException : throws
    AppState --> WidgetBridge : configure/pushSnapshot
    Site ..> Capability : gating via adapter.supports
```

---

### 4. 程序调用流程（sequenceDiagram）

```mermaid
sequenceDiagram
    autonumber
    actor U as 用户
    participant F as SiteFormPage
    participant S as AppState
    participant A as ApiClient
    participant P as PanelAdapter
    participant M as ManagerAdapter
    participant W as WidgetBridge
    participant K as WbWidgets.kt

    Note over U,K: 1) 新增站点（自动识别 + 双鉴权）
    U->>F: 输入域名 + 模式(自动/手动) + 凭据
    F->>S: probeSite(baseUrl, manualMode, credential, authType, user, pwd)
    alt manualMode == null
        S->>A: detectMode(baseUrl)
        A->>A: GET /api/healthz (无鉴权, service=="workbuddy-manager")
        A->>A: GET /panel/api/overview (回退探测)
        A-->>S: SiteMode
    end
    opt mode == manager 且 authType == cookie
        S->>A: loginManager(baseUrl, username, password)
        A->>A: POST /api/login → 解析 Set-Cookie 的 wb_session
        A-->>S: "wb_session=..." (写入 Site.apiKey)
    end
    S->>M: buildAdapter(Site) → ManagerAdapter(root='/api', authType, credential)
    S->>M: testConnection() → GET /api/stats/summary
    M-->>S: Overview (连通结果)
    S->>S: addSite / Store.saveSites (mode/authType 入 sites_json，凭据入 KeyStore)
    S->>W: syncNative() → configure(mode, authType, token)
    W->>K: MethodChannel configure

    Note over U,K: 2) 刷新数据（统一入口，无模式分叉）
    U->>S: refresh() / 下拉刷新
    par 并发 4 项
        S->>M: overview()
        M->>A: requestGet('accounts' / 'stats/summary' / 'system/versions')
        M-->>S: Overview (归一化 + modelLocks)
    and
        S->>M: usage(preset: today / d7)
        M->>A: requestGet(stats/summary, hourly|daily, by-model, by-account, by-key)
        M-->>S: UsageData
    and
        S->>M: requestMetrics()
        M->>A: requestGet('stats/summary' + 'logs?page=1&size=200')
        M-->>S: RequestMetrics
    and
        S->>M: models()
        M->>A: requestGet('models')
        M-->>S: List~AiModel~
    end
    S->>S: 更新缓存 / updatedAt / capacity
    S->>W: pushSnapshot(结构不变)
    W->>K: MethodChannel pushSnapshot

    Note over U,K: 3) 后台小组件刷新
    K->>K: WbWorker.doWork() 按 WbPrefs.mode 分支
    K->>K: manager: GET /api/stats/summary + /api/accounts + /api/stats/daily?days=1
    K->>K: 归一化为同一 snapshot JSON → updateAll / maybeNotify
```

---

### 5. 抽象层与 `ApiClient` 细化

#### 5.1 `SiteMode` 与 `Site`（`lib/core/models.dart`）

```dart
enum SiteMode {
  panel('workbuddy2api-panel'),
  manager('workbuddy-manager');
  const SiteMode(this.value);
  final String value;                 // 字符串值即上游仓库名
  String get label => value;          // 胶囊/设置页展示
  String get webPath => this == panel ? '/panel' : '';
  static SiteMode fromValue(String? v) =>
      v == manager.value ? manager : panel;  // 缺失/未知一律 panel（老数据零迁移）
}

class Site {
  final String id;
  String name, baseUrl, apiKey;       // apiKey 统一作「凭据」：api_key / wbt_ token / wb_session=...
  String mode;                        // SiteMode.value，默认 workbuddy2api-panel
  String authType;                    // 'bearer' | 'cookie'，默认 'bearer'
  SiteMode get siteMode => SiteMode.fromValue(mode);
  bool get isManager => siteMode == SiteMode.manager;
  // fromJson: mode: _s(j['mode']) ?? SiteMode.panel.value, authType: _s(j['authType']) ?? 'bearer'
  // toJson:   增加 'mode': mode, 'authType': authType（仍不含明文凭据）
}
```

`Account` 仅新增一个可选字段 `final String? filename;`（`fromJson` 取 `_s(j['file'])`，默认 `null`）；用于 manager 写操作主键，panel 恒为 `null`，对现有 14 个单测与 17 张 golden 无影响。

#### 5.2 `Store`（`lib/core/store.dart`）

`loadSites` / `saveSites` 已通过 `Site.fromJson` / `toJson` 自动携带 `mode`、`authType`；`_kKeyPrefix = 'apikey_'` 与 KeyStore 键保持不变 → **零迁移**。`saveSites` 仅删除 `apiKey`，`mode`/`authType` 随 `sites_json` 落盘。

#### 5.3 `ApiClient`（`lib/core/api.dart`）

```dart
class ApiClient {
  ApiClient({
    required String baseUrl,
    required String apiKey,
    String root = '/panel/api',       // 默认保持不变 → 老调用零影响
    String authType = 'bearer',       // 'bearer' | 'cookie'
  });
  String get _root => '$baseUrl$root';
  String get authHeader => authType == 'cookie'
      ? (apiKey.startsWith('wb_session=') ? apiKey : 'wb_session=$apiKey')
      : 'Bearer $apiKey';             // 供测试/原生桥对齐
  // BaseOptions.headers:
  //   if (apiKey.isNotEmpty) authType == 'cookie' ? 'Cookie': authHeader : 'Authorization': authHeader
  //   'Accept': 'application/json'
  // validateStatus: (s) => s != null && s < 500   （保留，401/403 由 _handle 抛 AuthException）

  Future<dynamic> requestGet(String path, {Map<String, dynamic>? query}) => _get(path, query: query);
  Future<dynamic> requestPost(String path, {Object? data, Duration? receiveTimeout}) =>
      _post(path, data: data, receiveTimeout: receiveTimeout);

  static Future<SiteMode> detectMode(String baseUrl) async { ... }
  static Future<String> loginManager(String baseUrl, String username, String password) async { ... }
}
```

- `detectMode` 使用**独立无鉴权 Dio**（`validateStatus: (s) => s != null && s < 500`）：
  1. `GET $normalized/api/healthz` → 200 且 `body['service'] == 'workbuddy-manager'` → `SiteMode.manager`；
  2. `GET $normalized/panel/api/overview` → `<400` 且 `body is Map` → `SiteMode.panel`；
  3. 否则 `throw ApiException('无法识别站点模式，请手动选择')`。
- `loginManager`：`POST $normalized/api/login`，`data: {'username', 'password'}`；dio 的 `res.headers['set-cookie']` 为 `List<String>`，逐条用 `RegExp(r'wb_session=([^;]+)')` 提取；未取到则 `throw AuthException('登录失败：未返回会话 Cookie')`；返回 `'wb_session=<token>'` 存入 `Site.apiKey`（密码不落盘）。
- **Cookie 注意**：dio 默认无 CookieJar，不会自动保存/附送 `Set-Cookie`；因此登录成功后由 `authType='cookie'` 的 `BaseOptions.headers['Cookie']` 显式携带，避免 `cookie_jar` 新依赖与跨域串号。
- `requestPost` 的 `receiveTimeout` 用于 `checkin-all`（后端串行签到，可能超过默认 25s，调用时传 `Duration(minutes: 5)`）。

#### 5.4 `BackendAdapter` / `PanelAdapter`（`lib/core/adapter.dart`）

```dart
enum Capability { providers, packages, creditLog, capacity, expiry,
  accountNote, accountPriority, accountPause, accountResume,
  accountRevive, accountDisable, accountRemove, logs }

class UnsupportedException implements Exception {
  final String capability; final SiteMode mode;
  const UnsupportedException(this.capability, this.mode);
  @override String toString() => '当前模式（${mode.value}）不支持 $capability';
}

abstract class BackendAdapter {
  SiteMode get mode;
  bool supports(Capability c);
  // 与 ApiClient 完全同名的 18 个方法，签名见 classDiagram
}

class PanelAdapter implements BackendAdapter {
  PanelAdapter(this.client);
  final ApiClient client;
  SiteMode get mode => SiteMode.panel;
  bool supports(Capability c) => true;
  // 18 个方法逐行 delegate 到 client
}
```

---

### 6. `ManagerAdapter` 反射映射清单（可落地）

构造：`ManagerAdapter({required String baseUrl, required String credential, String authType = 'bearer'}) : _client = ApiClient(baseUrl: baseUrl, apiKey: credential, root: '/api', authType: authType);`

`mode => SiteMode.manager`；`supports(Capability c) => c == Capability.logs`（即仅「日志页」以替代频道可用，其余全部 `false`）；单单位常量 `static const creditUnit = 'workbuddy:credits'`。

#### 6.1 端点与映射函数签名

| 方法 | HTTP 端点 | 请求参数 | 映射函数签名 |
| --- | --- | --- | --- |
| `overview()` | `GET /api/accounts` + `GET /api/stats/summary` + `GET /api/system/versions`（并行） | 无 | `_mapOverview(Map accounts, Map summary, Map versions) → Overview` |
| `usage(preset, from, to)` | `GET /api/stats/summary` + `GET /api/stats/hourly?day=YYYY-MM-DD`（`today`）或 `GET /api/stats/daily?days=N` + `GET /api/stats/by-model?days=N` + `GET /api/stats/by-account?days=N` + `GET /api/stats/by-key?days=N`（5 路并行） | `days = _rangeDays(preset, from, to)`；`hourly` 的 `day = 今天 YYYY-MM-DD` | `_mapUsage(Map summary, List series, List byModel, Map byAccount, List byKey, RangePreset preset) → UsageData` |
| `requestMetrics()` | `GET /api/stats/summary` + `GET /api/logs?page=1&size=200` | 无 | `_mapRequestMetrics(Map summary, Map logsResp) → RequestMetrics` |
| `requestLogs(limit, from, to, outcome, model)` | `GET /api/logs` | `page=1`, `size=min(limit,200)`, `status`（`outcome=='success'→'ok'`, `'error'→'error'`）, `model`（可选）；`from/to/outcome` 其余条件客户端过滤 | `_mapRequestEvent(Map j) → RequestEvent` |
| `models()` | `GET /api/models` | 无 | `_mapAiModel(Map j) → AiModel`（`data['models']` 逐条，缺字段留空） |
| `version()` | `GET /api/system/versions` | 无 | `{'version': versions['manager'] ?? ''}` |
| `checkinAll()` | `POST /api/accounts/checkin-all` | `{}`，`receiveTimeout: Duration(minutes: 5)` | 无返回 |
| `accountAction(uid, action)` | `'checkin'` → `POST /api/accounts/{filename}/checkin`；`'balance'` → `GET /api/accounts/{filename}/credits?force=true`；其它 → `UnsupportedException` | `_filenameOf(uid)`：从 `overview()` 填充的 `_filenameByUid[uid]` 取，缺失则回退 `uid` | 无返回 |
| `accountLiveness(uid)` | `POST /api/accounts/{filename}/test` | `{}` | 包装为 `{'result': {'ok': ok, 'error': message, 'status': ok?200:0, 'duration_ms': 0}}`，复用 `AppState.accountLiveness` 现有解析 |
| `logs()` | `GET /api/task-logs?limit=200` + `GET /api/checkin-logs?limit=200` | 无 | `_mapLogEntry(Map j, String ch) → LogEntry`，按 `ts` 倒序合并 |
| `testConnection()` | `GET /api/stats/summary` | 无 | 返回 `Overview(account数从 /api/accounts 或空)`，供表单显示已连接 |
| `providers / providerAction / providerBatch / packages / creditLog / accountNote / accountPriority` | — | — | 直接 `throw UnsupportedException(方法名, SiteMode.manager)` |

#### 6.2 字段映射细表

**`_mapAccount(Map j) → Account`**（字段已对照 `server/services/wb2api.py:merge_pool_status` 与 `web/lib/types.ts:Account`）

| Account 字段 | manager 字段 | 备注 |
| --- | --- | --- |
| `uid` | `uid` | 展示主键（沿用） |
| `filename` | `file` | **写操作主键**，由 `overview()` 缓存进 `_filenameByUid` |
| `nickname` / `note` | `nickname` / `note` | `note` 随 `/api/accounts` 返回 |
| `credits` | `credits` | `null` 表示未同步 |
| `cooling` / `coolRemainingSec` | `cooling` / `cool_remaining_sec` | |
| `disabled` | `disabled \|\| manual_disabled \|\| disabled_by_panel` | 三者任一为真即禁用 |
| `disabledReason` | `disabled_reason` ?? `manual_reason` | |
| `inFlight` / `successCount` / `errTotal` / `consecutiveFails` | `in_flight` / `success_count` / `err_total` / `consecutive_fails` | 缺省 0 |
| `lastSuccess` / `lastErr` | `last_success` / `last_err` | |
| `enterprise` | `enterprise_id` 非空 | bool |
| `checkinDone` | `checkin_today` 为 num 且 > 0 | epoch 秒 |
| `realm` | `realm` | `cn` / `global` |
| `rateLimitedModels` | `rate_limited_models[]` | `model`←`model`；`until`←`reset_at ?? until`；`kind='rate_limit'`；`reason`←`reason` |
| `paused` / `creditsExpiring` / `modelCosts` | — | 用 `Account` 默认值（`false` / `null` / `[]`） |

**`_mapOverview(...) → Overview`**：`total`←`accounts.total`（缺省 `accounts.length`）；`accounts` 逐条 `_mapAccount`；`healthy` = `status=='healthy'` 计数；`cooling` = `status=='cooling'` 计数；`disabled` = `disabled` 计数；`paused` = `paused` 计数（manager 恒 0）；`inFlightFull` = Σ `in_flight`；`version`←`versions['manager']`；`modelLocks` = `_aggregateLocks(accounts)`：
- 按 `rateLimitedModels[].model` 分组，`locked` = 含该模型的账号数，`total` = 账号总数，`servable` = `total - locked`，`state` = `locked >= total ? 'locked' : 'partial'`，`unlockAt` = 组内最早 `until`。无需改首页 `locks` 卡片。

**`_rangeDays(RangePreset p, DateTime? from, DateTime? to) → int`**（含 `custom`）：

| preset | days | series 来源 |
| --- | --- | --- |
| `today` | 1 | `/api/stats/hourly?day=今天`（24 桶，t = `YYYY-MM-DDTHH`） |
| `h24` | 1 | `/api/stats/daily?days=1` |
| `d3` / `d7` / `d30` | 3 / 7 / 30 | `/api/stats/daily?days=N`（t = `day`） |
| `all` | 3650 | `/api/stats/daily?days=3650` |
| `custom` | `to.difference(from).inDays + 1`，clamp `[1,3650]` | `/api/stats/daily?days=N` |

**`_mapUsage(...) → UsageData`**：
- `UsageTotals` 时间窗按 `RangePreset` 从 summary 选字段：`today` → `today_requests / today_tokens / today_credit`；`d7` → `week_*`；其余 → `total_*`。`promptTokens`/`completionTokens` 与 `errors` = 对 `series` 求和（`series` 元素含 `prompt_tokens`、`completion_tokens`、`failed`）；`errors` 回退 `failures.today_4xx + today_5xx`（`d7` 用 `week_*`）。
- `UsagePoint`：`t`←`day` 或 `'${day}T${hour.padLeft(2,'0')}'`，`requests`←`requests`，`totalTokens`←`prompt_tokens + completion_tokens`，`errors`←`failed`。`buckets = series.length`。
- `UsageRow`（`byModel`）：`key`←`name`，`requests`、`totalTokens = prompt+completion`、`credits`←`credit`；`creditUnits` = `[CreditUsage(key: name, unit: creditUnit, credits: credit, requests, creditSamples: requests, creditTokens: totalTokens)]`（`credit > 0` 时）。
- `UsageRow`（`byAccount`）：`/api/stats/by-account` 返回 `{items, total, truncated}` 的「日期 × 账号」行，按 `account`（或 `uid8`）聚合 `{requests, tokens, credit, nickname}` → `key = account`, `extra = nickname`；`creditByAccount` = 每账号一条 `CreditUsage(key: account, unit: creditUnit, nickname, credits, requests, creditSamples: requests, creditTokens: tokens)`。
- `UsageRow`（`byKey`）：`key`←`name`，其余同 `byModel`；`creditByModel` = `byModel` 中 `credit > 0` 的 `CreditUsage`。
- `totals.creditUnits` = `[CreditUsage(key: creditUnit, unit: creditUnit, credits: windowCredit, requests: windowRequests, creditSamples: windowRequests, creditTokens: windowTokens)]`（`windowCredit > 0` 时；否则空数组，避免误导性 0 积分）。`UsagePage` 现有「消耗积分 / 每百万 token」卡片无需修改即按单单位展示。

**`_mapRequestMetrics(Map summary, Map logsResp) → RequestMetrics`**：`completed = today_requests`；`f = failures.today_4xx + today_5xx`；`failed = f`；`succeeded = max(0, completed - f)`；`successRate = completed == 0 ? 0 : succeeded * 100 / completed`；`inFlight = 0`；`avgDurationMs = 0`；`recent = logsResp['items'].map(_mapRequestEvent)`。

**`_mapRequestEvent(Map j) → RequestEvent`**：`time`←`ts`；`requestId = 'log_${j['id']}'`；`account`←`account`；`model`←`model ?? mapped_model`；`status`←`status`；`ok = 200 <= status < 300`；`outcome = ok ? 'success' : 'http_error'`；`durationMs`←`latency_ms`；`ttfbMs`←`first_token_ms`；`promptTokens`/`completionTokens`/`cacheHitTokens`/`cacheMissTokens`/`credit` 同名直映；`creditKnown = j['credit'] != null`、`creditUnit = creditUnit`；`clientIp`←`ip`；`userAgent`←`ua`；`apiKey`←`key_name`；`error`←`error`；`target`←`realm`。

**`_mapLogEntry(Map j, String ch) → LogEntry`**：
- `task-logs` → `ch='task'`，`text = '[${kind}] ${nickname ?? uid} ${message_cn ?? message}'`；
- `checkin-logs` → `ch='checkin'`，`text = '[签到] ${nickname ?? uid} ${message}'`；`ts`←`ts`。

**`_mapAiModel(Map j) → AiModel`**：`id`←`id`、`name`←`name`、`vendor`←`vendor`、`credits`←`credits?.toString()`、`contextLength`←`context_length`、`maxOutputTokens`←`max_output_tokens`、`supportsTools`←`supports_tool_call`、`supportsImages`←`supports_images`、`supportsReasoning`←`supports_reasoning`、`target`←`target`；缺字段留空，UI 显示「—」。

---

### 7. 状态层 `AppState` 最小改动

1. `ApiClient? api` → `BackendAdapter? api`；新增工厂：
   ```dart
   BackendAdapter buildAdapter(Site s) => s.siteMode == SiteMode.manager
       ? ManagerAdapter(baseUrl: s.baseUrl, credential: s.apiKey, authType: s.authType)
       : PanelAdapter(ApiClient(baseUrl: s.baseUrl, apiKey: s.apiKey));
   ```
   `bootstrap` / `switchSite` / `updateSite` / `deleteSite` 中 4 处 `ApiClient(...)` 统一替换为 `buildAdapter(...)`。
2. `refresh()` 的 `Future.wait([overview, usage(today), usage(d7), requestMetrics])` **完全不变**；仅 `on AuthException` 文案按模式区分：manager cookie 模式 `'会话过期，请重新登录'`，其余 `'密钥无效，请重新配置'`。`debugInjected`、`debugUsageCache`、`debugPackages`、`debugCreditLog`、`debugLogs` 注入点**全部保留不动**，保证截图/单测零回归。
3. `probeSite({required String baseUrl, String? manualMode, required String credential, required String authType, String username = '', String password = ''}) → Future<SiteProbeResult>`（`SiteProbeResult` 可定义在 `app_state.dart` 或 `adapter.dart`）：自动识别 → 必要时 `loginManager` → `buildAdapter(...).testConnection()` → 返回 `{mode, overview, credential, authType}`。保留旧 `testSite(baseUrl, key)` 委托 `PanelAdapter`，兼容潜在调用。
4. `syncNative()` 调 `WidgetBridge.configure` 时附加 `mode: s.mode, authType: s.authType, token: s.apiKey`；`pushSnapshot` 调用与 payload **不变**。

---

### 8. UI 层改动清单（仅改逻辑与入口，不动主体布局）

| 文件 | 具体改动点 | golden 影响 |
| --- | --- | --- |
| `lib/ui/widgets/unsupported_panel.dart`（新增） | `UnsupportedPanel(icon, title, description, action?)`：文案点明「当前模式：`workbuddy-manager`」「上游未提供对应接口」+ 跳转按钮；`ModeBadge(mode)` 小标签 | 无 |
| `onboarding_page.dart` | 模式下拉（自动识别/panel/manager）**仅在 `_url.text.trim().isNotEmpty` 时渲染**；manager 鉴权分段控件（Bearer `wbt_` / 用户名密码，后者调 `probeSite` 换 Cookie）；`_submit` 改调 `probeSite` 并回写 `site.mode`/`site.authType`；`_AuthRepair` 文案按 `site.isManager` 区分「会话过期/密钥失效」 | 06_onboarding 空 URL → 无新增元素，零回归 |
| `shell_page.dart` | `_SitePill` 增加 `mode` 参数，仅在 `site.isManager \|\| state.sites.map((s)=>s.mode).toSet().length > 1` 时附 `ModeBadge`；地球按钮 URL 改为 `'${site.baseUrl}${site.siteMode.webPath}'`；`_AuthBanner` 文案按模式切换；`_SiteSwitcherSheet` 列表项在 manager/多模式时附模式标签 | _seed 单 panel 站点 → 01/02/03/04/05/09/15/16/17 零回归 |
| `settings_page.dart` | 「多站管理」下方仅 manager 时插入「当前模式」行（`workbuddy-manager` + 切换入口）；「网页版面板」URL 用 `webPath`；「服务端版本」subtitle 在 manager 时显示 `workbuddy-manager v...`（panel 保持原字符串） | 05_settings panel 零回归 |
| `home_page.dart` | `_SectionView` 在 `state.api?.supports(Capability.capacity) == false` 时跳过 `capacity`、`expiry`；`locks` 由 `ManagerAdapter.overview().modelLocks` 反射提供，卡片不改 | 17 张全零回归（panel 全支持） |
| `accounts_page.dart` | `_AccountSheet` 写操作按钮按 `state.api?.supports(...)` 显隐：manager 仅保留 `checkin`（`accountAction('checkin')`）与 `balance`（`GET /credits`），以及 `accountLiveness`（`/test`）；隐藏 `pause/resume/revive/disable/remove/备注/优先级` 并在底部提示「当前模式不支持该操作」；账号标识 manager 优先显示 `a.filename ?? a.uid` | 04_accounts、14_account_sheet panel 零回归 |
| `logs_page.dart` | `_LogChannel` 筛选 chip 在 manager 模式将 `sys` 替换为 `checkin`（`all/task/checkin`），过滤逻辑用 `e.ch == 'checkin'` | 13_logs panel 零回归 |
| `providers_page.dart` / `credits_page.dart` | 顶部判断 `supports(Capability.providers / packages)` 为 false 时直接渲染 `UnsupportedPanel`（分别含「查看账号池」跳转与「账号积分余额概览」说明），不触发对应请求 | 10/11/12 panel 零回归 |
| `layout_editor_page.dart` | 遍历 `state.homeOrder` 时对 `!supports` 的 `HomeSection.capacity/expiry` 灰显并附「当前模式不支持」，禁止勾选显示 | panel 零回归 |

---

### 9. 原生层（`WbWidgets.kt`）

- `WbPrefs.saveConfig` 增加 `mode: String = "workbuddy2api-panel"`、`authType: String = "bearer"`、`token: String = ""` 三个参数并落 `wb_config`；新增 `mode()` / `authType()` / `token()` getter（老配置缺省 panel/bearer）。**安全说明**：当前与既有 `key` 同为普通 SP，建议后续升级 `EncryptedSharedPreferences`（见 Open Questions Q6）。
- `WidgetBridge.configure` 在原有 map 上追加 `'mode': s.mode, 'authType': s.authType, 'token': s.apiKey`，保留 `'key': s.apiKey` 以兼容旧原生包。
- `WbWorker.httpGet(url, authType, token)` 鉴权按 `authType` 分支：`bearer` → `Authorization: Bearer $token`；`cookie` → `Cookie: ${token 若无以 wb_session= 开头则补全}`。
- `WbWorker.doWork()` 按 `WbPrefs.mode(context)` 分支：
  - `panel`：沿用 `/panel/api/overview` + `/panel/api/usage?from=$midnight` → `buildSnapshot(...)`；
  - `manager`：`GET /api/stats/summary`、`GET /api/accounts`、`GET /api/stats/daily?days=1`（或 `hourly?day=今天`）、`GET /api/system/versions`（best-effort）→ `buildManagerSnapshot(...)`，**输出键集与 `buildSnapshot` 完全一致**：
    `total`=accounts.length（或 `total`）、`healthy`/`cooling`/`disabled`/`paused` 按 `Account.status` 映射（`paused=0`）、`in_flight`=Σ`in_flight`、`today_tokens`=`today_tokens`、`today_requests`=`today_requests`、`today_errors`=`failures.today_4xx + today_5xx`、`success_rate`=`(requests-errors)/requests*100`、`version`=`versions.manager`、`model=""`、`capacity=0.0`、`used=today_tokens`、`updated_at` 同格式。
- `WbWidgetUpdater.updateOverview` / `updateUsage` / `maybeNotify` **不改**；仅 `updateCapacity` 在 `WbPrefs.mode == "workbuddy-manager" && capacity <= 0` 时副标题显示「该模式不支持可用量估算」，保留今日已用数据。

---

### 10. 测试策略

- **新增 `test/manager_adapter_test.dart`**：构造 `ApiClient` 的 mock 注入或本地 `HttpServer`（推荐 `HttpServer.bind(InternetAddress.loopbackIPv4, 0)`，零第三方依赖）返回真实形状的 manager JSON，覆盖：
  - `overview()`：状态计数、`disabled` 三字段合并、`inFlightFull`、`modelLocks` 聚合、`filename` 缓存；
  - `usage()`：`today` 走 `hourly`、`d7` 走 `daily?days=7`、summary 时间窗选择、`by-account` 聚合、`creditUnits` 单单位；
  - `requestMetrics()` / `requestLogs()` / `models()` / `version()` / `logs()`；
  - `ApiClient.detectMode`（healthz 命中 manager / overview 命中 panel / 双失配报错）与 `loginManager`（Set-Cookie 解析、缺失 Cookie 抛 AuthException）；
  - `UnsupportedException`：providers/packages/creditLog/accountNote/accountPriority 等降级。
- **`test/models_test.dart` 增补**：`Site.fromJson({})` → `mode == 'workbuddy2api-panel'`、`authType == 'bearer'`；`Site.fromJson({'mode': 'workbuddy-manager'})` → `siteMode == SiteMode.manager`、`isManager`；`Account.fromJson({'file':'workbuddy-x.json'})` → `filename`。
- **零回归保障**：`flutter test test/screenshots_test.dart`（17 张 golden）、`flutter test test/models_test.dart`（14+ 单测）、`flutter test test/manager_adapter_test.dart` 全部通过；`test/api_live_test.dart` 保留 8 个 panel 用例，并在文件头与 `setUpAll` 增加 manager 联调说明（`WB_TEST_MODE=manager` + `WB_TEST_TOKEN`/`WB_TEST_USER`+`WB_TEST_PASSWORD` 时用 `ManagerAdapter` 验证 `/api/stats/summary` 与 `/api/accounts`），默认仍跳过。

---

### 11. Anything UNCLEAR（假设与待确认）

1. **积分口径（PRD Q1）**：`ManagerAdapter` 将 manager `credit` 统一映射到单单位 `workbuddy:credits`，与现有 `UsagePage` 兼容；若上游 credit 与 panel 不同量纲，后续只需改 `creditUnit` 常量。
2. **`all` 上限（PRD Q4）**：`by-*` 的 `days` 钳制 `[1, 3650]`（与 `/api/logs` `days` 上限一致）；若后端另有上限，调整 `_rangeDays` 即可。
3. **会话生命周期（PRD Q3）**：仅持久化 `wb_session` Cookie，不落盘用户名密码；过期由 401 → `AuthException` 引导重新登录。
4. **原生凭据安全（PRD Q6）**：`WbPrefs` 现为明文 SP，与既有 `key` 同等信任级别；建议后续 P2 升级 `EncryptedSharedPreferences`。
5. **写操作权限（PRD Q2）**：`wbt_` Token 的 scope 不在连接测试时强校验，调用写接口失败时由后端错误直接透出。
6. **账号主键（PRD Q8）**：展示与缓存仍用 `uid`，写操作通过 `_filenameByUid` 用 `file`；若 `uid` 缺失则回退 `file`。

---

## Part B · 任务分解

### 12. Required Packages

无需新增第三方包（沿用 `dio ^5.7.0`、`provider ^6.1.2`、`flutter_secure_storage ^9.2.2` 等现有依赖）。

### 13. 任务列表（按顺序，≤5 个任务）

| ID | 任务名 | 涉及文件 | 依赖 | 优先级 | 验收点 |
| --- | --- | --- | --- | --- | --- |
| **T01** | 模式契约与传输底座 | `lib/core/models.dart`、`lib/core/store.dart`、`lib/core/api.dart`、`lib/core/adapter.dart` | — | P0 | ① `SiteMode` 两值=仓库名，`Site.fromJson({})` 缺省 panel；② `Account.filename` 可选；③ `ApiClient` 旧调用不变且支持 `root/authType/authHeader/detectMode/loginManager/requestGet/requestPost`；④ `BackendAdapter`/`PanelAdapter` 18 方法齐备；⑤ 现有 14 个模型单测通过 |
| **T02** | 反射映射与单元测试 | `lib/core/manager_adapter.dart`、`test/manager_adapter_test.dart`、`test/models_test.dart`、`test/api_live_test.dart` | T01 | P0 | ① `ManagerAdapter` 18 方法全部落地、不支持方法抛 `UnsupportedException`；② 模拟 JSON 覆盖 overview/usage/requestLogs/models/logs/双鉴权探测；③ `models_test.dart` 增补 SiteMode/Site/Account.filename；④ `api_live_test.dart` 增加 manager 联调说明；⑤ 新单测与旧 14 单测全绿 |
| **T03** | 状态层与原生桥 | `lib/state/app_state.dart`、`lib/services/widget_bridge.dart`、`android/app/src/main/kotlin/com/losfer/wb_panel/WbWidgets.kt` | T01, T02 | P0 | ① `api` 为 `BackendAdapter`，4 处构建改 `buildAdapter`；② `probeSite` 支持自动识别与双鉴权；③ `debugInjected`/`debugUsageCache` 等注入点不变；④ `configure` 下发 mode/authType/token；⑤ `WbWorker` 双模式取数、归一化快照键集不变 |
| **T04** | 站点表单与导航降级 | `lib/ui/widgets/unsupported_panel.dart`、`lib/ui/pages/onboarding_page.dart`、`lib/ui/pages/shell_page.dart`、`lib/ui/pages/settings_page.dart` | T03 | P0 | ① 模式下拉仅在域名非空时出现，manager 双鉴权可用；② 胶囊模式标签/地球 URL/横幅文案；③ `UnsupportedPanel` 与 `ModeBadge`；④ 17 张 golden 零回归 |
| **T05** | 页面能力开关与降级视图 | `lib/ui/pages/home_page.dart`、`lib/ui/pages/accounts_page.dart`、`lib/ui/pages/logs_page.dart`、`lib/ui/pages/providers_page.dart`、`lib/ui/pages/credits_page.dart`、`lib/ui/pages/layout_editor_page.dart` | T03, T04 | P0/P1 | ① 首页隐藏 capacity/expiry、`locks` 反射聚合；② 账号页写按钮按 `supports` 显隐；③ 日志页 task/checkin 频道；④ 平台账号/积分页 `UnsupportedPanel` 且无 404 请求；⑤ 17 张 golden 与 8 个联调用例零回归 |

**可批量一起写的文件组**：
- T01 的 4 个文件（契约 + 传输 + 适配器接口）一次连续写完；
- T02 的 `manager_adapter.dart` 与 `manager_adapter_test.dart` 对照映射表成对写；
- T05 的 6 个页面改动共享同一个 `state.api?.supports(Capability.x)` 模板，可批量套用。

### 14. Shared Knowledge（给 Engineer 的横切约定）

- `Site.mode` 存仓库名字符串（`workbuddy2api-panel` / `workbuddy-manager`）；缺省即 `workbuddy2api-panel`。
- `Site.apiKey` 统一作凭据字段：panel `api_key` / manager `wbt_...` / manager `wb_session=...`；持久化键 `apikey_<site.id>` 不变，明文凭据永不进 `sites_json`。
- `Site.authType` 仅 `'bearer' | 'cookie'`；manager Cookie 模式 `Authorization` 不发送，改发 `Cookie: wb_session=...`。
- 所有 unsupported 能力通过 `BackendAdapter.supports(Capability)` 判定，UI 不直接 `switch (site.mode)` 分叉渲染（仅文案与能力判定用 mode）。
- panel 模式（`_seed()` 单站点）下不得新增任何可见 UI 元素，以保证 17 张 golden 零回归。
- `ManagerAdapter` 所有请求经 `ApiClient.requestGet/requestPost`，复用其 401→`AuthException`、超时与错误文案；`checkin-all` 使用 5 分钟 `receiveTimeout`。
- `WidgetBridge.pushSnapshot` 的 JSON 键集是原生层契约，任何模式都不得增删键；模式差异只在 `WbWorker` 取数侧吸收。

### 15. 任务依赖图

```mermaid
graph LR
    T01[T01 模式契约与传输底座] --> T02[T02 反射映射与单元测试]
    T01 --> T03[T03 状态层与原生桥]
    T02 --> T03
    T03 --> T04[T04 站点表单与导航降级]
    T03 --> T05[T05 页面能力开关与降级视图]
    T04 --> T05
```
