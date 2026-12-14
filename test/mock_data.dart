import 'dart:math' as math;

import 'package:wb_panel/core/models.dart';

/// 截图 / 布局回归用的稳定示例数据（不参与打包）。
Overview mockOverview() {
  const names = [
    '阿岚·主力',
    '小柯·Pro',
    '备用号 A',
    '夜航',
    'Studio 04',
    '测试号',
    'Lin',
    '北辰',
    'Kite',
    'Mori',
    '企业共享',
    '旧号归档',
    '边角料',
    '临时号',
  ];
  final accounts = <Account>[];
  for (var i = 0; i < names.length; i++) {
    final cooling = i == 4 || i == 9;
    final paused = i == 12;
    final disabled = i == 11;
    accounts.add(Account(
      uid: 'uid_${(100000 + i * 137)}',
      nickname: names[i],
      note: i == 0 ? '主力' : null,
      credits: disabled ? 0 : 7200 + (i * 431) % 2600,
      creditsTotal: 12000 + i * 90,
      creditsExpiring: i == 2 ? 320 : (i == 0 ? 180 : null),
      creditsEarliestExpiry: i == 2 ? '2026-12-18T00:00:00Z' : (i == 0 ? '2026-12-21T00:00:00Z' : null),
      cooling: cooling,
      coolRemainingSec: cooling ? 420 + i * 60 : null,
      disabled: disabled,
      paused: paused,
      checkinDone: i % 3 == 0,
      successCount: 2600 - i * 90,
      errTotal: 18 + i * 7,
      lastSuccess: '2026-12-15T21:${(10 + i).toString().padLeft(2, '0')}:00Z',
      lastErr: i == 3 ? '11102 model unavailable' : null,
      consecutiveFails: i == 9 ? 2 : 0,
      inFlight: i < 2 ? 1 : 0,
      tokens: TokenUsage(
        requests: 2200 - i * 80,
        totalTokens: 86000000 - i * 4200000,
        promptTokens: 52000000 - i * 2100000,
        completionTokens: 34000000 - i * 2100000,
        lastModel: 'claude-sonnet-4-5',
        lastUsedAt: '2026-12-15T21:40:00Z',
      ),
      modelCosts: const [
        ModelCost(model: 'claude-sonnet-4-5', costPer1k: 0.52),
        ModelCost(model: 'gpt-5.1-codex', costPer1k: 0.31),
        ModelCost(model: 'gemini-2.5-pro', costPer1k: 0.18),
      ],
      enterprise: i == 10,
      priority: i == 10 ? 1 : 0,
      groups: i < 3 ? const ['主力池'] : const [],
      realm: 'cn',
      rateLimitedModels: i == 3
          ? const [RateLimitedModel(model: 'gpt-5.1-codex', kind: 'rate_limit', until: '2026-12-15T23:30:00Z')]
          : const [],
      blockedModels: i == 9
          ? const [BlockedModel(model: 'global:claude-opus-4.5', auto: true, reason: '11158')]
          : const [],
      lastLiveness: i < 6
          ? LivenessInfo(
              at: '2026-12-15T20:${(10 + i).toString().padLeft(2, '0')}:00Z',
              ok: i != 3,
              model: 'claude-sonnet-4-5',
              status: i == 3 ? 502 : 200,
              error: i == 3 ? 'upstream timeout' : null,
              ttfbMs: 420 + i * 35,
              durationMs: 1380 + i * 90,
            )
          : null,
    ));
  }

  return Overview(
    version: '2.4.1',
    uptimeSec: 362880,
    authRequired: true,
    redisMode: 'upstash',
    stickySessions: 6,
    total: 14,
    healthy: 10,
    cooling: 2,
    disabled: 1,
    paused: 1,
    proxyBlocked: 1,
    inFlightFull: 2,
    accounts: accounts,
    modelLocks: const [
      ModelLock(
        model: 'gpt-5.1-codex',
        realm: 'global',
        total: 12,
        servable: 3,
        locked: 9,
        state: 'partial',
        unlockAt: '2026-12-15T22:31:00Z',
      ),
      ModelLock(
        model: 'claude-opus-4.5',
        realm: 'cn',
        total: 10,
        servable: 0,
        locked: 10,
        state: 'locked',
        unlockAt: '2026-12-15T23:05:00Z',
      ),
    ],
  );
}

const _models = ['claude-sonnet-4-5', 'gpt-5.1-codex', 'gemini-2.5-pro', 'claude-opus-4.5'];
const _modelTotals = [72300000, 31200000, 14800000, 7900000];

UsageData mockToday() {
  final now = DateTime(2026, 12, 15, 22);
  final series = <UsagePoint>[];
  for (var h = 0; h <= 22; h++) {
    final wave = 0.35 + 0.65 * math.pow((h - 4) / 18, 2);
    series.add(UsagePoint(
      t: '2026-12-15T${h.toString().padLeft(2, '0')}',
      totalTokens: (4200000 * wave).round(),
      requests: (86 * wave).round(),
      errors: h % 7 == 0 ? 2 : 0,
    ));
  }

  return UsageData(
    totals: const UsageTotals(
      requests: 3842,
      errors: 46,
      promptTokens: 78600000,
      completionTokens: 49800000,
      totalTokens: 128400000,
      credits: 523.4,
      creditSamples: 3610,
      creditsPer1m: 4075.4,
      cacheHitTokens: 62000000,
      cacheMissTokens: 16600000,
      avgLatencyMs: 1840,
      avgTokensPerSecond: 42.6,
    ),
    byModel: [
      for (var i = 0; i < _models.length; i++)
        UsageRow(
          key: _models[i],
          requests: 1800 - i * 380,
          errors: 12 + i * 6,
          totalTokens: _modelTotals[i],
          credits: 320.0 - i * 62,
          creditsPer1m: 4400.0 - i * 300,
          avgLatencyMs: 1600.0 + i * 220,
        ),
    ],
    byAccount: [
      for (var i = 0; i < 6; i++)
        UsageRow(
          key: 'uid_${100000 + i * 137}',
          extra: ['阿岚·主力', '小柯·Pro', '备用号 A', '夜航', 'Studio 04', 'Lin'][i],
          requests: 980 - i * 120,
          errors: 4 + i * 2,
          totalTokens: 32000000 - i * 3800000,
          credits: 180.0 - i * 21,
        ),
    ],
    byKey: [
      const UsageRow(key: 'admin', extra: '管理员', requests: 2100, totalTokens: 76000000, credits: 310),
      const UsageRow(key: 'key_cli', extra: 'CLI 客户端', requests: 1200, totalTokens: 38000000, credits: 150),
      const UsageRow(key: 'key_app', extra: 'App 端', requests: 542, totalTokens: 14400000, credits: 63),
    ],
    series: series,
    buckets: 23,
    generated: '2026-12-15T22:10:00+08:00',
    since: '2026-09-16T00:00:00+08:00',
  );
}

UsageData mockWeek() {
  final series = <UsagePoint>[];
  for (var d = 0; d < 7; d++) {
    for (var h = 0; h < 24; h++) {
      final dayWave = 0.55 + 0.45 * math.sin((d / 7) * math.pi);
      final hourWave = 0.25 + 0.9 * math.pow((h - 3) / 20, 2).toDouble();
      series.add(UsagePoint(
        t: '2026-12-${(9 + d).toString().padLeft(2, '0')}T${h.toString().padLeft(2, '0')}',
        totalTokens: (5200000 * dayWave * hourWave).round(),
        requests: (110 * dayWave * hourWave).round(),
      ));
    }
  }

  return UsageData(
    totals: const UsageTotals(
      requests: 24860,
      errors: 312,
      promptTokens: 512000000,
      completionTokens: 318000000,
      totalTokens: 830000000,
      credits: 3420.6,
      creditSamples: 23800,
      creditsPer1m: 4121.2,
      cacheHitTokens: 402000000,
      cacheMissTokens: 110000000,
      avgLatencyMs: 1910,
      avgTokensPerSecond: 41.2,
    ),
    byModel: [
      for (var i = 0; i < _models.length; i++)
        UsageRow(
          key: _models[i],
          requests: 11800 - i * 2400,
          errors: 80 + i * 24,
          totalTokens: _modelTotals[i] * 7,
          credits: 2210.0 - i * 430,
        ),
    ],
    byAccount: mockToday().byAccount,
    byKey: mockToday().byKey,
    series: series,
    buckets: 168,
    generated: '2026-12-15T22:10:00+08:00',
  );
}

RequestMetrics mockMetrics() {
  const rows = [
    ('claude-sonnet-4-5', '阿岚·主力', 200, 'success', 1840, 4280, 0.52),
    ('gpt-5.1-codex', '小柯·Pro', 200, 'success', 2410, 8600, 0.31),
    ('claude-sonnet-4-5', '夜航', 200, 'success', 1520, 3120, 0.42),
    ('gemini-2.5-pro', 'Studio 04', 429, 'http_error', 480, 0, 0.0),
    ('claude-opus-4.5', '企业共享', 200, 'success', 6120, 12400, 1.28),
    ('gpt-5.1-codex', 'Mori', 200, 'interrupted', 3200, 2100, 0.18),
    ('claude-sonnet-4-5', '备用号 A', 200, 'success', 1680, 5260, 0.44),
    ('gemini-2.5-pro', 'Kite', 200, 'success', 1120, 2880, 0.16),
  ];

  final recent = <RequestEvent>[];
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i];
    recent.add(RequestEvent(
      time: '2026-12-15T22:${(9 - i).toString().padLeft(2, '0')}:21+08:00',
      requestId: 'req_8f2a${1000 + i}',
      account: r.$2,
      accountId: 'uid_${100000 + i * 137}',
      model: r.$1,
      status: r.$3,
      ok: r.$3 == 200,
      outcome: r.$4,
      durationMs: r.$5,
      ttfbMs: (r.$5 * 0.35).round(),
      promptTokens: r.$6 ~/ 3,
      completionTokens: r.$6 * 2 ~/ 3,
      totalTokens: r.$6,
      credit: r.$7,
      creditKnown: r.$7 > 0,
      cacheHitTokens: r.$6 * 3 ~/ 4,
      cacheMissTokens: r.$6 ~/ 4,
      clientIp: '116.24.${i + 12}.${40 + i}',
      userAgent: 'WorkBuddy/1.8.2 (Windows NT 10.0; Win64; x64)',
      apiKey: i.isEven ? '管理员' : 'CLI 客户端',
      error: r.$4 == 'http_error' ? 'upstream returned 429 (rate limited)' : null,
      target: 'workbuddy:cn',
    ));
  }

  return RequestMetrics(
    completed: 3842,
    inFlight: 2,
    succeeded: 3796,
    failed: 46,
    successRate: 98.8,
    avgDurationMs: 1840,
    recent: recent,
    startedAt: DateTime(2026, 12, 1),
  );
}

List<AiModel> mockModels() => const [
      AiModel(
        id: 'cn:claude-sonnet-4-5',
        name: 'Claude Sonnet 4.5',
        vendor: 'Anthropic',
        credits: '0.52',
        contextLength: 200000,
        maxOutputTokens: 64000,
        supportsImages: true,
        supportsTools: true,
        supportsReasoning: true,
        defaultEffort: 'medium',
        efforts: ['low', 'medium', 'high'],
      ),
      AiModel(
        id: 'global:gpt-5.1-codex',
        name: 'GPT-5.1 Codex',
        vendor: 'OpenAI',
        credits: '0.31',
        contextLength: 400000,
        supportsTools: true,
        supportsReasoning: true,
        defaultEffort: 'high',
      ),
      AiModel(
        id: 'cn:gemini-2.5-pro',
        name: 'Gemini 2.5 Pro',
        vendor: 'Google',
        credits: '0.18',
        contextLength: 1000000,
        supportsImages: true,
        supportsTools: true,
      ),
      AiModel(
        id: 'cn:claude-opus-4.5',
        name: 'Claude Opus 4.5',
        vendor: 'Anthropic',
        credits: '1.28',
        contextLength: 200000,
        supportsImages: true,
        supportsReasoning: true,
        enterpriseOnly: true,
      ),
      AiModel(
        id: 'cn:deepseek-v3.2',
        name: 'DeepSeek V3.2',
        vendor: 'DeepSeek',
        credits: '0.06',
        contextLength: 128000,
        supportsTools: true,
      ),
      AiModel(
        id: 'raccoon:cn:raccoon-coder-v2',
        name: '小浣熊 Coder V2',
        vendor: 'SenseTime',
        credits: '0.12',
        contextLength: 256000,
        supportsTools: true,
        supportsReasoning: true,
        target: 'raccoon:cn',
      ),
      AiModel(
        id: 'qoder:cn:qwen3-coder-plus',
        name: 'Qwen3 Coder Plus',
        vendor: 'Qoder',
        credits: '0.2',
        contextLength: 256000,
        supportsTools: true,
        target: 'qoder:cn',
      ),
    ];



ProvidersData mockProviders() {
  return ProvidersData(
    targets: const [
      'workbuddy:cn',
      'workbuddy:global',
      'traework:cn',
      'traecode:cn',
      'qoder:cn',
      'qoder:global',
      'raccoon:cn',
    ],
    accounts: [
      ProviderAccount(
        id: 'trae_9f2a81c4',
        name: 'TraeWork 主号',
        targets: const ['traework:cn'],
        groups: const ['主力'],
        priority: 0,
        models: const [
          ProviderModel(id: 'doubao-seed-code', name: 'Doubao Seed Code', tools: true, contextWindow: 256000),
          ProviderModel(id: 'deepseek-v3.2', name: 'DeepSeek V3.2', tools: true, contextWindow: 128000),
          ProviderModel(id: 'kimi-k2', name: 'Kimi K2', tools: true, contextWindow: 128000),
        ],
        validated: true,
        livenessModel: 'deepseek-v3.2',
        lastLiveness: const LivenessInfo(
          at: '2026-12-15T20:40:00Z',
          ok: true,
          model: 'deepseek-v3.2',
          status: 200,
          ttfbMs: 380,
          durationMs: 1420,
          promptTokens: 12,
          completionTokens: 28,
        ),
        lastCheckin: const ProviderCheckin(
          checkedAt: '2026-12-15T09:02:00Z',
          day: '2026-12-15',
          status: 'claimed',
          credits: 100,
          extraCredits: 20,
          unit: '积分',
        ),
        quota: const ProviderQuota(
          checkedAt: '2026-12-15T21:55:00Z',
          snapshot: ProviderQuotaSnapshot(
            fetchedAt: '2026-12-15T21:55:00Z',
            unit: '积分',
            balance: 320,
            used: 180,
            total: 500,
            expiresAt: '2027-01-01T00:00:00Z',
            packages: [
              ProviderQuotaPackage(name: '每日签到包', unit: '积分', total: 200, used: 120),
              ProviderQuotaPackage(name: '活动奖励包', unit: '积分', total: 300, used: 60),
            ],
          ),
        ),
      ),
      ProviderAccount(
        id: 'qoder_71bd0e20',
        name: 'Qoder 团队号',
        targets: const ['qoder:cn', 'qoder:global'],
        groups: const ['主力'],
        priority: 1,
        models: const [
          ProviderModel(id: 'qwen3-coder-plus', name: 'Qwen3 Coder Plus', tools: true, contextWindow: 256000),
          ProviderModel(id: 'qwen3-coder-flash', name: 'Qwen3 Coder Flash', tools: false, contextWindow: 128000),
        ],
        validated: true,
        livenessModel: 'qwen3-coder-flash',
        lastLiveness: const LivenessInfo(
          at: '2026-12-15T19:10:00Z',
          ok: true,
          model: 'qwen3-coder-flash',
          status: 200,
          ttfbMs: 260,
          durationMs: 980,
        ),
      ),
      ProviderAccount(
        id: 'raccoon_5c0a6be3',
        name: '小浣熊 A',
        targets: const ['raccoon:cn'],
        groups: const ['试验'],
        priority: 0,
        models: const [
          ProviderModel(id: 'raccoon-coder-v2', name: '小浣熊 Coder V2', tools: true, contextWindow: 256000),
          ProviderModel(id: 'raccoon-chat', name: '小浣熊对话', tools: false, contextWindow: 128000),
        ],
        validated: true,
        lastLiveness: const LivenessInfo(
          at: '2026-12-15T18:30:00Z',
          ok: true,
          model: 'raccoon-coder-v2',
          status: 200,
          ttfbMs: 310,
          durationMs: 1150,
        ),
        quota: const ProviderQuota(
          checkedAt: '2026-12-15T21:40:00Z',
          snapshot: ProviderQuotaSnapshot(
            fetchedAt: '2026-12-15T21:40:00Z',
            unit: '积分',
            balance: 1280,
            used: 1720,
            total: 3000,
            packages: [
              ProviderQuotaPackage(name: '桌面端首登奖励', unit: '积分', total: 3000, used: 1720),
            ],
          ),
        ),
        mobileReward: const ProviderReward(
          status: 'granted',
          points: 3000,
          source: 'mobile_login',
          checkedAt: '2026-12-15T12:20:00Z',
          message: '移动端登录奖励 +3000',
        ),
      ),
      ProviderAccount(
        id: 'traecode_44e1a90f',
        name: 'Trae Code 备用',
        targets: const ['traecode:cn'],
        groups: const [],
        paused: true,
        models: const [
          ProviderModel(id: 'doubao-seed-code', name: 'Doubao Seed Code', tools: true, contextWindow: 256000),
        ],
        lastCheckin: const ProviderCheckin(
          checkedAt: '2026-12-14T09:00:00Z',
          day: '2026-12-14',
          status: 'already',
        ),
      ),
    ],
    usage: const [
      ProviderUsage(
        target: 'traework:cn',
        accountId: 'trae_9f2a81c4',
        model: 'deepseek-v3.2',
        requests: 1820,
        failed: 12,
        promptTokens: 42000000,
        completionTokens: 12000000,
        charge: 86.4,
        unit: '积分',
      ),
    ],
  );
}

PackagesData mockPackages() {
  final now = DateTime.now();
  String iso(int days) => now.add(Duration(days: days)).toUtc().toIso8601String();
  return PackagesData(accounts: [
    PackageAccount(
      uid: 'uid_100000',
      nickname: '阿岚·主力',
      realm: 'cn',
      remain: 8940,
      size: 12000,
      packages: [
        CreditPackage(name: '每日签到包', remain: 420, used: 580, size: 1000, endTime: iso(2), expiresAtMs: now.add(const Duration(days: 2)).millisecondsSinceEpoch),
        CreditPackage(name: '活动奖励包', remain: 2520, used: 2480, size: 5000, expiresAtMs: now.add(const Duration(days: 6)).millisecondsSinceEpoch),
        CreditPackage(name: '月度订阅包', remain: 6000, used: 0, size: 6000, expiresAtMs: now.add(const Duration(days: 26)).millisecondsSinceEpoch, refresh: true),
      ],
    ),
    PackageAccount(
      uid: 'uid_100137',
      nickname: '小柯·Pro',
      realm: 'global',
      remain: 5210,
      size: 8000,
      packages: [
        CreditPackage(name: '首登赠送', remain: 1210, used: 2790, size: 4000, expiresAtMs: now.add(const Duration(days: 12)).millisecondsSinceEpoch),
        CreditPackage(name: '团队共享包', remain: 4000, used: 0, size: 4000, endTime: iso(29), expiresAtMs: now.add(const Duration(days: 29)).millisecondsSinceEpoch),
      ],
    ),
    PackageAccount(
      uid: 'uid_100274',
      nickname: '备用号 A',
      realm: 'cn',
      remain: 1760,
      size: 2000,
      packages: [
        CreditPackage(
          name: '每日签到包',
          remain: 320,
          used: 180,
          size: 500,
          expiresAtMs: now.add(const Duration(days: 1)).millisecondsSinceEpoch,
        ),
      ],
    ),
    PackageAccount(
      uid: 'uid_100548',
      nickname: '企业共享号',
      realm: 'cn',
      remain: 0,
      size: 0,
      error: '上游超时：context deadline exceeded',
    ),
  ]);
}

CreditLogData mockCreditLog() {
  final now = DateTime.now();
  String ago(int hours) => now.subtract(Duration(hours: hours)).toUtc().toIso8601String();
  final entries = [
    CreditEntry(time: ago(1), uid: 'uid_100000', nickname: '阿岚·主力', realm: 'cn', source: 'checkin', credit: 100),
    CreditEntry(time: ago(3), uid: 'uid_100137', nickname: '小柯·Pro', realm: 'global', source: 'checkin', credit: 100),
    CreditEntry(time: ago(7), uid: 'uid_100274', nickname: '备用号 A', realm: 'cn', source: 'task', detail: 'daily_chat_5', credit: 60),
    CreditEntry(time: ago(12), uid: 'uid_100000', nickname: '阿岚·主力', realm: 'cn', source: 'travel', detail: '旅行归来', credit: 80),
    CreditEntry(time: ago(20), uid: 'uid_100137', nickname: '小柯·Pro', realm: 'global', source: 'redeem', detail: '7d', credit: 50),
    CreditEntry(time: ago(26), uid: 'uid_100000', nickname: '阿岚·主力', realm: 'cn', source: 'task', detail: 'growth_level_3', credit: 150),
    CreditEntry(time: ago(30), uid: 'uid_100274', nickname: '备用号 A', realm: 'cn', source: 'gift', detail: '新手礼包', credit: 500),
    CreditEntry(time: ago(44), uid: 'uid_100137', nickname: '小柯·Pro', realm: 'global', source: 'compensation', detail: '故障补偿', credit: 200),
  ];
  return CreditLogData(
    entries: entries,
    limit: 200,
    total: entries.fold(0, (s, e) => s + e.credit),
    count: entries.length,
    bySource: const [
      CreditSum(key: 'checkin', credit: 200, count: 2),
      CreditSum(key: 'task', credit: 210, count: 2),
      CreditSum(key: 'gift', credit: 500, count: 1),
      CreditSum(key: 'compensation', credit: 200, count: 1),
      CreditSum(key: 'travel', credit: 80, count: 1),
      CreditSum(key: 'redeem', credit: 50, count: 1),
    ],
    byAccount: const [
      CreditSum(key: 'uid_100000', credit: 330, count: 3),
      CreditSum(key: 'uid_100137', credit: 350, count: 3),
      CreditSum(key: 'uid_100274', credit: 560, count: 2),
    ],
  );
}

List<LogEntry> mockLogs() {
  final now = DateTime.now();
  String ago(int minutes) => now.subtract(Duration(minutes: minutes)).toUtc().toIso8601String();
  return [
    LogEntry(ts: ago(1), ch: 'task', text: '[签到] 阿岚·主力 签到成功，+100 积分'),
    LogEntry(ts: ago(4), ch: 'task', text: '[签到] 小柯·Pro 今日已签到，跳过'),
    LogEntry(ts: ago(9), ch: 'sys', text: 'scheduler: 余额后台刷新每 5m0s（暂停中显示 0s）'),
    LogEntry(ts: ago(16), ch: 'sys', text: 'WARN 账号 uid_100411 触发模型级限流 gpt-5.1-codex，冷却 300s'),
    LogEntry(ts: ago(22), ch: 'task', text: '[旅行] 小浣熊 A 派出成功，预计 8 小时后归来'),
    LogEntry(ts: ago(35), ch: 'task', text: '[保活] 刷新 TraeWork 主号 令牌失败：请稍后重试？error=invalid_grant'),
    LogEntry(ts: ago(48), ch: 'sys', text: 'panel: 平台账号 小浣熊 A 领取移动分 +3000'),
    LogEntry(ts: ago(66), ch: 'task', text: '[刷新额度] 共 6 个账号，成功 5 个，失败 1 个'),
    LogEntry(ts: ago(90), ch: 'sys', text: 'ERROR 上游连接失败：dial tcp 203.0.113.8:443: i/o timeout'),
    LogEntry(ts: ago(120), ch: 'task', text: '[测活] 全部测活完成：11 成功 / 0 失败'),
  ];
}
