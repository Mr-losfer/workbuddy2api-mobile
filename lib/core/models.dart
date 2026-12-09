/// 面板 `/panel/api/*` 返回结构的强类型映射。
/// 字段口径对齐后端 internal/panel 与 internal/pool 的 JSON 输出。
library;

double? _d(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int? _i(dynamic v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
bool _b(dynamic v) => v == true;
String? _s(dynamic v) => v is String && v.isNotEmpty ? v : null;
List<dynamic> _l(dynamic v) => v is List ? v : const [];

class TokenUsage {
  final int requests;
  final int totalTokens;
  final int promptTokens;
  final int completionTokens;
  final int? lastLatencyMs;
  final String? lastModel;
  final String? lastUsedAt;

  const TokenUsage({
    this.requests = 0,
    this.totalTokens = 0,
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.lastLatencyMs,
    this.lastModel,
    this.lastUsedAt,
  });

  factory TokenUsage.fromJson(Map<String, dynamic> j) => TokenUsage(
        requests: _i(j['request_count']) ?? 0,
        totalTokens: _i(j['total_tokens']) ?? 0,
        promptTokens: _i(j['prompt_tokens']) ?? 0,
        completionTokens: _i(j['completion_tokens']) ?? 0,
        lastLatencyMs: _i(j['last_latency_ms']),
        lastModel: _s(j['last_model']),
        lastUsedAt: _s(j['last_used_at']),
      );
}

class ModelCost {
  final String model;
  final double costPer1k;
  const ModelCost({required this.model, required this.costPer1k});

  factory ModelCost.fromJson(Map<String, dynamic> j) => ModelCost(
        model: _s(j['model']) ?? '',
        costPer1k: _d(j['cost_per_1k']) ?? 0,
      );
}

class Account {
  final String uid;
  final String? nickname;
  final String? note;
  final double? credits;
  final double? creditsTotal;
  final double? creditsExpiring;
  final bool cooling;
  final String? coolKind;
  final int? coolRemainingSec;
  final bool disabled;
  final String? disabledReason;
  final bool paused;
  final bool enterprise;
  final bool checkinDone;
  final int successCount;
  final int errTotal;
  final String? lastSuccess;
  final String? lastErr;
  final int consecutiveFails;
  final int inFlight;
  final TokenUsage tokens;
  final List<ModelCost> modelCosts;
  final String? proxyBlocked;
  final int priority;
  final List<String> groups;
  final String? realm;

  const Account({
    required this.uid,
    this.nickname,
    this.note,
    this.credits,
    this.creditsTotal,
    this.creditsExpiring,
    this.cooling = false,
    this.coolKind,
    this.coolRemainingSec,
    this.disabled = false,
    this.disabledReason,
    this.paused = false,
    this.enterprise = false,
    this.checkinDone = false,
    this.successCount = 0,
    this.errTotal = 0,
    this.lastSuccess,
    this.lastErr,
    this.consecutiveFails = 0,
    this.inFlight = 0,
    this.tokens = const TokenUsage(),
    this.modelCosts = const [],
    this.proxyBlocked,
    this.priority = 0,
    this.groups = const [],
    this.realm,
  });

  String get displayName {
    if (note != null && note!.isNotEmpty) return note!;
    if (nickname != null && nickname!.isNotEmpty) return nickname!;
    return uid.length > 8 ? uid.substring(0, 8) : uid;
  }

  /// 可用 / 冷却 / 禁用 / 暂停
  String get status {
    if (disabled) return 'disabled';
    if (paused) return 'paused';
    if (cooling) return 'cooling';
    return 'healthy';
  }

  String get statusLabel => switch (status) {
        'disabled' => '已禁用',
        'paused' => '已暂停',
        'cooling' => '冷却中',
        _ => '正常',
      };

  double? get successRate {
    final total = successCount + errTotal;
    if (total <= 0) return null;
    return successCount * 100 / total;
  }

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        uid: _s(j['uid']) ?? '',
        nickname: _s(j['nickname']),
        note: _s(j['note']),
        credits: _d(j['credits']),
        creditsTotal: _d(j['credits_total']),
        creditsExpiring: _d(j['credits_expiring']),
        cooling: _b(j['cooling']),
        coolKind: _s(j['cool_kind']),
        coolRemainingSec: _i(j['cool_remaining_sec']),
        disabled: _b(j['disabled']),
        disabledReason: _s(j['disabled_reason']),
        paused: _b(j['paused']),
        enterprise: _b(j['enterprise']),
        checkinDone: _b(j['checkin_done']),
        successCount: _i(j['success_count']) ?? 0,
        errTotal: _i(j['err_total']) ?? 0,
        lastSuccess: _s(j['last_success']),
        lastErr: _s(j['last_err']),
        consecutiveFails: _i(j['consecutive_fails']) ?? 0,
        inFlight: _i(j['in_flight']) ?? 0,
        tokens: j['token_usage'] is Map<String, dynamic>
            ? TokenUsage.fromJson(j['token_usage'] as Map<String, dynamic>)
            : const TokenUsage(),
        modelCosts: _l(j['model_costs'])
            .whereType<Map<String, dynamic>>()
            .map(ModelCost.fromJson)
            .toList(),
        proxyBlocked: _s(j['proxy_blocked']),
        priority: _i(j['priority']) ?? 0,
        groups: _l(j['groups']).whereType<String>().toList(),
        realm: _s(j['realm']),
      );
}

class ModelLock {
  final String model;
  final String realm;
  final int total;
  final int servable;
  final int locked;
  final String state;
  final String? unlockAt;

  const ModelLock({
    required this.model,
    this.realm = '',
    this.total = 0,
    this.servable = 0,
    this.locked = 0,
    this.state = '',
    this.unlockAt,
  });

  factory ModelLock.fromJson(Map<String, dynamic> j) => ModelLock(
        model: _s(j['model']) ?? '',
        realm: _s(j['realm']) ?? '',
        total: _i(j['total']) ?? 0,
        servable: _i(j['servable']) ?? 0,
        locked: _i(j['locked']) ?? 0,
        state: _s(j['state']) ?? '',
        unlockAt: _s(j['unlock_at']),
      );

  String get stateLabel => switch (state) {
        'locked' => '全部限流',
        'starved' => '无号可用',
        'partial' => '部分限流',
        _ => state,
      };
}

class Overview {
  final String version;
  final int uptimeSec;
  final bool authRequired;
  final String redisMode;
  final int stickySessions;
  final int total;
  final int healthy;
  final int cooling;
  final int disabled;
  final int paused;
  final int proxyBlocked;
  final int inFlightFull;
  final List<Account> accounts;
  final List<ModelLock> modelLocks;

  const Overview({
    this.version = '',
    this.uptimeSec = 0,
    this.authRequired = false,
    this.redisMode = '',
    this.stickySessions = 0,
    this.total = 0,
    this.healthy = 0,
    this.cooling = 0,
    this.disabled = 0,
    this.paused = 0,
    this.proxyBlocked = 0,
    this.inFlightFull = 0,
    this.accounts = const [],
    this.modelLocks = const [],
  });

  static const empty = Overview();

  double get healthRate => total == 0 ? 0 : healthy * 100 / total;

  double get totalCredits => accounts.fold(0, (s, a) => s + (a.credits ?? 0));

  factory Overview.fromJson(Map<String, dynamic> j) => Overview(
        version: _s(j['version']) ?? '',
        uptimeSec: _i(j['uptime_sec']) ?? 0,
        authRequired: _b(j['auth_required']),
        redisMode: _s(j['redis_mode']) ?? '',
        stickySessions: _i(j['sticky_sessions']) ?? 0,
        total: _i(j['total']) ?? 0,
        healthy: _i(j['healthy']) ?? 0,
        cooling: _i(j['cooling']) ?? 0,
        disabled: _i(j['disabled']) ?? 0,
        paused: _i(j['paused']) ?? 0,
        proxyBlocked: _i(j['proxy_blocked']) ?? 0,
        inFlightFull: _i(j['in_flight_full']) ?? 0,
        accounts: _l(j['accounts'])
            .whereType<Map<String, dynamic>>()
            .map(Account.fromJson)
            .toList(),
        modelLocks: _l(j['model_locks'])
            .whereType<Map<String, dynamic>>()
            .map(ModelLock.fromJson)
            .toList(),
      );
}

class UsageTotals {
  final int requests;
  final int errors;
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final double credits;
  final int creditSamples;
  final double? creditsPer1m;
  final int cacheHitTokens;
  final int cacheMissTokens;
  final double avgLatencyMs;
  final double avgTokensPerSecond;

  const UsageTotals({
    this.requests = 0,
    this.errors = 0,
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.credits = 0,
    this.creditSamples = 0,
    this.creditsPer1m,
    this.cacheHitTokens = 0,
    this.cacheMissTokens = 0,
    this.avgLatencyMs = 0,
    this.avgTokensPerSecond = 0,
  });

  static const zero = UsageTotals();

  double? get cacheRate {
    final t = cacheHitTokens + cacheMissTokens;
    return t == 0 ? null : cacheHitTokens * 100 / t;
  }

  double get successRate => requests == 0 ? 0 : (requests - errors) * 100 / requests;

  factory UsageTotals.fromJson(Map<String, dynamic> j) => UsageTotals(
        requests: _i(j['requests']) ?? 0,
        errors: _i(j['errors']) ?? 0,
        promptTokens: _i(j['prompt_tokens']) ?? 0,
        completionTokens: _i(j['completion_tokens']) ?? 0,
        totalTokens: _i(j['total_tokens']) ?? 0,
        credits: _d(j['credits']) ?? 0,
        creditSamples: _i(j['credit_samples']) ?? 0,
        creditsPer1m: _d(j['credits_per_1m_tokens']),
        cacheHitTokens: _i(j['cache_hit_tokens']) ?? 0,
        cacheMissTokens: _i(j['cache_miss_tokens']) ?? 0,
        avgLatencyMs: _d(j['avg_latency_ms']) ?? 0,
        avgTokensPerSecond: _d(j['avg_tokens_per_second']) ?? 0,
      );
}

class UsageRow {
  final String key;
  final String? extra;
  final String? realm;
  final int requests;
  final int errors;
  final int totalTokens;
  final double credits;
  final double? creditsPer1m;
  final double? avgLatencyMs;

  const UsageRow({
    required this.key,
    this.extra,
    this.realm,
    this.requests = 0,
    this.errors = 0,
    this.totalTokens = 0,
    this.credits = 0,
    this.creditsPer1m,
    this.avgLatencyMs,
  });

  String get displayName {
    final k = key.contains(':') ? key.split(':').last : key;
    if (extra != null && extra!.isNotEmpty) return extra!;
    return k.isEmpty ? '未命名' : k;
  }

  factory UsageRow.fromJson(Map<String, dynamic> j) => UsageRow(
        key: _s(j['key']) ?? '',
        extra: _s(j['extra']),
        realm: _s(j['realm']),
        requests: _i(j['requests']) ?? 0,
        errors: _i(j['errors']) ?? 0,
        totalTokens: _i(j['total_tokens']) ?? 0,
        credits: _d(j['credits']) ?? 0,
        creditsPer1m: _d(j['credits_per_1m_tokens']),
        avgLatencyMs: _d(j['avg_latency_ms']),
      );
}

class UsagePoint {
  final String t;
  final int totalTokens;
  final int requests;
  final int errors;

  const UsagePoint({
    required this.t,
    this.totalTokens = 0,
    this.requests = 0,
    this.errors = 0,
  });

  factory UsagePoint.fromJson(Map<String, dynamic> j) => UsagePoint(
        t: _s(j['t']) ?? '',
        totalTokens: _i(j['total_tokens']) ?? 0,
        requests: _i(j['requests']) ?? 0,
        errors: _i(j['errors']) ?? 0,
      );

  DateTime? get time {
    final parsed = DateTime.tryParse(t);
    if (parsed != null) return parsed;
    if (t.length == 13) return DateTime.tryParse('${t}:00:00');
    return null;
  }
}

class UsageData {
  final UsageTotals totals;
  final List<UsageRow> byModel;
  final List<UsageRow> byAccount;
  final List<UsageRow> byKey;
  final List<UsagePoint> series;
  final int buckets;
  final String? generated;
  final String? since;

  const UsageData({
    this.totals = UsageTotals.zero,
    this.byModel = const [],
    this.byAccount = const [],
    this.byKey = const [],
    this.series = const [],
    this.buckets = 0,
    this.generated,
    this.since,
  });

  static const empty = UsageData();

  factory UsageData.fromJson(Map<String, dynamic> j) {
    List<UsageRow> rows(dynamic v) =>
        _l(v).whereType<Map<String, dynamic>>().map(UsageRow.fromJson).toList();
    return UsageData(
      totals: j['totals'] is Map<String, dynamic>
          ? UsageTotals.fromJson(j['totals'] as Map<String, dynamic>)
          : UsageTotals.zero,
      byModel: rows(j['by_model']),
      byAccount: rows(j['by_account']),
      byKey: rows(j['by_key']),
      series: _l(j['series'])
          .whereType<Map<String, dynamic>>()
          .map(UsagePoint.fromJson)
          .toList(),
      buckets: _i(j['buckets']) ?? 0,
      generated: _s(j['generated']),
      since: _s(j['since']),
    );
  }
}

class RequestEvent {
  final String time;
  final String requestId;
  final String? account;
  final String? accountId;
  final String? model;
  final int status;
  final bool ok;
  final String outcome;
  final int durationMs;
  final int? ttfbMs;
  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;
  final double? credit;
  final bool creditKnown;
  final String? creditUnit;
  final int? cacheHitTokens;
  final int? cacheMissTokens;
  final String? clientIp;
  final String? userAgent;
  final String? apiKey;
  final String? error;
  final String? proxy;
  final String? target;

  const RequestEvent({
    required this.time,
    required this.requestId,
    this.account,
    this.accountId,
    this.model,
    this.status = 0,
    this.ok = false,
    this.outcome = '',
    this.durationMs = 0,
    this.ttfbMs,
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
    this.credit,
    this.creditKnown = false,
    this.creditUnit,
    this.cacheHitTokens,
    this.cacheMissTokens,
    this.clientIp,
    this.userAgent,
    this.apiKey,
    this.error,
    this.proxy,
    this.target,
  });

  int? get tokens {
    if (totalTokens != null && totalTokens! > 0) return totalTokens;
    final sum = (promptTokens ?? 0) + (completionTokens ?? 0);
    return sum > 0 ? sum : null;
  }

  double? get cacheRate {
    final h = cacheHitTokens ?? 0;
    final m = cacheMissTokens ?? 0;
    if (h + m == 0) return null;
    return h * 100 / (h + m);
  }

  factory RequestEvent.fromJson(Map<String, dynamic> j) => RequestEvent(
        time: _s(j['time']) ?? '',
        requestId: _s(j['request_id']) ?? '',
        account: _s(j['account']),
        accountId: _s(j['account_id']),
        model: _s(j['model']),
        status: _i(j['status']) ?? 0,
        ok: _b(j['ok']),
        outcome: _s(j['outcome']) ?? '',
        durationMs: _i(j['duration_ms']) ?? 0,
        ttfbMs: _i(j['ttfb_ms']),
        promptTokens: _i(j['prompt_tokens']),
        completionTokens: _i(j['completion_tokens']),
        totalTokens: _i(j['total_tokens']),
        credit: _d(j['credit']),
        creditKnown: _b(j['credit_known']),
        creditUnit: _s(j['credit_unit']),
        cacheHitTokens: _i(j['cache_hit_tokens']),
        cacheMissTokens: _i(j['cache_miss_tokens']),
        clientIp: _s(j['client_ip']),
        userAgent: _s(j['user_agent']),
        apiKey: _s(j['api_key']),
        error: _s(j['error']),
        proxy: _s(j['proxy']),
        target: _s(j['target']),
      );

  String get outcomeLabel => switch (outcome) {
        'success' => '成功',
        'http_error' => 'HTTP 错误',
        'stream_error' => '流错误',
        'interrupted' => '中断',
        'ledger_pending' => '账本待补写',
        _ => outcome.isEmpty ? '未知' : outcome,
      };
}

class RequestMetrics {
  final int completed;
  final int inFlight;
  final int succeeded;
  final int failed;
  final double successRate;
  final double avgDurationMs;
  final List<RequestEvent> recent;
  final DateTime? startedAt;

  const RequestMetrics({
    this.completed = 0,
    this.inFlight = 0,
    this.succeeded = 0,
    this.failed = 0,
    this.successRate = 0,
    this.avgDurationMs = 0,
    this.recent = const [],
    this.startedAt,
  });

  static const empty = RequestMetrics();

  factory RequestMetrics.fromJson(Map<String, dynamic> j) => RequestMetrics(
        completed: _i(j['completed']) ?? 0,
        inFlight: _i(j['in_flight']) ?? 0,
        succeeded: _i(j['succeeded']) ?? 0,
        failed: _i(j['failed']) ?? 0,
        successRate: _d(j['success_rate']) ?? 0,
        avgDurationMs: _d(j['avg_duration_ms']) ?? 0,
        recent: _l(j['recent'])
            .whereType<Map<String, dynamic>>()
            .map(RequestEvent.fromJson)
            .toList(),
        startedAt: DateTime.tryParse(_s(j['started_at']) ?? ''),
      );
}

class AiModel {
  final String id;
  final String? name;
  final String? vendor;
  final String? credits;
  final String? description;
  final int? contextLength;
  final int? maxOutputTokens;
  final bool supportsImages;
  final bool supportsTools;
  final bool supportsReasoning;
  final bool enterpriseOnly;
  final String? defaultEffort;
  final List<String> efforts;

  const AiModel({
    required this.id,
    this.name,
    this.vendor,
    this.credits,
    this.description,
    this.contextLength,
    this.maxOutputTokens,
    this.supportsImages = false,
    this.supportsTools = false,
    this.supportsReasoning = false,
    this.enterpriseOnly = false,
    this.defaultEffort,
    this.efforts = const [],
  });

  String get displayName => name?.isNotEmpty == true ? name! : id;

  String get bareId => id.contains(':') ? id.split(':').last : id;

  factory AiModel.fromJson(Map<String, dynamic> j) => AiModel(
        id: _s(j['id']) ?? '',
        name: _s(j['name']),
        vendor: _s(j['vendor']),
        credits: j['credits']?.toString(),
        description: _s(j['description']),
        contextLength: _i(j['context_length']),
        maxOutputTokens: _i(j['max_output_tokens']),
        supportsImages: _b(j['supports_images']),
        supportsTools: _b(j['supports_tool_call']),
        supportsReasoning: _b(j['supports_reasoning']),
        enterpriseOnly: _b(j['enterprise_only']),
        defaultEffort: _s(j['default_effort']),
        efforts: _l(j['supported_efforts']).whereType<String>().toList(),
      );
}

class Site {
  final String id;
  String name;
  String baseUrl;
  String apiKey;

  Site({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
      };

  factory Site.fromJson(Map<String, dynamic> j) => Site(
        id: _s(j['id']) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _s(j['name']) ?? '站点',
        baseUrl: _s(j['baseUrl']) ?? '',
        apiKey: _s(j['apiKey']) ?? '',
      );

  String get host {
    final uri = Uri.tryParse(baseUrl);
    return uri?.host.isNotEmpty == true ? uri!.host : baseUrl;
  }
}

/// 首页模块（可拖动排序 / 隐藏）。
enum HomeSection {
  capacity('模型可用量', '按模型估算全站剩余可产出 token'),
  kpi('账号概览', '账号总数与健康分布'),
  usage('用量趋势', 'token 与请求曲线'),
  models('模型消耗', '按模型排行'),
  accounts('账号健康', '余额与成功率 TOP'),
  requests('最近请求', '实时请求流'),
  locks('模型限流', '当前被限流的模型');

  const HomeSection(this.title, this.subtitle);
  final String title;
  final String subtitle;
}
