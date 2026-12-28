import 'package:flutter/material.dart';

import '../core/adapter.dart';
import '../core/api.dart';
import '../core/manager_adapter.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../services/widget_bridge.dart';
import 'capacity.dart';

/// 站点探测结果：识别出的模式、连通概览与最终凭据。
class SiteProbeResult {
  final SiteMode mode;
  final Overview overview;
  final String credential;
  final String authType;

  const SiteProbeResult({
    required this.mode,
    required this.overview,
    required this.credential,
    required this.authType,
  });
}

/// 全局应用状态：站点、数据缓存、首页布局与偏好。
class AppState extends ChangeNotifier {
  // ---- 站点 ----
  List<Site> sites = [];
  Site? site;
  BackendAdapter? api;

  // ---- 数据 ----
  Overview overview = Overview.empty;
  UsageData todayUsage = UsageData.empty;
  UsageData weekUsage = UsageData.empty;
  RequestMetrics metrics = RequestMetrics.empty;
  RealtimeStats realtime = RealtimeStats.empty;
  List<AiModel> models = [];
  List<RequestEvent> requestLogs = [];
  ProvidersData providersData = ProvidersData.empty;
  bool providersLoaded = false;

  bool booted = false;
  bool refreshing = false;
  bool authFailed = false;
  String? error;
  DateTime? updatedAt;

  final Map<String, UsageData> _usageCache = {};

  /// 仅测试 / 截图使用：按区间直接注入数据，避免真实网络请求。
  final Map<String, UsageData> debugUsageCache = {};
  bool debugInjected = false;
  PackagesData? debugPackages;
  CreditLogData? debugCreditLog;
  List<LogEntry>? debugLogs;

  // ---- 偏好 ----
  List<HomeSection> homeOrder = HomeSection.values;
  Set<HomeSection> hiddenSections = {};
  ThemeMode themeMode = ThemeMode.system;
  int widgetInterval = 30;
  bool backgroundEnabled = true;
  bool notifyEnabled = true;
  int notifyRate = 80;
  bool autoUpdate = true;
  bool notificationsGranted = false;
  String capacityModel = '';

  int requestLimit = 200;

  bool get hasSite => site != null;
  bool get hasData => updatedAt != null;
  bool get isTodayFresh {
    final t = updatedAt;
    if (t == null) return false;
    final now = DateTime.now();
    return t.year == now.year && t.month == now.month && t.day == now.day;
  }

  List<HomeSection> get visibleSections =>
      homeOrder.where((s) => !hiddenSections.contains(s)).toList();

  CapacityEstimate get capacity {
    // manager 无 model_costs，统一按今日平均积分单价估算。
    if (site?.isManager == true) {
      return CapacityEstimate.fromDailyAverage(
        overview: overview,
        today: todayUsage,
      );
    }
    final id = capacityModel.isNotEmpty
        ? capacityModel
        : CapacityEstimate.pickDefaultModel(
            todayUsage,
            overview,
            models.map((m) => m.bareId).toList(),
          );
    if (id.isEmpty) {
      return const CapacityEstimate(modelId: '');
    }
    return CapacityEstimate.compute(
      overview: overview,
      today: todayUsage,
      modelId: id,
    );
  }

  Future<void> bootstrap() async {
    await Store.init();
    sites = Store.loadSites();
    await Store.loadKeys(sites);
    homeOrder = Store.homeOrder();
    hiddenSections = Store.homeHidden();
    themeMode = Store.themeMode();
    widgetInterval = Store.widgetInterval();
    backgroundEnabled = Store.backgroundEnabled();
    notifyEnabled = Store.notifyEnabled();
    notifyRate = Store.notifyRate();
    autoUpdate = Store.autoUpdate();
    capacityModel = Store.capacityModel() ?? '';
    notificationsGranted = await WidgetBridge.hasNotificationPermission();

    final currentId = Store.currentSiteId();
    if (sites.isNotEmpty) {
      site = sites.firstWhere(
        (s) => s.id == currentId,
        orElse: () => sites.first,
      );
      api = buildAdapter(site!);
    }
    booted = true;
    notifyListeners();

    if (site != null) {
      await refresh(silent: true);
      await syncNative();
    }
  }

  // ---------- 站点管理 ----------

  /// 按站点模式构造适配器，4 处构建点统一入口。
  BackendAdapter buildAdapter(Site s) => s.isManager
      ? ManagerAdapter(baseUrl: s.baseUrl, credential: s.apiKey, authType: s.authType)
      : PanelAdapter(ApiClient(baseUrl: s.baseUrl, apiKey: s.apiKey));

  /// 自动识别模式 → 必要时用户名密码换取 Cookie → 连通性校验。
  Future<SiteProbeResult> probeSite({
    required String baseUrl,
    String? manualMode,
    required String credential,
    required String authType,
    String username = '',
    String password = '',
  }) async {
    final normalized = normalizeBaseUrl(baseUrl);
    final mode = manualMode != null && manualMode.isNotEmpty
        ? SiteMode.fromValue(manualMode)
        : await ApiClient.detectMode(normalized);
    var resolvedAuthType = authType;
    var resolvedCredential = credential.trim();
    if (mode == SiteMode.manager) {
      if (resolvedAuthType == 'cookie' && resolvedCredential.isEmpty) {
        resolvedCredential = await ApiClient.loginManager(
          normalized,
          username,
          password,
        );
      }
      if (resolvedCredential.isEmpty) {
        throw AuthException('请填写访问令牌或用户名密码');
      }
    } else {
      resolvedAuthType = 'bearer';
    }
    final candidate = Site(
      id: '__probe__',
      name: '',
      baseUrl: normalized,
      apiKey: resolvedCredential,
      mode: mode.value,
      authType: resolvedAuthType,
    );
    final overview = await buildAdapter(candidate).testConnection();
    return SiteProbeResult(
      mode: mode,
      overview: overview,
      credential: resolvedCredential,
      authType: resolvedAuthType,
    );
  }

  /// 兼容旧调用：固定按 panel 模式校验。
  Future<Overview> testSite(String baseUrl, String key) =>
      PanelAdapter(ApiClient(baseUrl: baseUrl, apiKey: key)).testConnection();

  Future<void> addSite(Site newSite, {bool makeCurrent = true}) async {
    sites.add(newSite);
    await Store.saveSites(sites);
    if (makeCurrent || site == null) {
      await switchSite(newSite.id);
    } else {
      notifyListeners();
    }
  }

  Future<void> updateSite(Site updated) async {
    final idx = sites.indexWhere((s) => s.id == updated.id);
    if (idx < 0) return;
    sites[idx] = updated;
    await Store.saveSites(sites);
    if (site?.id == updated.id) {
      site = updated;
      api = buildAdapter(updated);
      await refresh();
      await syncNative();
    }
    notifyListeners();
  }

  Future<void> deleteSite(String id) async {
    sites.removeWhere((s) => s.id == id);
    await Store.saveSites(sites);
    if (site?.id == id) {
      site = sites.isEmpty ? null : sites.first;
      api = site == null ? null : buildAdapter(site!);
      await Store.setCurrentSite(site?.id ?? '');
      _resetData();
      if (site != null) await refresh();
    }
    notifyListeners();
  }

  Future<void> switchSite(String id) async {
    final target = sites.where((s) => s.id == id).firstOrNull;
    if (target == null) return;
    site = target;
    api = buildAdapter(target);
    await Store.setCurrentSite(id);
    _resetData();
    notifyListeners();
    await refresh();
    await syncNative();
  }

  void _resetData() {
    overview = Overview.empty;
    todayUsage = UsageData.empty;
    weekUsage = UsageData.empty;
    metrics = RequestMetrics.empty;
    realtime = RealtimeStats.empty;
    requestLogs = [];
    models = [];
    providersData = ProvidersData.empty;
    providersLoaded = false;
    updatedAt = null;
    authFailed = false;
    error = null;
    _usageCache.clear();
  }

  // ---------- 数据刷新 ----------

  Future<void> refresh({bool silent = false}) async {
    final client = api;
    if (client == null || refreshing) return;
    refreshing = true;
    if (!silent) notifyListeners();
    try {
      final results = await Future.wait([
        client.overview(),
        client.usage(preset: RangePreset.today),
        client.usage(preset: RangePreset.d7),
        client.requestMetrics(),
      ]);
      overview = results[0] as Overview;
      todayUsage = results[1] as UsageData;
      weekUsage = results[2] as UsageData;
      metrics = results[3] as RequestMetrics;
      _usageCache[RangePreset.today.name] = todayUsage;
      _usageCache[RangePreset.d7.name] = weekUsage;
      updatedAt = DateTime.now();
      authFailed = false;
      error = null;
      // 模型目录要打上游，失败不影响主数据
      try {
        final list = await client.models();
        if (list.isNotEmpty) models = list;
      } catch (_) {}
      // 实时运行状态为可选能力，失败不影响主数据
      try {
        realtime = await client.realtime();
      } catch (_) {
        realtime = RealtimeStats.empty;
      }
      if (capacityModel.isEmpty) {
        capacityModel = CapacityEstimate.pickDefaultModel(
          todayUsage,
          overview,
          models.map((m) => m.bareId).toList(),
        );
      }
    } on AuthException {
      authFailed = true;
      error = (site?.isManager == true && site?.authType == 'cookie')
          ? '会话过期，请重新登录'
          : '密钥无效，请重新配置';
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = '加载失败：$e';
    } finally {
      refreshing = false;
      notifyListeners();
      if (updatedAt != null) await syncNative();
    }
  }

  Future<UsageData> usageFor(RangePreset preset, {bool force = false}) async {
    final injected = debugUsageCache[preset.name];
    if (injected != null) return injected;
    final cached = _usageCache[preset.name];
    if (cached != null && !force) return cached;
    final client = api;
    if (client == null) return UsageData.empty;
    final data = await client.usage(preset: preset);
    _usageCache[preset.name] = data;
    return data;
  }

  Future<void> loadRequests({int? limit}) async {
    final client = api;
    if (client == null) return;
    if (limit != null) requestLimit = limit;
    try {
      final list = await client.requestLogs(limit: requestLimit);
      requestLogs = list.isNotEmpty ? list : metrics.recent;
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> loadMoreRequests() async {
    final next = switch (requestLimit) {
      <= 200 => 500,
      <= 500 => 1000,
      _ => 1000,
    };
    if (next == requestLimit) return;
    await loadRequests(limit: next);
  }

  // ---------- 账号运维 ----------

  Future<String?> accountAction(String uid, String action) async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      await client.accountAction(uid, action);
      await refresh(silent: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> checkinAll() async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      await client.checkinAll();
      await refresh(silent: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  // ---------- 平台账号（Trae / Qoder / 商汤小浣熊） ----------

  Future<String?> refreshProviders() async {
    if (debugInjected) return null;
    final client = api;
    if (client == null) return '未配置站点';
    try {
      providersData = await client.providers();
      providersLoaded = true;
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      return e.message;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> providerAction(String id, String action, {Map<String, dynamic>? body}) async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      final res = await client.providerAction(id, action, body: body);
      await refreshProviders();
      return _providerResultMessage(res);
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> providerBatch(List<String> ids, String action) async {
    final client = api;
    if (client == null) return '未配置站点';
    if (ids.isEmpty) return '没有可操作的账号';
    try {
      final res = await client.providerBatch(ids, action);
      await refreshProviders();
      if (res is Map) {
        final ok = res['ok'];
        final failed = res['failed'];
        if (failed is List && failed.isNotEmpty) {
          return '成功 ${ok ?? 0} 个，失败 ${failed.length} 个';
        }
        return '已处理 ${ok ?? ids.length} 个账号';
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  String? _providerResultMessage(dynamic res) {
    if (res is! Map) return null;
    final result = res['result'];
    if (result is Map) {
      final ok = result['ok'] == true;
      if (ok) return '测活成功 · ${result['duration_ms'] ?? 0}ms';
      return '测活失败：${result['error'] ?? result['status'] ?? '未知错误'}';
    }
    final status = res['status'];
    if (status is String) {
      if (status == 'claimed') return '签到成功';
      if (status == 'already') return '今日已签到';
      if (status == 'granted') return '领取成功';
      if (status == 'already_granted') return '已经领过了';
      if (status == 'failed') return res['message'] ?? '操作失败';
    }
    return null;
  }

  // ---------- 积分与日志 ----------

  Future<PackagesData> fetchPackages() async {
    if (debugPackages != null) return debugPackages!;
    final client = api;
    if (client == null) throw ApiException('未配置站点');
    return client.packages();
  }

  Future<CreditLogData> fetchCreditLog({int limit = 200, String? uid, String? source}) async {
    if (debugCreditLog != null) return debugCreditLog!;
    final client = api;
    if (client == null) throw ApiException('未配置站点');
    return client.creditLog(limit: limit, uid: uid, source: source);
  }

  Future<List<LogEntry>> fetchLogs() async {
    if (debugLogs != null) return debugLogs!;
    final client = api;
    if (client == null) return const [];
    return client.logs();
  }

  Future<String?> updateAccountNote(String uid, String note) async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      await client.accountNote(uid, note);
      await refresh(silent: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> accountLiveness(String uid) async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      final res = await client.accountLiveness(uid);
      await refresh(silent: true);
      if (res is Map && res['result'] is Map) {
        final r = res['result'] as Map;
        final ok = r['ok'] == true;
        if (ok) return '测活成功 · ${r['duration_ms'] ?? 0}ms';
        return '测活失败：${r['error'] ?? r['status'] ?? '未知错误'}';
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> updateAccountPriority(String uid, int priority) async {
    final client = api;
    if (client == null) return '未配置站点';
    try {
      await client.accountPriority(uid, priority);
      await refresh(silent: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  // ---------- 首页布局 ----------

  Future<void> moveSection(int oldIndex, int newIndex) async {
    final visible = visibleSections;
    if (oldIndex < 0 || oldIndex >= visible.length) return;
    final moved = visible[oldIndex];
    visible.removeAt(oldIndex);
    final insertAt = newIndex > oldIndex ? newIndex - 1 : newIndex;
    visible.insert(insertAt.clamp(0, visible.length), moved);
    // 把不可见模块按原顺序补回尾部，保证顺序数据完整
    final rest = homeOrder.where((s) => hiddenSections.contains(s));
    homeOrder = [...visible, ...rest];
    await Store.saveHomeOrder(homeOrder);
    notifyListeners();
  }

  Future<void> setSectionHidden(HomeSection section, bool hidden) async {
    if (hidden) {
      hiddenSections.add(section);
    } else {
      hiddenSections.remove(section);
    }
    await Store.saveHomeHidden(hiddenSections);
    notifyListeners();
  }

  Future<void> resetHomeLayout() async {
    homeOrder = HomeSection.values;
    hiddenSections = {};
    await Store.saveHomeOrder(homeOrder);
    await Store.saveHomeHidden(hiddenSections);
    notifyListeners();
  }

  Future<void> setCapacityModel(String id) async {
    capacityModel = id;
    await Store.setCapacityModel(id);
    notifyListeners();
    await syncNative();
  }

  // ---------- 偏好设置 ----------

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await Store.setThemeMode(mode);
    notifyListeners();
  }

  Future<void> setWidgetInterval(int minutes) async {
    widgetInterval = minutes;
    await Store.setWidgetInterval(minutes);
    notifyListeners();
    await syncNative();
  }

  Future<void> setBackgroundEnabled(bool v) async {
    backgroundEnabled = v;
    await Store.setBackgroundEnabled(v);
    notifyListeners();
    await syncNative();
  }

  Future<void> setNotifyEnabled(bool v) async {
    notifyEnabled = v;
    await Store.setNotifyEnabled(v);
    notifyListeners();
    await syncNative();
  }

  Future<void> setNotifyRate(int v) async {
    notifyRate = v;
    await Store.setNotifyRate(v);
    notifyListeners();
    await syncNative();
  }

  Future<void> setAutoUpdate(bool v) async {
    autoUpdate = v;
    await Store.setAutoUpdate(v);
    notifyListeners();
  }

  Future<bool> requestNotifications() async {
    final ok = await WidgetBridge.requestNotificationPermission();
    notificationsGranted = ok;
    notifyListeners();
    await syncNative();
    return ok;
  }

  Future<void> syncNative() async {
    final s = site;
    if (s == null) return;
    await WidgetBridge.configure(
      site: s,
      intervalMinutes: widgetInterval,
      background: backgroundEnabled,
      notify: notifyEnabled,
      notifyRate: notifyRate,
      notificationsGranted: notificationsGranted,
      mode: s.mode,
      authType: s.authType,
      token: s.apiKey,
    );
    if (updatedAt != null) {
      final cap = capacity;
      await WidgetBridge.pushSnapshot(
        site: s,
        overview: overview,
        today: todayUsage,
        modelId: cap.modelId,
        capacityTokens: cap.tokens,
        usedTokens: cap.usedTokens,
      );
    }
  }
}
