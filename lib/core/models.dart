/// 面板 `/panel/api/*` 返回结构的强类型映射。
/// 字段口径对齐后端 internal/panel 与 internal/pool 的 JSON 输出。
library;

double? _d(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int? _i(dynamic v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
bool _b(dynamic v) => v == true;
String? _s(dynamic v) => v is String && v.isNotEmpty ? v : null;
List<dynamic> _l(dynamic v) => v is List ? v : const [];

/// 上游平台（target）中文名，与 Web 面板 `lib/targets.ts` 保持一致。
/// 同时兼容账号的 realm（cn / global）。
String platformName(String? target) {
  if (target == null || target.isEmpty) return '—';
  if (target.contains(':')) {
    return switch (target) {
      'workbuddy:cn' => 'WorkBuddy 国内',
      'workbuddy:global' => 'WorkBuddy 国际',
      'traework:cn' => 'TraeWork 国内',
      'traecode:cn' => 'Trae Code 国内',
      'qoder:cn' => 'Qoder 国内',
      'qoder:global' => 'Qoder 国际',
      'raccoon:cn' => '商汤小浣熊 国内',
      _ => target,
    };
  }
  return switch (target) {
    'cn' => '国内',
    'global' => '国际',
    _ => target,
  };
}

/// 模型 id 前缀里的平台，如 `cn:xxx` → workbuddy:cn、`qoder:cn:xxx` → qoder:cn。
String modelTargetOf(String id) {
  for (final t in const [
    'workbuddy:cn',
    'workbuddy:global',
    'traework:cn',
    'traecode:cn',
    'qoder:cn',
    'qoder:global',
    'raccoon:cn',
  ]) {
    if (id.startsWith('$t:')) return t;
  }
  if (id.startsWith('cn:')) return 'workbuddy:cn';
  if (id.startsWith('global:')) return 'workbuddy:global';
  return '';
}

/// 积分计费单位所属平台：`workbuddy:credits` → WorkBuddy，`qoder:cn:credits` → Qoder 国内。
String creditUnitPlatform(String? unit) {
  if (unit == null || unit.isEmpty || unit == 'workbuddy:credits') return 'WorkBuddy';
  var target = unit;
  if (target.endsWith(':credits')) {
    target = target.substring(0, target.length - ':credits'.length);
  }
  if (target == 'workbuddy') return 'WorkBuddy';
  final name = platformName(target);
  return name == '—' || name.isEmpty ? target : name;
}

/// 积分计费单位中文名：`WorkBuddy 积分`、`TraeWork 国内积分`。
String creditUnitLabel(String? unit) {
  final p = creditUnitPlatform(unit);
  return p == 'WorkBuddy' ? 'WorkBuddy 积分' : '$p积分';
}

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

/// 模型级限额：该账号的某个模型暂时不可用（上游按模型限额 / 模型繁忙）。
class RateLimitedModel {
  final String model;
  final String kind;
  final String? until;
  final String? reason;

  const RateLimitedModel({
    required this.model,
    this.kind = '',
    this.until,
    this.reason,
  });

  factory RateLimitedModel.fromJson(Map<String, dynamic> j) => RateLimitedModel(
        model: _s(j['model']) ?? '',
        kind: _s(j['kind']) ?? '',
        until: _s(j['until']),
        reason: _s(j['reason']),
      );

  String get kindLabel => kind == 'model_unavailable' ? '模型不可用' : '模型限额';
}

/// 账号不接的模型（手动加的或上游拒绝后自动加的）。
class BlockedModel {
  final String model;
  final bool auto;
  final String? reason;
  final String? at;

  const BlockedModel({required this.model, this.auto = false, this.reason, this.at});

  factory BlockedModel.fromJson(Map<String, dynamic> j) => BlockedModel(
        model: _s(j['model']) ?? '',
        auto: _b(j['auto']),
        reason: _s(j['reason']),
        at: _s(j['at']),
      );
}

/// 测活结果（WorkBuddy 号与平台账号共用）。
class LivenessInfo {
  final String? at;
  final bool ok;
  final String model;
  final int status;
  final String? error;
  final int ttfbMs;
  final int durationMs;
  final int? promptTokens;
  final int? completionTokens;
  final bool scheduled;

  const LivenessInfo({
    this.at,
    this.ok = false,
    this.model = '',
    this.status = 0,
    this.error,
    this.ttfbMs = 0,
    this.durationMs = 0,
    this.promptTokens,
    this.completionTokens,
    this.scheduled = false,
  });

  factory LivenessInfo.fromJson(Map<String, dynamic> j) => LivenessInfo(
        at: _s(j['at']),
        ok: _b(j['ok']),
        model: _s(j['model']) ?? '',
        status: _i(j['status']) ?? 0,
        error: _s(j['error']),
        ttfbMs: _i(j['ttfb_ms']) ?? 0,
        durationMs: _i(j['duration_ms']) ?? 0,
        promptTokens: _i(j['prompt_tokens']),
        completionTokens: _i(j['completion_tokens']),
        scheduled: _b(j['scheduled']),
      );
}

/// 站点模式：值严格等于上游仓库名，作为 [Site.mode] 持久化。
enum SiteMode {
  panel('workbuddy2api-panel'),
  manager('workbuddy-manager');

  const SiteMode(this.value);
  final String value;

  String get label => value;

  /// 网页版入口路径：panel 为 `/panel`，manager 为根路径。
  String get webPath => this == panel ? '/panel' : '';

  /// 缺失 / 未知一律回落 panel，保证老站点零迁移。
  static SiteMode fromValue(String? v) => v == manager.value ? manager : panel;
}

class Account {
  final String uid;

  /// manager 写操作主键（对应上游 `file`），panel 恒为 null。
  final String? filename;
  final String? nickname;
  final String? note;
  final double? credits;
  final double? creditsTotal;
  final double? creditsExpiring;
  final String? creditsEarliestExpiry;
  final int? creditsEarliestRemaining;
  final bool cooling;
  final String? coolKind;
  final int? coolRemainingSec;
  final String? coolReason;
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
  final List<RateLimitedModel> rateLimitedModels;
  final List<BlockedModel> blockedModels;
  final LivenessInfo? lastLiveness;

  const Account({
    required this.uid,
    this.filename,
    this.nickname,
    this.note,
    this.credits,
    this.creditsTotal,
    this.creditsExpiring,
    this.creditsEarliestExpiry,
    this.creditsEarliestRemaining,
    this.cooling = false,
    this.coolKind,
    this.coolRemainingSec,
    this.coolReason,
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
    this.rateLimitedModels = const [],
    this.blockedModels = const [],
    this.lastLiveness,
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
        filename: _s(j['file']),
        nickname: _s(j['nickname']),
        note: _s(j['note']),
        credits: _d(j['credits']),
        creditsTotal: _d(j['credits_total']),
        creditsExpiring: _d(j['credits_expiring']),
        creditsEarliestExpiry: _s(j['credits_earliest_expiry']),
        creditsEarliestRemaining: _i(j['credits_earliest_remaining']),
        cooling: _b(j['cooling']),
        coolKind: _s(j['cool_kind']),
        coolRemainingSec: _i(j['cool_remaining_sec']),
        coolReason: _s(j['reason']),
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
        rateLimitedModels: _l(j['rate_limited_models'])
            .whereType<Map<String, dynamic>>()
            .map(RateLimitedModel.fromJson)
            .toList(),
        blockedModels: _l(j['blocked_models'])
            .map((e) => e is String ? BlockedModel(model: e) : e)
            .whereType<Map<String, dynamic>>()
            .map(BlockedModel.fromJson)
            .toList(),
        lastLiveness: j['last_liveness'] is Map<String, dynamic>
            ? LivenessInfo.fromJson(j['last_liveness'] as Map<String, dynamic>)
            : null,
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

  /// 总积分：与上游面板口径一致，排除已禁用账号。
  double get totalCredits => accounts
      .where((a) => !a.disabled)
      .fold(0, (s, a) => s + (a.credits ?? 0));

  /// 即将过期 / 已过期的积分合计（排除已禁用账号）。
  double get expiringCredits => accounts
      .where((a) => !a.disabled)
      .fold(0, (s, a) => s + (a.creditsExpiring ?? 0));

  /// 即将过期积分的账号，按最早到期时间升序。
  List<Account> get expiringAccounts {
    final list = accounts
        .where((a) => !a.disabled && (a.creditsExpiring ?? 0) > 0)
        .toList();
    list.sort((a, b) {
      final x = a.creditsEarliestExpiry ?? '9999';
      final y = b.creditsEarliestExpiry ?? '9999';
      return x.compareTo(y);
    });
    return list;
  }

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

/// 积分消耗聚合行：`credit_by_unit` / `credit_by_account` / `credit_by_model`。
/// 不同平台的积分计费单位不可相加，所以始终按 [unit] 分开统计。
class CreditUsage {
  final String key;
  final String? unit;
  final String? realm;
  final String? nickname;
  final String? rate;
  final int requests;
  final double credits;
  final int creditSamples;
  final int creditTokens;
  final double? creditsPer1m;
  final int cacheHitTokens;
  final int cacheMissTokens;

  const CreditUsage({
    required this.key,
    this.unit,
    this.realm,
    this.nickname,
    this.rate,
    this.requests = 0,
    this.credits = 0,
    this.creditSamples = 0,
    this.creditTokens = 0,
    this.creditsPer1m,
    this.cacheHitTokens = 0,
    this.cacheMissTokens = 0,
  });

  String get unitKey => (unit == null || unit!.isEmpty) ? 'workbuddy:credits' : unit!;

  String get unitPlatform => creditUnitPlatform(unitKey);

  String get unitLabel => creditUnitLabel(unitKey);

  String get displayName {
    if (nickname != null && nickname!.isNotEmpty) return nickname!;
    if (key.isEmpty) return '未命名';
    final k = key.contains(':') ? key.split(':').last : key;
    return k.length > 12 ? k.substring(0, 12) : k;
  }

  factory CreditUsage.fromJson(Map<String, dynamic> j) => CreditUsage(
        key: _s(j['key']) ?? _s(j['unit']) ?? '',
        unit: _s(j['unit']),
        realm: _s(j['realm']),
        nickname: _s(j['nickname']),
        rate: _s(j['rate']),
        requests: _i(j['requests']) ?? 0,
        credits: _d(j['credits']) ?? 0,
        creditSamples: _i(j['credit_samples']) ?? 0,
        creditTokens: _i(j['credit_tokens']) ?? 0,
        creditsPer1m: _d(j['credits_per_1m_tokens']),
        cacheHitTokens: _i(j['cache_hit_tokens']) ?? 0,
        cacheMissTokens: _i(j['cache_miss_tokens']) ?? 0,
      );
}

/// 解析一个聚合对象里的积分消耗：优先 `credit_by_unit`（多平台互不相加），
/// 旧版后端没有该字段时退回顶层 `credits` / `credit_samples`。
List<CreditUsage> _creditUnitsFromJson(Map<String, dynamic> j) {
  final listed = _l(j['credit_by_unit'])
      .whereType<Map<String, dynamic>>()
      .map(CreditUsage.fromJson)
      .toList();
  if (listed.isNotEmpty) return listed;
  final samples = _i(j['credit_samples']) ?? 0;
  final credits = _d(j['credits']) ?? 0;
  if (samples <= 0 && credits <= 0) return const [];
  final unit = _s(j['credit_unit']) ?? 'workbuddy:credits';
  return [
    CreditUsage(
      key: unit,
      unit: unit,
      requests: _i(j['requests']) ?? 0,
      credits: credits,
      creditSamples: samples,
      creditTokens: _i(j['credit_tokens']) ?? 0,
      creditsPer1m: _d(j['credits_per_1m_tokens']),
      cacheHitTokens: _i(j['cache_hit_tokens']) ?? 0,
      cacheMissTokens: _i(j['cache_miss_tokens']) ?? 0,
    ),
  ];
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
  final List<CreditUsage> creditUnits;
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
    this.creditUnits = const [],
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

  bool get hasCredit => creditUnits.isNotEmpty;

  int get creditSampleTotal =>
      creditUnits.isEmpty ? creditSamples : creditUnits.fold(0, (s, u) => s + u.creditSamples);

  /// 是否只有 WorkBuddy 一个计费单位（可把金额直接相加展示）。
  bool get singleUnit => creditUnits.length <= 1;

  factory UsageTotals.fromJson(Map<String, dynamic> j) => UsageTotals(
        requests: _i(j['requests']) ?? 0,
        errors: _i(j['errors']) ?? 0,
        promptTokens: _i(j['prompt_tokens']) ?? 0,
        completionTokens: _i(j['completion_tokens']) ?? 0,
        totalTokens: _i(j['total_tokens']) ?? 0,
        credits: _d(j['credits']) ?? 0,
        creditSamples: _i(j['credit_samples']) ?? 0,
        creditsPer1m: _d(j['credits_per_1m_tokens']),
        creditUnits: _creditUnitsFromJson(j),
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
  final List<CreditUsage> creditUnits;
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
    this.creditUnits = const [],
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
        creditUnits: _creditUnitsFromJson(j),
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
  final List<CreditUsage> creditByAccount;
  final List<CreditUsage> creditByModel;
  final int buckets;
  final String? generated;
  final String? since;
  final String? windowFrom;
  final String? windowTo;

  const UsageData({
    this.totals = UsageTotals.zero,
    this.byModel = const [],
    this.byAccount = const [],
    this.byKey = const [],
    this.series = const [],
    this.creditByAccount = const [],
    this.creditByModel = const [],
    this.buckets = 0,
    this.generated,
    this.since,
    this.windowFrom,
    this.windowTo,
  });

  static const empty = UsageData();

  /// 某个账号在当前区间的积分消耗（同一账号可能因计费单位不同出现多行）。
  List<CreditUsage> creditsForAccount(String uid) =>
      creditByAccount.where((c) => c.key == uid).toList();

  factory UsageData.fromJson(Map<String, dynamic> j) {
    List<UsageRow> rows(dynamic v) =>
        _l(v).whereType<Map<String, dynamic>>().map(UsageRow.fromJson).toList();
    List<CreditUsage> credits(dynamic v) =>
        _l(v).whereType<Map<String, dynamic>>().map(CreditUsage.fromJson).toList();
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
      creditByAccount: credits(j['credit_by_account']),
      creditByModel: credits(j['credit_by_model']),
      buckets: _i(j['buckets']) ?? 0,
      generated: _s(j['generated']),
      since: _s(j['since']),
      windowFrom: _s(j['window_from']),
      windowTo: _s(j['window_to']),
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

/// manager `GET /api/stats/realtime` 的实时运行状态快照。
/// panel 无此接口，由 [BackendAdapter.realtime] 默认实现抛 UnsupportedException。
class RealtimeStats {
  final bool available;
  final int clientInflight;
  final int inflight;
  final double rpm60;
  final double rpm5m;
  final double rpm3m;
  final int peakConcurrency;
  final int peakRpm;
  final int capacity;
  final int healthy;
  final int sticky;
  final List<double> rpmSeries;
  final List<double> concurrencySeries;

  /// 上游 `updated_at`（Unix 秒整数）。
  final int updatedAt;

  const RealtimeStats({
    this.available = false,
    this.clientInflight = 0,
    this.inflight = 0,
    this.rpm60 = 0,
    this.rpm5m = 0,
    this.rpm3m = 0,
    this.peakConcurrency = 0,
    this.peakRpm = 0,
    this.capacity = 0,
    this.healthy = 0,
    this.sticky = 0,
    this.rpmSeries = const [],
    this.concurrencySeries = const [],
    this.updatedAt = 0,
  });

  static const empty = RealtimeStats();

  factory RealtimeStats.fromJson(Map<String, dynamic> j) {
    final peaks = j['peaks'] is Map<String, dynamic>
        ? j['peaks'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final series = j['series'] is Map<String, dynamic>
        ? j['series'] as Map<String, dynamic>
        : const <String, dynamic>{};
    List<double> nums(dynamic v) =>
        _l(v).map(_d).whereType<double>().toList();
    return RealtimeStats(
      available: _b(j['available']),
      clientInflight: _i(j['client_inflight']) ?? 0,
      inflight: _i(j['inflight']) ?? 0,
      rpm60: _d(j['rpm_60']) ?? 0,
      rpm5m: _d(j['rpm_5m']) ?? 0,
      rpm3m: _d(j['rpm_3m']) ?? 0,
      peakConcurrency: _i(peaks['concurrency']) ?? 0,
      peakRpm: _i(peaks['rpm']) ?? 0,
      capacity: _i(j['capacity']) ?? 0,
      healthy: _i(j['healthy']) ?? 0,
      sticky: _i(j['sticky']) ?? 0,
      rpmSeries: nums(series['rpm']),
      concurrencySeries: nums(series['concurrency']),
      updatedAt: _i(j['updated_at']) ?? 0,
    );
  }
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
  final String? target;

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
    this.target,
  });

  String get displayName => name?.isNotEmpty == true ? name! : id;

  String get bareId => id.contains(':') ? id.split(':').last : id;

  /// 所属平台（优先用接口的 target 字段，老版本按 id 前缀推断）。
  String get targetId => (target != null && target!.isNotEmpty) ? target! : modelTargetOf(id);

  String get platformLabel => platformName(targetId.isEmpty ? null : targetId);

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
        target: _s(j['target']),
      );
}

class Site {
  final String id;
  String name;
  String baseUrl;

  /// 统一凭据字段：panel 的 api_key / manager 的 `wbt_` token / `wb_session=...`。
  String apiKey;

  /// [SiteMode.value]，缺省 `workbuddy2api-panel`（老站点零迁移）。
  String mode;

  /// `'bearer'` 或 `'cookie'`，缺省 `'bearer'`。
  String authType;

  Site({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    String? mode,
    String? authType,
  })  : mode = mode ?? SiteMode.panel.value,
        authType = authType ?? 'bearer';

  SiteMode get siteMode => SiteMode.fromValue(mode);
  bool get isManager => siteMode == SiteMode.manager;

  /// 不含明文凭据；凭据仍留在 `apikey_<site.id>` 的 KeyStore 键下。
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'mode': mode,
        'authType': authType,
      };

  factory Site.fromJson(Map<String, dynamic> j) => Site(
        id: _s(j['id']) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _s(j['name']) ?? '站点',
        baseUrl: _s(j['baseUrl']) ?? '',
        apiKey: _s(j['apiKey']) ?? '',
        mode: _s(j['mode']) ?? SiteMode.panel.value,
        authType: _s(j['authType']) ?? 'bearer',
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
  locks('模型限流', '当前被限流的模型'),
  expiry('积分到期', '即将过期积分与最早到期时间');

  const HomeSection(this.title, this.subtitle);
  final String title;
  final String subtitle;
}

// ---------------------------------------------------------------------------
// 平台账号（Trae / Qoder / 商汤小浣熊）：GET /panel/api/providers
// ---------------------------------------------------------------------------

class ProviderModel {
  final String id;
  final String name;
  final bool tools;
  final int? contextWindow;

  const ProviderModel({required this.id, this.name = '', this.tools = false, this.contextWindow});

  factory ProviderModel.fromJson(Map<String, dynamic> j) => ProviderModel(
        id: _s(j['id']) ?? '',
        name: _s(j['name']) ?? '',
        tools: _b(j['tools']),
        contextWindow: _i(j['context_window']),
      );
}

class ProviderQuotaPackage {
  final String name;
  final String unit;
  final double? total;
  final double? used;
  final bool unlimited;
  final String? startsAt;
  final String? endsAt;
  final String? expiresAt;

  const ProviderQuotaPackage({
    required this.name,
    this.unit = '',
    this.total,
    this.used,
    this.unlimited = false,
    this.startsAt,
    this.endsAt,
    this.expiresAt,
  });

  factory ProviderQuotaPackage.fromJson(Map<String, dynamic> j) => ProviderQuotaPackage(
        name: _s(j['name']) ?? '额度包',
        unit: _s(j['unit']) ?? '',
        total: _d(j['total']),
        used: _d(j['used']),
        unlimited: _b(j['unlimited']),
        startsAt: _s(j['starts_at']),
        endsAt: _s(j['ends_at']),
        expiresAt: _s(j['expires_at']),
      );
}

class ProviderQuotaSnapshot {
  final String? fetchedAt;
  final String unit;
  final double? balance;
  final double? used;
  final double? total;
  final bool exceeded;
  final String? expiresAt;
  final String? refreshAt;
  final List<ProviderQuotaPackage> packages;

  const ProviderQuotaSnapshot({
    this.fetchedAt,
    this.unit = '',
    this.balance,
    this.used,
    this.total,
    this.exceeded = false,
    this.expiresAt,
    this.refreshAt,
    this.packages = const [],
  });

  factory ProviderQuotaSnapshot.fromJson(Map<String, dynamic> j) => ProviderQuotaSnapshot(
        fetchedAt: _s(j['fetched_at']),
        unit: _s(j['unit']) ?? '',
        balance: _d(j['balance']),
        used: _d(j['used']),
        total: _d(j['total']),
        exceeded: _b(j['exceeded']),
        expiresAt: _s(j['expires_at']),
        refreshAt: _s(j['refresh_at']),
        packages: _l(j['packages'])
            .whereType<Map<String, dynamic>>()
            .map(ProviderQuotaPackage.fromJson)
            .toList(),
      );
}

class ProviderQuota {
  final ProviderQuotaSnapshot? snapshot;
  final String? checkedAt;
  final String? error;

  const ProviderQuota({this.snapshot, this.checkedAt, this.error});

  factory ProviderQuota.fromJson(Map<String, dynamic> j) => ProviderQuota(
        snapshot: j['snapshot'] is Map<String, dynamic>
            ? ProviderQuotaSnapshot.fromJson(j['snapshot'] as Map<String, dynamic>)
            : null,
        checkedAt: _s(j['checked_at']),
        error: _s(j['error']),
      );
}

class ProviderCheckin {
  final String? checkedAt;
  final String? day;
  final String status;
  final double? credits;
  final double? extraCredits;
  final String? unit;
  final String? message;

  const ProviderCheckin({
    this.checkedAt,
    this.day,
    this.status = '',
    this.credits,
    this.extraCredits,
    this.unit,
    this.message,
  });

  factory ProviderCheckin.fromJson(Map<String, dynamic> j) => ProviderCheckin(
        checkedAt: _s(j['checked_at']),
        day: _s(j['day']),
        status: _s(j['status']) ?? '',
        credits: _d(j['credits']),
        extraCredits: _d(j['extra_credits']),
        unit: _s(j['unit']),
        message: _s(j['message']),
      );

  String get statusLabel => switch (status) {
        'claimed' => '已签到',
        'already' => '今日已签',
        'unavailable' => '暂不可签',
        'failed' => '签到失败',
        _ => status.isEmpty ? '未签到' : status,
      };
}

class ProviderReward {
  final String status;
  final int? points;
  final String? source;
  final String? expireAt;
  final String? checkedAt;
  final String? message;

  const ProviderReward({
    this.status = '',
    this.points,
    this.source,
    this.expireAt,
    this.checkedAt,
    this.message,
  });

  factory ProviderReward.fromJson(Map<String, dynamic> j) => ProviderReward(
        status: _s(j['status']) ?? '',
        points: _i(j['points']),
        source: _s(j['source']),
        expireAt: _s(j['expire_at']),
        checkedAt: _s(j['checked_at']),
        message: _s(j['message']),
      );

  String get statusLabel => switch (status) {
        'granted' => '已领取${points != null ? ' +$points' : ''}',
        'already_granted' => '已领过',
        'failed' => '领取失败',
        _ => status,
      };
}

class ProviderAutoBlocked {
  final String model;
  final String? reason;
  final String? at;

  const ProviderAutoBlocked({required this.model, this.reason, this.at});

  factory ProviderAutoBlocked.fromJson(Map<String, dynamic> j) => ProviderAutoBlocked(
        model: _s(j['model']) ?? '',
        reason: _s(j['reason']),
        at: _s(j['at']),
      );
}

class ProviderAccount {
  final String id;
  final String name;
  final List<String> targets;
  final List<String> groups;
  final int priority;
  final bool disabled;
  final bool manualDisabled;
  final bool paused;
  final int inFlight;
  final String? coolUntil;
  final String? error;
  final List<ProviderModel> models;
  final bool validated;
  final LivenessInfo? lastLiveness;
  final ProviderCheckin? lastCheckin;
  final ProviderQuota? quota;
  final ProviderReward? mobileReward;
  final List<String> blockedModels;
  final List<ProviderAutoBlocked> autoBlockedModels;
  final String? livenessModel;

  const ProviderAccount({
    required this.id,
    this.name = '',
    this.targets = const [],
    this.groups = const [],
    this.priority = 0,
    this.disabled = false,
    this.manualDisabled = false,
    this.paused = false,
    this.inFlight = 0,
    this.coolUntil,
    this.error,
    this.models = const [],
    this.validated = false,
    this.lastLiveness,
    this.lastCheckin,
    this.quota,
    this.mobileReward,
    this.blockedModels = const [],
    this.autoBlockedModels = const [],
    this.livenessModel,
  });

  String get displayName => name.isNotEmpty ? name : (id.length > 12 ? id.substring(0, 12) : id);

  bool get cooling {
    final t = DateTime.tryParse(coolUntil ?? '');
    return t != null && t.year > 1 && t.isAfter(DateTime.now());
  }

  bool get isRaccoon => targets.any((t) => t.startsWith('raccoon:'));

  bool get supportsCheckin => targets.any((t) => t == 'traework:cn');

  String get statusLabel {
    if (disabled) return '已禁用';
    if (paused) return '已暂停';
    if (cooling) return '冷却中';
    if (error != null && error!.isNotEmpty) return '异常';
    return '正常';
  }

  String get statusKey {
    if (disabled) return 'disabled';
    if (paused) return 'paused';
    if (cooling) return 'cooling';
    if (error != null && error!.isNotEmpty) return 'error';
    return 'healthy';
  }

  String get platformLabel => targets.isEmpty
      ? '—'
      : targets.map(platformName).toSet().join(' / ');

  /// 额度摘要文字（余额 / 总额，或「未查询」）。
  String get quotaText {
    final q = quota?.snapshot;
    if (q == null) return '—';
    final unit = q.unit.isNotEmpty ? ' ${q.unit}' : '';
    if (q.balance != null && q.total != null) {
      return '${FmtLite.credit(q.balance)} / ${FmtLite.credit(q.total)}$unit';
    }
    if (q.balance != null) return '${FmtLite.credit(q.balance)}$unit';
    return '—';
  }

  factory ProviderAccount.fromJson(Map<String, dynamic> j) => ProviderAccount(
        id: _s(j['account_id']) ?? '',
        name: _s(j['name']) ?? '',
        targets: _l(j['targets']).whereType<String>().toList(),
        groups: _l(j['groups']).whereType<String>().toList(),
        priority: _i(j['priority']) ?? 0,
        disabled: _b(j['disabled']),
        manualDisabled: _b(j['manual_disabled']),
        paused: _b(j['paused']),
        inFlight: _i(j['in_flight']) ?? 0,
        coolUntil: _s(j['cool_until']),
        error: _s(j['error']),
        models: _l(j['models'])
            .whereType<Map<String, dynamic>>()
            .map(ProviderModel.fromJson)
            .toList(),
        validated: _b(j['validated']),
        lastLiveness: j['last_liveness'] is Map<String, dynamic>
            ? LivenessInfo.fromJson(j['last_liveness'] as Map<String, dynamic>)
            : null,
        lastCheckin: j['last_checkin'] is Map<String, dynamic>
            ? ProviderCheckin.fromJson(j['last_checkin'] as Map<String, dynamic>)
            : null,
        quota: j['quota'] is Map<String, dynamic>
            ? ProviderQuota.fromJson(j['quota'] as Map<String, dynamic>)
            : null,
        mobileReward: j['mobile_reward'] is Map<String, dynamic>
            ? ProviderReward.fromJson(j['mobile_reward'] as Map<String, dynamic>)
            : null,
        blockedModels: _l(j['blocked_models']).whereType<String>().toList(),
        autoBlockedModels: _l(j['auto_blocked_models'])
            .whereType<Map<String, dynamic>>()
            .map(ProviderAutoBlocked.fromJson)
            .toList(),
        livenessModel: _s(j['liveness_model']),
      );
}

class ProviderUsage {
  final String target;
  final String accountId;
  final String model;
  final int requests;
  final int failed;
  final int promptTokens;
  final int completionTokens;
  final double charge;
  final int chargeKnown;
  final int tokensKnown;
  final String unit;

  const ProviderUsage({
    required this.target,
    required this.accountId,
    required this.model,
    this.requests = 0,
    this.failed = 0,
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.charge = 0,
    this.chargeKnown = 0,
    this.tokensKnown = 0,
    this.unit = '',
  });

  int get totalTokens => promptTokens + completionTokens;

  factory ProviderUsage.fromJson(Map<String, dynamic> j) => ProviderUsage(
        target: _s(j['target']) ?? '',
        accountId: _s(j['account_id']) ?? '',
        model: _s(j['model']) ?? '',
        requests: _i(j['requests']) ?? 0,
        failed: _i(j['failed']) ?? 0,
        promptTokens: _i(j['prompt_tokens']) ?? 0,
        completionTokens: _i(j['completion_tokens']) ?? 0,
        charge: _d(j['charge']) ?? 0,
        chargeKnown: _i(j['charge_known']) ?? 0,
        tokensKnown: _i(j['tokens_known']) ?? 0,
        unit: _s(j['unit']) ?? '',
      );
}

class ProvidersData {
  final List<String> targets;
  final List<ProviderAccount> accounts;
  final List<ProviderUsage> usage;

  const ProvidersData({this.targets = const [], this.accounts = const [], this.usage = const []});

  static const empty = ProvidersData();

  /// 某个平台账号的历史累计用量（按模型 / 密钥分行）。
  List<ProviderUsage> usageForAccount(String accountId) =>
      usage.where((u) => u.accountId == accountId).toList();

  factory ProvidersData.fromJson(Map<String, dynamic> j) => ProvidersData(
        targets: _l(j['targets']).whereType<String>().toList(),
        accounts: _l(j['accounts'])
            .whereType<Map<String, dynamic>>()
            .map(ProviderAccount.fromJson)
            .toList(),
        usage: _l(j['usage']).whereType<Map<String, dynamic>>().map(ProviderUsage.fromJson).toList(),
      );
}

/// 轻量数字格式化，避免 models.dart 依赖 UI 层。
class FmtLite {
  static String credit(num? v) {
    if (v == null) return '—';
    final d = v.toDouble();
    if (d == d.roundToDouble()) return d.round().toString();
    var s = d.toStringAsFixed(2);
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return s;
  }
}

// ---------------------------------------------------------------------------
// 积分构成：GET /panel/api/packages
// ---------------------------------------------------------------------------

class CreditPackage {
  final String name;
  final int remain;
  final int used;
  final int size;
  final String? endTime;
  final int? expiresAtMs;
  final bool refresh;

  const CreditPackage({
    this.name = '',
    this.remain = 0,
    this.used = 0,
    this.size = 0,
    this.endTime,
    this.expiresAtMs,
    this.refresh = false,
  });

  DateTime? get expiresAt {
    if (expiresAtMs != null && expiresAtMs! > 0) {
      return DateTime.fromMillisecondsSinceEpoch(expiresAtMs!);
    }
    final raw = endTime;
    if (raw == null || raw.isEmpty) return null;
    final t = DateTime.tryParse(raw);
    if (t != null) return t;
    // 上游墙钟字符串形如 "2026-12-31 23:59:59"
    return DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  }

  int? get daysLeft {
    final t = expiresAt;
    if (t == null) return null;
    return t.difference(DateTime.now()).inDays;
  }

  factory CreditPackage.fromJson(Map<String, dynamic> j) => CreditPackage(
        name: _s(j['name']) ?? '积分包',
        remain: _i(j['remain']) ?? 0,
        used: _i(j['used']) ?? 0,
        size: _i(j['size']) ?? 0,
        endTime: _s(j['end_time']),
        expiresAtMs: _i(j['expires_at']),
        refresh: _b(j['refresh']),
      );
}

class PackageAccount {
  final String uid;
  final String? nickname;
  final String? realm;
  final int remain;
  final int size;
  final List<CreditPackage> packages;
  final String? error;

  const PackageAccount({
    required this.uid,
    this.nickname,
    this.realm,
    this.remain = 0,
    this.size = 0,
    this.packages = const [],
    this.error,
  });

  String get displayName {
    if (nickname != null && nickname!.isNotEmpty) return nickname!;
    return uid.length > 10 ? uid.substring(0, 10) : uid;
  }

  factory PackageAccount.fromJson(Map<String, dynamic> j) => PackageAccount(
        uid: _s(j['uid']) ?? '',
        nickname: _s(j['nickname']),
        realm: _s(j['realm']),
        remain: _i(j['remain']) ?? 0,
        size: _i(j['size']) ?? 0,
        packages: _l(j['packages'])
            .whereType<Map<String, dynamic>>()
            .map(CreditPackage.fromJson)
            .toList(),
        error: _s(j['error']),
      );
}

class PackagesData {
  final List<PackageAccount> accounts;
  const PackagesData({this.accounts = const []});
  static const empty = PackagesData();
  factory PackagesData.fromJson(Map<String, dynamic> j) => PackagesData(
        accounts: _l(j['accounts'])
            .whereType<Map<String, dynamic>>()
            .map(PackageAccount.fromJson)
            .toList(),
      );
}

// ---------------------------------------------------------------------------
// 积分流水：GET /panel/api/credit_log
// ---------------------------------------------------------------------------

class CreditEntry {
  final String time;
  final String uid;
  final String? nickname;
  final String? realm;
  final String source;
  final String? detail;
  final int credit;

  const CreditEntry({
    required this.time,
    required this.uid,
    this.nickname,
    this.realm,
    this.source = '',
    this.detail,
    this.credit = 0,
  });

  factory CreditEntry.fromJson(Map<String, dynamic> j) => CreditEntry(
        time: _s(j['t']) ?? '',
        uid: _s(j['uid']) ?? '',
        nickname: _s(j['nickname']),
        realm: _s(j['realm']),
        source: _s(j['source']) ?? '',
        detail: _s(j['detail']),
        credit: _i(j['credit']) ?? 0,
      );
}

class CreditSum {
  final String key;
  final int credit;
  final int count;

  const CreditSum({required this.key, this.credit = 0, this.count = 0});

  factory CreditSum.fromJson(Map<String, dynamic> j) => CreditSum(
        key: _s(j['key']) ?? '',
        credit: _i(j['credit']) ?? 0,
        count: _i(j['count']) ?? 0,
      );
}

class CreditLogData {
  final List<CreditEntry> entries;
  final int limit;
  final bool more;
  final int total;
  final int count;
  final List<CreditSum> bySource;
  final List<CreditSum> byAccount;

  const CreditLogData({
    this.entries = const [],
    this.limit = 200,
    this.more = false,
    this.total = 0,
    this.count = 0,
    this.bySource = const [],
    this.byAccount = const [],
  });

  static const empty = CreditLogData();

  factory CreditLogData.fromJson(Map<String, dynamic> j) => CreditLogData(
        entries: _l(j['entries'])
            .whereType<Map<String, dynamic>>()
            .map(CreditEntry.fromJson)
            .toList(),
        limit: _i(j['limit']) ?? 200,
        more: _b(j['more']),
        total: _i(j['total']) ?? 0,
        count: _i(j['count']) ?? 0,
        bySource: _l(j['by_source'])
            .whereType<Map<String, dynamic>>()
            .map(CreditSum.fromJson)
            .toList(),
        byAccount: _l(j['by_account'])
            .whereType<Map<String, dynamic>>()
            .map(CreditSum.fromJson)
            .toList(),
      );
}

// ---------------------------------------------------------------------------
// 运行日志：GET /panel/api/logs
// ---------------------------------------------------------------------------

class LogEntry {
  final String ts;
  final String ch;
  final String text;

  const LogEntry({this.ts = '', this.ch = '', this.text = ''});

  bool get isTask => ch == 'task';

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        ts: _s(j['ts']) ?? '',
        ch: _s(j['ch']) ?? '',
        text: _s(j['text']) ?? '',
      );
}
