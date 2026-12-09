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
      creditsExpiring: i == 2 ? 320 : null,
      cooling: cooling,
      coolRemainingSec: cooling ? 420 + i * 60 : null,
      disabled: disabled,
      paused: paused,
      checkinDone: i % 3 == 0,
      successCount: 2600 - i * 90,
      errTotal: 18 + i * 7,
      lastSuccess: '2026-12-09T21:${(10 + i).toString().padLeft(2, '0')}:00Z',
      lastErr: i == 3 ? '11102 model unavailable' : null,
      consecutiveFails: i == 9 ? 2 : 0,
      inFlight: i < 2 ? 1 : 0,
      tokens: TokenUsage(
        requests: 2200 - i * 80,
        totalTokens: 86000000 - i * 4200000,
        promptTokens: 52000000 - i * 2100000,
        completionTokens: 34000000 - i * 2100000,
        lastModel: 'claude-sonnet-4-5',
        lastUsedAt: '2026-12-09T21:40:00Z',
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
        unlockAt: '2026-12-09T22:31:00Z',
      ),
      ModelLock(
        model: 'claude-opus-4.5',
        realm: 'cn',
        total: 10,
        servable: 0,
        locked: 10,
        state: 'locked',
        unlockAt: '2026-12-09T23:05:00Z',
      ),
    ],
  );
}

const _models = ['claude-sonnet-4-5', 'gpt-5.1-codex', 'gemini-2.5-pro', 'claude-opus-4.5'];
const _modelTotals = [72300000, 31200000, 14800000, 7900000];

UsageData mockToday() {
  final now = DateTime(2026, 12, 9, 22);
  final series = <UsagePoint>[];
  for (var h = 0; h <= 22; h++) {
    final wave = 0.35 + 0.65 * math.pow((h - 4) / 18, 2);
    series.add(UsagePoint(
      t: '2026-12-09T${h.toString().padLeft(2, '0')}',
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
    generated: '2026-12-09T22:10:00+08:00',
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
        t: '2026-12-0${3 + d}T${h.toString().padLeft(2, '0')}',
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
    generated: '2026-12-09T22:10:00+08:00',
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
      time: '2026-12-09T22:${(9 - i).toString().padLeft(2, '0')}:21+08:00',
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
    ];
