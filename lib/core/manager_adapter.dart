/// `workbuddy-manager` 反射适配器：把上游 `/api/*` 映射到既有展示模型。
/// 字段口径已对照上游 `server/routers/{auth,stats,accounts,logs,models,system}.py`
/// 与 `server/services/wb2api.py:merge_pool_status`。
library;

import 'api.dart';
import 'adapter.dart';
import 'models.dart';

class ManagerAdapter implements BackendAdapter {
  ManagerAdapter({
    required String baseUrl,
    required String credential,
    String authType = 'bearer',
  }) : _client = ApiClient(
          baseUrl: baseUrl,
          apiKey: credential,
          root: '/api',
          authType: authType,
        );

  final ApiClient _client;

  /// manager 积分统一归入单一计费单位，避免用量页误判多平台口径。
  static const String creditUnit = 'workbuddy:credits';

  /// `uid -> file`，由 [overview] 填充，供写操作使用。
  final Map<String, String> _filenameByUid = {};

  @override
  SiteMode get mode => SiteMode.manager;

  /// 运行日志以 `task-logs` / `checkin-logs` 替代；首页「模型可用量」按今日均价折算可用。
  @override
  bool supports(Capability c) =>
      c == Capability.logs || c == Capability.capacity;

  Future<dynamic> _get(String path, {Map<String, dynamic>? query}) =>
      _client.requestGet(path, query: query);

  Future<dynamic> _post(String path,
          {Object? data, Duration? receiveTimeout}) =>
      _client.requestPost(path, data: data, receiveTimeout: receiveTimeout);

  // ------------------------------------------------------------------ 总览

  @override
  Future<Overview> overview() async {
    final res = await Future.wait([
      _get('accounts'),
      _get('stats/summary'),
      _get('system/versions'),
      _fetchSnapshotCredits(),
    ]);
    return _mapOverview(
      _asMap(res[0]),
      _asMap(res[1]),
      _asMap(res[2]),
      res[3] as Map<String, double>,
    );
  }

  @override
  Future<Overview> testConnection() async {
    final res = await Future.wait([
      _get('stats/summary'),
      _get('accounts'),
      _fetchSnapshotCredits(),
    ]);
    return _mapOverview(
      _asMap(res[1]),
      _asMap(res[0]),
      const {},
      res[2] as Map<String, double>,
    );
  }

  /// 只读积分快照：不触发上游余额查询；失败时返回空映射，回退 `/api/accounts`。
  Future<Map<String, double>> _fetchSnapshotCredits() async {
    try {
      final res = _asMap(await _get('accounts/credits-snapshot'));
      final out = <String, double>{};
      for (final e in _asList(res['accounts'])) {
        if (e is! Map<String, dynamic> || e['known'] == false) continue;
        final uid = _str(e['uid']);
        final credits = _double(e['credits']);
        if (uid == null || uid.isEmpty || credits == null) continue;
        out[uid] = credits;
      }
      return out;
    } catch (_) {
      return const <String, double>{};
    }
  }

  Overview _mapOverview(
    Map<String, dynamic> accounts,
    Map<String, dynamic> summary,
    Map<String, dynamic> versions,
    Map<String, double> snapshotCredits,
  ) {
    final items = _asList(accounts['accounts'])
        .whereType<Map<String, dynamic>>()
        .map((j) => _mapAccount(j, snapshotCredits))
        .toList();
    var healthy = 0;
    var cooling = 0;
    var disabled = 0;
    var paused = 0;
    var inFlight = 0;
    for (final a in items) {
      switch (a.status) {
        case 'healthy':
          healthy++;
        case 'cooling':
          cooling++;
        case 'disabled':
          disabled++;
        case 'paused':
          paused++;
      }
      inFlight += a.inFlight;
    }
    return Overview(
      version: _str(versions['manager']) ?? '',
      total: _int(accounts['total']) ?? items.length,
      healthy: healthy,
      cooling: cooling,
      disabled: disabled,
      paused: paused,
      inFlightFull: inFlight,
      accounts: items,
      modelLocks: _aggregateLocks(items),
    );
  }

  Account _mapAccount(
    Map<String, dynamic> j,
    Map<String, double> snapshotCredits,
  ) {
    final uid = _str(j['uid']) ?? _str(j['file']) ?? '';
    final file = _str(j['file']);
    // `/api/accounts[].credits` 常为未同步的 0；优先用只读快照的真实积分。
    final fallback = _double(j['credits']);
    final credits = snapshotCredits[uid] ??
        ((fallback != null && fallback != 0) ? fallback : null);
    if (uid.isNotEmpty && file != null && file.isNotEmpty) {
      _filenameByUid[uid] = file;
    }
    final disabled = j['disabled'] == true ||
        j['manual_disabled'] == true ||
        j['disabled_by_panel'] == true;
    final enterpriseId = _str(j['enterprise_id']);
    final checkin = j['checkin_today'];
    final rateLimited = _asList(j['rate_limited_models'])
        .whereType<Map<String, dynamic>>()
        .map(
          (m) => RateLimitedModel(
            model: _str(m['model']) ?? '',
            kind: 'rate_limit',
            until: _str(m['reset_at']) ?? _str(m['until']),
            reason: _str(m['reason']),
          ),
        )
        .toList();
    return Account(
      uid: uid,
      filename: file,
      nickname: _str(j['nickname']),
      note: _str(j['note']),
      credits: credits,
      cooling: j['cooling'] == true,
      coolRemainingSec: _int(j['cool_remaining_sec']),
      disabled: disabled,
      disabledReason: _str(j['disabled_reason']) ?? _str(j['manual_reason']),
      enterprise: enterpriseId != null && enterpriseId.isNotEmpty,
      checkinDone: checkin is num && checkin > 0,
      inFlight: _int(j['in_flight']) ?? 0,
      successCount: _int(j['success_count']) ?? 0,
      errTotal: _int(j['err_total']) ?? 0,
      consecutiveFails: _int(j['consecutive_fails']) ?? 0,
      lastSuccess: _str(j['last_success']),
      lastErr: _str(j['last_err']),
      realm: _str(j['realm']),
      rateLimitedModels: rateLimited,
    );
  }

  /// 由账号的 `rate_limited_models` 聚合出首页 `locks` 卡片所需的 [ModelLock]。
  List<ModelLock> _aggregateLocks(List<Account> accounts) {
    final total = accounts.length;
    final byModel = <String, Map<String, RateLimitedModel>>{};
    for (final a in accounts) {
      for (final r in a.rateLimitedModels) {
        if (r.model.isEmpty) continue;
        byModel.putIfAbsent(r.model, () => {})[a.uid] = r;
      }
    }
    final out = <ModelLock>[];
    byModel.forEach((model, byUid) {
      final locked = byUid.length;
      String? unlockAt;
      for (final r in byUid.values) {
        final until = r.until;
        if (until == null || until.isEmpty) continue;
        if (unlockAt == null || until.compareTo(unlockAt) < 0) unlockAt = until;
      }
      out.add(ModelLock(
        model: model,
        total: total,
        locked: locked,
        servable: total - locked,
        state: total > 0 && locked >= total ? 'locked' : 'partial',
        unlockAt: unlockAt,
      ));
    });
    out.sort((a, b) => b.locked.compareTo(a.locked));
    return out;
  }

  // ------------------------------------------------------------------ 用量

  @override
  Future<UsageData> usage({
    RangePreset preset = RangePreset.today,
    DateTime? from,
    DateTime? to,
  }) async {
    final days = _rangeDays(preset, from, to);
    final isToday = preset == RangePreset.today;
    final res = await Future.wait([
      _get('stats/summary'),
      if (isToday)
        _get('stats/hourly', query: {'day': _todayString()})
      else
        _get('stats/daily', query: {'days': days}),
      _get('stats/by-model', query: {'days': days}),
      _get('stats/by-account', query: {'days': days}),
      _get('stats/by-key', query: {'days': days}),
    ]);
    return _mapUsage(
      _asMap(res[0]),
      _asList(res[1]),
      _asList(res[2]),
      _asMap(res[3]),
      _asList(res[4]),
      preset,
    );
  }

  int _rangeDays(RangePreset preset, DateTime? from, DateTime? to) {
    return switch (preset) {
      RangePreset.today || RangePreset.h24 => 1,
      RangePreset.d3 => 3,
      RangePreset.d7 => 7,
      RangePreset.d30 => 30,
      RangePreset.all => 3650,
      RangePreset.custom => (from == null || to == null)
          ? 1
          : (to.difference(from).inDays + 1).clamp(1, 3650),
    };
  }

  String _todayString() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  UsageData _mapUsage(
    Map<String, dynamic> summary,
    List<dynamic> series,
    List<dynamic> byModel,
    Map<String, dynamic> byAccount,
    List<dynamic> byKey,
    RangePreset preset,
  ) {
    final isToday = preset == RangePreset.today;
    final isWeek = preset == RangePreset.d7;
    final prefix = isToday ? 'today' : (isWeek ? 'week' : 'total');
    final windowRequests = _int(summary['${prefix}_requests']) ?? 0;
    final windowTokens = _int(summary['${prefix}_tokens']) ?? 0;
    final windowCredit = _double(summary['${prefix}_credit']) ?? 0;

    var promptTokens = 0;
    var completionTokens = 0;
    var seriesErrors = 0;
    final points = <UsagePoint>[];
    for (final e in series) {
      final j = _asMap(e);
      final p = _int(j['prompt_tokens']) ?? 0;
      final c = _int(j['completion_tokens']) ?? 0;
      final failed = _int(j['failed']) ?? 0;
      promptTokens += p;
      completionTokens += c;
      seriesErrors += failed;
      final day = _str(j['day']) ?? '';
      final t = isToday
          ? '${day}T${(_int(j['hour']) ?? 0).toString().padLeft(2, '0')}'
          : day;
      points.add(UsagePoint(
        t: t,
        requests: _int(j['requests']) ?? 0,
        totalTokens: p + c,
        errors: failed,
      ));
    }
    final totalTokens = promptTokens + completionTokens;
    final failures = _asMap(summary['failures']);
    final fallbackErrors = (_int(failures['${prefix}_4xx']) ?? 0) +
        (_int(failures['${prefix}_5xx']) ?? 0);
    final errors = seriesErrors > 0 ? seriesErrors : fallbackErrors;

    final creditUnits = windowCredit > 0
        ? [
            CreditUsage(
              key: creditUnit,
              unit: creditUnit,
              credits: windowCredit,
              requests: windowRequests,
              creditSamples: windowRequests,
              creditTokens: windowTokens,
            ),
          ]
        : const <CreditUsage>[];
    final totals = UsageTotals(
      requests: windowRequests,
      errors: errors,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      totalTokens: totalTokens,
      credits: windowCredit,
      creditSamples: windowRequests,
      creditUnits: creditUnits,
    );

    final modelRows = <UsageRow>[];
    final creditByModel = <CreditUsage>[];
    for (final e in byModel) {
      final j = _asMap(e);
      final name = _str(j['name']) ?? '';
      final req = _int(j['requests']) ?? 0;
      final tok = (_int(j['prompt_tokens']) ?? 0) +
          (_int(j['completion_tokens']) ?? 0);
      final credit = _double(j['credit']) ?? 0;
      final units = credit > 0
          ? [
              CreditUsage(
                key: name,
                unit: creditUnit,
                credits: credit,
                requests: req,
                creditSamples: req,
                creditTokens: tok,
              ),
            ]
          : const <CreditUsage>[];
      modelRows.add(UsageRow(
        key: name,
        requests: req,
        totalTokens: tok,
        credits: credit,
        creditUnits: units,
      ));
      if (credit > 0) creditByModel.add(units.first);
    }

    final accAgg = <String, _AccountUsageAgg>{};
    for (final e in _asList(byAccount['items'])) {
      final j = _asMap(e);
      final key = _str(j['account']) ?? _str(j['uid8']) ?? '';
      if (key.isEmpty) continue;
      final agg = accAgg.putIfAbsent(key, () => _AccountUsageAgg());
      agg.requests += _int(j['requests']) ?? 0;
      agg.tokens += _int(j['tokens']) ?? 0;
      agg.credit += _double(j['credit']) ?? 0;
      agg.nickname ??= _str(j['nickname']) ?? _str(j['note']);
    }
    final accountRows = <UsageRow>[];
    final creditByAccount = <CreditUsage>[];
    accAgg.forEach((key, a) {
      final units = [
        CreditUsage(
          key: key,
          unit: creditUnit,
          nickname: a.nickname,
          credits: a.credit,
          requests: a.requests,
          creditSamples: a.requests,
          creditTokens: a.tokens,
        ),
      ];
      accountRows.add(UsageRow(
        key: key,
        extra: a.nickname,
        requests: a.requests,
        totalTokens: a.tokens,
        credits: a.credit,
        creditUnits: units,
      ));
      creditByAccount.add(units.first);
    });

    final keyRows = <UsageRow>[];
    for (final e in byKey) {
      final j = _asMap(e);
      final name = _str(j['name']) ?? '';
      final req = _int(j['requests']) ?? 0;
      final tok = (_int(j['prompt_tokens']) ?? 0) +
          (_int(j['completion_tokens']) ?? 0);
      final credit = _double(j['credit']) ?? 0;
      keyRows.add(UsageRow(
        key: name,
        requests: req,
        totalTokens: tok,
        credits: credit,
        creditUnits: credit > 0
            ? [
                CreditUsage(
                  key: name,
                  unit: creditUnit,
                  credits: credit,
                  requests: req,
                  creditSamples: req,
                  creditTokens: tok,
                ),
              ]
            : const [],
      ));
    }

    return UsageData(
      totals: totals,
      byModel: modelRows,
      byAccount: accountRows,
      byKey: keyRows,
      series: points,
      creditByAccount: creditByAccount,
      creditByModel: creditByModel,
      buckets: points.length,
    );
  }

  // -------------------------------------------------------------- 请求明细

  @override
  Future<RequestMetrics> requestMetrics() async {
    final res = await Future.wait([
      _get('stats/summary'),
      _get('logs', query: {'page': 1, 'size': 200}),
    ]);
    return _mapRequestMetrics(_asMap(res[0]), _asMap(res[1]));
  }

  RequestMetrics _mapRequestMetrics(
    Map<String, dynamic> summary,
    Map<String, dynamic> logsResp,
  ) {
    final completed = _int(summary['today_requests']) ?? 0;
    final f = _int(_asMap(summary['failures'])['today_4xx']) ?? 0;
    final failed = f + (_int(_asMap(summary['failures'])['today_5xx']) ?? 0);
    final succeeded = completed - failed > 0 ? completed - failed : 0;
    final rate = completed == 0 ? 0.0 : succeeded * 100 / completed;
    final recent = _asList(logsResp['items'])
        .whereType<Map<String, dynamic>>()
        .map(_mapRequestEvent)
        .toList();
    return RequestMetrics(
      completed: completed,
      inFlight: 0,
      succeeded: succeeded,
      failed: failed,
      successRate: rate,
      avgDurationMs: 0,
      recent: recent,
    );
  }

  @override
  Future<List<RequestEvent>> requestLogs({
    int limit = 200,
    String? from,
    String? to,
    String? outcome,
    String? model,
  }) async {
    final q = <String, dynamic>{
      'page': 1,
      'size': limit.clamp(1, 200),
      if (outcome == 'success') 'status': 'ok',
      if (outcome == 'error') 'status': 'error',
      if (model != null && model.isNotEmpty) 'model': model,
    };
    final resp = await _get('logs', query: q);
    final fromTime = _parseFilterTime(from);
    final toTime = _parseFilterTime(to);
    final out = <RequestEvent>[];
    for (final e in _asList(_asMap(resp)['items'])) {
      if (e is! Map<String, dynamic>) continue;
      final ev = _mapRequestEvent(e);
      final t = DateTime.tryParse(ev.time);
      if (fromTime != null && (t == null || t.isBefore(fromTime))) continue;
      if (toTime != null && (t == null || t.isAfter(toTime))) continue;
      if (outcome != null && outcome.isNotEmpty) {
        if (outcome == 'success' && !ev.ok) continue;
        if (outcome == 'error' && ev.ok) continue;
        if (outcome != 'success' && outcome != 'error' && ev.outcome != outcome) {
          continue;
        }
      }
      out.add(ev);
      if (out.length >= limit) break;
    }
    return out;
  }

  DateTime? _parseFilterTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final s = raw.trim();
    if (RegExp(r'^\d{10,13}$').hasMatch(s)) {
      return _epochToLocal(s);
    }
    return DateTime.tryParse(s);
  }

  RequestEvent _mapRequestEvent(Map<String, dynamic> j) {
    final status = _int(j['status']) ?? 0;
    final ok = status >= 200 && status < 300;
    final credit = _double(j['credit']);
    return RequestEvent(
      time: _mapTime(j['ts']),
      requestId: 'log_${j['id'] ?? ''}',
      account: _str(j['account']),
      model: _str(j['model']) ?? _str(j['mapped_model']),
      status: status,
      ok: ok,
      outcome: ok ? 'success' : 'http_error',
      durationMs: _int(j['latency_ms']) ?? 0,
      ttfbMs: _int(j['first_token_ms']),
      promptTokens: _int(j['prompt_tokens']),
      completionTokens: _int(j['completion_tokens']),
      cacheHitTokens: _int(j['cache_hit_tokens']),
      cacheMissTokens: _int(j['cache_miss_tokens']),
      credit: credit,
      creditKnown: j['credit'] != null,
      creditUnit: creditUnit,
      clientIp: _str(j['ip']),
      userAgent: _str(j['ua']),
      apiKey: _str(j['key_name']),
      error: _str(j['error']),
      target: _str(j['realm']),
    );
  }

  // ------------------------------------------------------------------ 模型

  @override
  Future<List<AiModel>> models() async {
    final res = await _get('models');
    return _asList(_asMap(res)['models'])
        .whereType<Map<String, dynamic>>()
        .map(_mapAiModel)
        .toList();
  }

  AiModel _mapAiModel(Map<String, dynamic> j) => AiModel(
        id: _str(j['id']) ?? '',
        name: _str(j['name']),
        vendor: _str(j['vendor']),
        credits: j['credits']?.toString(),
        contextLength: _int(j['context_length']),
        maxOutputTokens: _int(j['max_output_tokens']),
        supportsTools: j['supports_tool_call'] == true,
        supportsImages: j['supports_images'] == true,
        supportsReasoning: j['supports_reasoning'] == true,
        target: _str(j['target']),
      );

  @override
  Future<Map<String, dynamic>> version() async {
    final res = await _get('system/versions');
    return {'version': _str(_asMap(res)['manager']) ?? ''};
  }

  @override
  Future<RealtimeStats> realtime() async =>
      RealtimeStats.fromJson(_asMap(await _get('stats/realtime')));

  // ---------------------------------------------------------------- 写操作

  @override
  Future<void> checkinAll() async {
    await _post(
      'accounts/checkin-all',
      data: const {},
      receiveTimeout: const Duration(minutes: 5),
    );
  }

  @override
  Future<void> accountAction(String uid, String action) async {
    final file = Uri.encodeComponent(_filenameOf(uid));
    if (action == 'checkin') {
      await _post('accounts/$file/checkin', data: const {});
      return;
    }
    if (action == 'balance') {
      await _get('accounts/$file/credits', query: {'force': true});
      return;
    }
    throw UnsupportedException('accountAction:$action', SiteMode.manager);
  }

  @override
  Future<dynamic> accountLiveness(String uid) async {
    final file = Uri.encodeComponent(_filenameOf(uid));
    final res = await _post('accounts/$file/test', data: const {});
    final j = _asMap(res);
    final ok = j['ok'] == true;
    return {
      'result': {
        'ok': ok,
        'error': ok ? null : _str(j['message']),
        'status': ok ? 200 : 0,
        'duration_ms': 0,
      },
    };
  }

  String _filenameOf(String uid) => _filenameByUid[uid] ?? uid;

  // ------------------------------------------------------------------ 日志

  @override
  Future<List<LogEntry>> logs() async {
    final res = await Future.wait([
      _get('task-logs', query: {'limit': 200}),
      _get('checkin-logs', query: {'limit': 200}),
    ]);
    final entries = <LogEntry>[
      ..._asList(_asMap(res[0])['logs'])
          .whereType<Map<String, dynamic>>()
          .map((j) => _mapLogEntry(j, 'task')),
      ..._asList(_asMap(res[1])['items'])
          .whereType<Map<String, dynamic>>()
          .map((j) => _mapLogEntry(j, 'checkin')),
    ];
    entries.sort((a, b) => b.ts.compareTo(a.ts));
    return entries;
  }

  LogEntry _mapLogEntry(Map<String, dynamic> j, String ch) {
    final who = _str(j['nickname']) ?? _str(j['uid']) ?? '';
    final ts = _str(j['ts']) ?? '';
    if (ch == 'checkin') {
      return LogEntry(
        ts: ts,
        ch: 'checkin',
        text: '[签到] $who ${_str(j['message']) ?? ''}',
      );
    }
    final kind = _str(j['kind']) ?? '';
    final message = _str(j['message_cn']) ?? _str(j['message']) ?? '';
    return LogEntry(ts: ts, ch: 'task', text: '[$kind] $who $message');
  }

  // ---------------------------------------------------------------- 不支持

  @override
  Future<ProvidersData> providers() async =>
      throw const UnsupportedException('providers', SiteMode.manager);

  @override
  Future<dynamic> providerAction(String id, String action,
          {Map<String, dynamic>? body}) async =>
      throw const UnsupportedException('providerAction', SiteMode.manager);

  @override
  Future<dynamic> providerBatch(List<String> ids, String action) async =>
      throw const UnsupportedException('providerBatch', SiteMode.manager);

  @override
  Future<PackagesData> packages() async =>
      throw const UnsupportedException('packages', SiteMode.manager);

  @override
  Future<CreditLogData> creditLog({
    int limit = 200,
    String? uid,
    String? source,
  }) async =>
      throw const UnsupportedException('creditLog', SiteMode.manager);

  @override
  Future<void> accountNote(String uid, String note) async =>
      throw const UnsupportedException('accountNote', SiteMode.manager);

  @override
  Future<void> accountPriority(String uid, int priority) async =>
      throw const UnsupportedException('accountPriority', SiteMode.manager);

}

// -------------------------------------------------------------------- 工具

Map<String, dynamic> _asMap(dynamic v) =>
    v is Map<String, dynamic> ? v : (v is Map ? v.cast<String, dynamic>() : const {});
List<dynamic> _asList(dynamic v) => v is List ? v : const [];
String? _str(dynamic v) =>
    v is String && v.isNotEmpty ? v : v?.toString();
int? _int(dynamic v) =>
    v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
double? _double(dynamic v) =>
    v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

/// 10 位按 Unix 秒、11~13 位按 Unix 毫秒，转换为本地时间。
DateTime? _epochToLocal(String digits) {
  final epoch = int.tryParse(digits);
  if (epoch == null || digits.length < 10 || digits.length > 13) return null;
  return digits.length <= 10
      ? DateTime.fromMillisecondsSinceEpoch(epoch * 1000)
      : DateTime.fromMillisecondsSinceEpoch(epoch);
}

/// 把上游 `ts` 统一成可被 `Fmt.parseTime` / `DateTime.tryParse` 解析的本地 ISO 串。
String _mapTime(dynamic raw) {
  if (raw is num) {
    final digits = raw.toInt().toString();
    return _epochToLocal(digits)?.toIso8601String() ?? '';
  }
  if (raw is String) {
    final s = raw.trim();
    if (RegExp(r'^\d{10,13}$').hasMatch(s)) {
      return _epochToLocal(s)?.toIso8601String() ?? s;
    }
    return s;
  }
  return '';
}

class _AccountUsageAgg {
  int requests = 0;
  int tokens = 0;
  double credit = 0;
  String? nickname;
}
