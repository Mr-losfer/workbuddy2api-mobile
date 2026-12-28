import 'package:flutter_test/flutter_test.dart';
import 'package:wb_panel/core/format.dart';
import 'package:wb_panel/core/models.dart';

/// 用上游 1.16.0-beta.14 的真实字段形状做解析回归，不依赖网络。
void main() {
  group('平台中文名', () {
    test('覆盖新增的商汤小浣熊与各平台', () {
      expect(platformName('raccoon:cn'), '商汤小浣熊 国内');
      expect(platformName('qoder:global'), 'Qoder 国际');
      expect(platformName('traework:cn'), 'TraeWork 国内');
      expect(platformName('cn'), '国内');
      expect(platformName('global'), '国际');
      expect(platformName(null), '—');
    });

    test('从模型 id 推断平台', () {
      expect(modelTargetOf('cn:claude-sonnet-4-5'), 'workbuddy:cn');
      expect(modelTargetOf('global:gpt-5.1-codex'), 'workbuddy:global');
      expect(modelTargetOf('raccoon:cn:raccoon-coder-v2'), 'raccoon:cn');
      expect(modelTargetOf('qoder:cn:qwen3-coder-plus'), 'qoder:cn');
      expect(modelTargetOf('unknown-model'), '');
    });
  });

  test('Fmt.parseTime 兼容 10~13 位 Unix 时间戳与 Go 零值', () {
    final sec = DateTime.utc(2026, 12, 20, 10).millisecondsSinceEpoch ~/ 1000;
    final ms = DateTime.utc(2026, 12, 20, 10).millisecondsSinceEpoch;
    for (final raw in [sec, '$sec', ms, '$ms']) {
      expect(Fmt.parseTime('$raw')?.toUtc(), DateTime.utc(2026, 12, 20, 10));
    }
    expect(Fmt.parseTime('0001-01-01T00:00:00Z'), isNull);
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 30;
    expect(Fmt.time('$nowSec'), matches(r'^\d{2}:\d{2}$'));
    expect(Fmt.ago('$nowSec'), '刚刚');
  });

  test('Account 解析模型级限额、到期、屏蔽与测活字段', () {
    final a = Account.fromJson({
      'uid': 'uid_1',
      'nickname': '主号',
      'note': '备注名',
      'credits': 1200,
      'credits_total': 5000,
      'credits_expiring': 320,
      'credits_earliest_expiry': '2026-12-18T00:00:00Z',
      'credits_earliest_remaining': 3,
      'cooling': true,
      'cool_kind': 'rate_limit',
      'cool_remaining_sec': 300,
      'reason': '模型限额 6004',
      'paused': false,
      'disabled': false,
      'rate_limited_models': [
        {'model': 'gpt-5.1-codex', 'kind': 'rate_limit', 'until': '2026-12-15T23:00:00Z'},
        {'model': 'claude-opus-4.5', 'kind': 'model_unavailable'},
      ],
      'blocked_models': [
        {'model': 'gemini-2.5-pro', 'auto': true, 'reason': '11158', 'at': '2026-12-14T10:00:00Z'},
      ],
      'last_liveness': {
        'at': '2026-12-15T20:00:00Z',
        'ok': true,
        'model': 'claude-sonnet-4-5',
        'status': 200,
        'ttfb_ms': 420,
        'duration_ms': 1380,
      },
    });

    expect(a.displayName, '备注名');
    expect(a.creditsExpiring, 320);
    expect(a.creditsEarliestExpiry, isNotNull);
    expect(a.coolReason, '模型限额 6004');
    expect(a.rateLimitedModels, hasLength(2));
    expect(a.rateLimitedModels.first.kindLabel, '模型限额');
    expect(a.rateLimitedModels.last.kindLabel, '模型不可用');
    expect(a.blockedModels, hasLength(1));
    expect(a.blockedModels.single.model, 'gemini-2.5-pro');
    expect(a.blockedModels.single.auto, isTrue);
    expect(a.lastLiveness?.ok, isTrue);
    expect(a.lastLiveness?.durationMs, 1380);
  });

  test('Overview 积分合计与临期账号排除已禁用', () {
    final o = Overview.fromJson({
      'version': '1.16.0-beta.14',
      'total': 3,
      'accounts': [
        {'uid': 'a', 'disabled': false, 'credits': 100, 'credits_expiring': 20, 'credits_earliest_expiry': '2026-12-24T00:00:00Z'},
        {'uid': 'b', 'disabled': false, 'credits': 50, 'credits_expiring': 30, 'credits_earliest_expiry': '2026-12-17T00:00:00Z'},
        {'uid': 'c', 'disabled': true, 'credits': 999, 'credits_expiring': 500, 'credits_earliest_expiry': '2026-12-16T00:00:00Z'},
      ],
    });
    expect(o.totalCredits, 150);
    expect(o.expiringCredits, 50);
    expect(o.expiringAccounts.map((e) => e.uid).toList(), ['b', 'a']);
  });

  test('ProviderAccount 解析商汤小浣熊（额度、移动分、签到、测活）', () {
    final p = ProviderAccount.fromJson({
      'account_id': 'raccoon_1',
      'name': '小浣熊 A',
      'targets': ['raccoon:cn'],
      'groups': ['试验'],
      'priority': 2,
      'disabled': false,
      'paused': false,
      'in_flight': 1,
      'models': [
        {'id': 'raccoon-coder-v2', 'name': '小浣熊 Coder V2', 'tools': true, 'context_window': 256000},
      ],
      'validated': true,
      'blocked_models': ['raccoon-chat'],
      'auto_blocked_models': [
        {'model': 'raccoon-x', 'reason': '10404', 'at': '2026-12-14T10:00:00Z'},
      ],
      'last_liveness': {
        'at': '2026-12-15T18:30:00Z',
        'ok': true,
        'model': 'raccoon-coder-v2',
        'status': 200,
        'ttfb_ms': 310,
        'duration_ms': 1150,
      },
      'quota': {
        'checked_at': '2026-12-15T21:40:00Z',
        'snapshot': {
          'fetched_at': '2026-12-15T21:40:00Z',
          'unit': '积分',
          'balance': 1280,
          'used': 1720,
          'total': 3000,
          'packages': [
            {'name': '桌面端首登奖励', 'unit': '积分', 'total': 3000, 'used': 1720},
          ],
        },
      },
      'mobile_reward': {
        'status': 'granted',
        'points': 3000,
        'source': 'mobile_login',
        'checked_at': '2026-12-15T12:20:00Z',
        'message': '移动端登录奖励 +3000',
      },
    });

    expect(p.displayName, '小浣熊 A');
    expect(p.isRaccoon, isTrue);
    expect(p.supportsCheckin, isFalse);
    expect(p.platformLabel, '商汤小浣熊 国内');
    expect(p.statusKey, 'healthy');
    expect(p.quotaText, '1280 / 3000 积分');
    expect(p.mobileReward?.statusLabel, '已领取 +3000');
    expect(p.quota?.snapshot?.packages.single.name, '桌面端首登奖励');
    expect(p.autoBlockedModels.single.model, 'raccoon-x');
    expect(p.lastLiveness?.ok, isTrue);
  });

  test('ProviderAccount 状态判定与 TraeWork 签到支持', () {
    final trae = ProviderAccount.fromJson({
      'account_id': 'trae_1',
      'name': 'Trae',
      'targets': ['traework:cn'],
      'last_checkin': {'status': 'claimed', 'credits': 100, 'checked_at': '2026-12-15T09:00:00Z'},
      'quota': {'error': '上游超时', 'checked_at': '2026-12-15T21:00:00Z'},
    });
    expect(trae.supportsCheckin, isTrue);
    expect(trae.quotaText, '—');
    expect(trae.statusKey, 'healthy');
    expect(trae.lastCheckin?.statusLabel, '已签到');

    final cooling = ProviderAccount.fromJson({
      'account_id': 'x',
      'targets': ['qoder:cn'],
      'cool_until': DateTime.now().add(const Duration(minutes: 5)).toUtc().toIso8601String(),
    });
    expect(cooling.cooling, isTrue);
    expect(cooling.statusLabel, '冷却中');

    final disabled = ProviderAccount.fromJson({'account_id': 'y', 'disabled': true});
    expect(disabled.statusLabel, '已禁用');
  });

  test('ProvidersData 解析 targets / usage', () {
    final d = ProvidersData.fromJson({
      'targets': ['workbuddy:cn', 'raccoon:cn'],
      'accounts': [],
      'usage': [
        {
          'target': 'traework:cn',
          'account_id': 'trae_1',
          'model': 'deepseek-v3.2',
          'requests': 10,
          'failed': 1,
          'prompt_tokens': 100,
          'completion_tokens': 20,
          'charge': 1.5,
          'unit': '积分',
        },
      ],
    });
    expect(d.targets, contains('raccoon:cn'));
    expect(d.usage.single.totalTokens, 120);
    expect(d.usage.single.charge, 1.5);
  });

  test('PackagesData 解析积分包与到期天数', () {
    final data = PackagesData.fromJson({
      'accounts': [
        {
          'uid': 'uid_1',
          'nickname': '主号',
          'realm': 'cn',
          'remain': 500,
          'size': 1000,
          'packages': [
            {'name': '每日签到包', 'remain': 100, 'used': 400, 'size': 500, 'end_time': '2026-12-31 23:59:59', 'refresh': true},
            {'name': '活动包', 'remain': 400, 'used': 100, 'size': 500, 'expires_at': 1798000000000},
          ],
        },
        {'uid': 'uid_2', 'error': '上游超时'},
      ],
    });
    final a = data.accounts.first;
    expect(a.displayName, '主号');
    expect(a.packages, hasLength(2));
    expect(a.packages.first.refresh, isTrue);
    expect(a.packages.first.expiresAt, DateTime(2026, 12, 31, 23, 59, 59));
    expect(a.packages.last.expiresAt, isNotNull);
    expect(data.accounts.last.error, '上游超时');
  });

  test('CreditLogData 解析流水与来源汇总', () {
    final d = CreditLogData.fromJson({
      'entries': [
        {'t': '2026-12-15T09:00:00+08:00', 'uid': 'u1', 'nickname': '主号', 'realm': 'cn', 'source': 'checkin', 'credit': 100},
        {'t': '2026-12-14T09:00:00+08:00', 'uid': 'u1', 'source': 'task', 'detail': 'daily_chat_5', 'credit': 60},
      ],
      'limit': 200,
      'more': false,
      'total': 160,
      'count': 2,
      'by_source': [
        {'key': 'checkin', 'credit': 100, 'count': 1},
        {'key': 'task', 'credit': 60, 'count': 1},
      ],
      'by_account': [
        {'key': 'u1', 'credit': 160, 'count': 2},
      ],
    });
    expect(d.entries, hasLength(2));
    expect(d.total, 160);
    expect(d.count, 2);
    expect(d.bySource.first.key, 'checkin');
    expect(d.bySource.last.credit, 60);
  });

  test('LogEntry 与 AiModel target 解析', () {
    final e = LogEntry.fromJson({'ts': '2026-12-15T05:47:30+08:00', 'ch': 'task', 'text': '签到成功'});
    expect(e.isTask, isTrue);
    expect(e.text, '签到成功');

    final m = AiModel.fromJson({
      'id': 'raccoon:cn:raccoon-coder-v2',
      'name': '小浣熊 Coder V2',
      'target': 'raccoon:cn',
      'supports_tool_call': true,
    });
    expect(m.targetId, 'raccoon:cn');
    expect(m.platformLabel, '商汤小浣熊 国内');
    final legacy = AiModel.fromJson({'id': 'cn:claude-sonnet-4-5'});
    expect(legacy.platformLabel, 'WorkBuddy 国内');
  });

  test('多站点模式 SiteMode/Site/Account.filename 解析与零迁移缺省', () {
    expect(SiteMode.fromValue(null), SiteMode.panel);
    expect(SiteMode.fromValue(''), SiteMode.panel);
    expect(SiteMode.fromValue('unknown'), SiteMode.panel);
    expect(SiteMode.panel.value, 'workbuddy2api-panel');
    expect(SiteMode.manager.value, 'workbuddy-manager');
    expect(SiteMode.panel.webPath, '/panel');
    expect(SiteMode.manager.webPath, '');
    expect(SiteMode.panel.label, 'workbuddy2api-panel');

    final legacy = Site.fromJson({'id': 'old', 'name': '老站', 'baseUrl': 'https://a.com'});
    expect(legacy.mode, 'workbuddy2api-panel');
    expect(legacy.authType, 'bearer');
    expect(legacy.siteMode, SiteMode.panel);
    expect(legacy.isManager, isFalse);
    expect(legacy.toJson()['mode'], 'workbuddy2api-panel');
    expect(legacy.toJson()['authType'], 'bearer');

    final manager = Site.fromJson({
      'id': 'm1',
      'name': '管理站',
      'baseUrl': 'https://m.com',
      'mode': 'workbuddy-manager',
      'authType': 'cookie',
    });
    expect(manager.siteMode, SiteMode.manager);
    expect(manager.isManager, isTrue);
    expect(manager.mode, 'workbuddy-manager');
    expect(manager.authType, 'cookie');
    expect(manager.toJson()['mode'], 'workbuddy-manager');
    expect(manager.toJson()['authType'], 'cookie');

    final a = Account.fromJson({'uid': 'u1', 'file': 'workbuddy-x.json'});
    expect(a.filename, 'workbuddy-x.json');
    expect(Account.fromJson({'uid': 'u1'}).filename, isNull);
  });

  group('积分消耗解析', () {
    test('多平台 credit_by_unit 不强行相加', () {
      final t = UsageTotals.fromJson({
        'requests': 100,
        'credits': 0,
        'credit_samples': 0,
        'credit_by_unit': [
          {
            'unit': 'workbuddy:credits',
            'key': 'workbuddy:credits',
            'requests': 80,
            'credits': 52.5,
            'credit_samples': 80,
            'credit_tokens': 1000000,
            'credits_per_1m_tokens': 52.5,
          },
          {
            'unit': 'traework:cn:credits',
            'key': 'traework:cn:credits',
            'requests': 20,
            'credits': 8.4,
            'credit_samples': 20,
            'credit_tokens': 200000,
            'credits_per_1m_tokens': 42,
          },
        ],
      });
      expect(t.hasCredit, isTrue);
      expect(t.singleUnit, isFalse);
      expect(t.creditUnits, hasLength(2));
      expect(t.creditUnits.first.unitLabel, 'WorkBuddy 积分');
      expect(t.creditUnits.last.unitLabel, 'TraeWork 国内积分');
      expect(t.creditSampleTotal, 100);
      expect(creditSummary(t.creditUnits), 'WorkBuddy\u00A052.5 · TraeWork\u00A0国内\u00A08.4');
      expect(workbuddyCredits(t.creditUnits), 52.5);
    });

    test('旧版单平台退回顶层 credits', () {
      final t = UsageTotals.fromJson({
        'requests': 10,
        'credits': 3.5,
        'credit_samples': 10,
        'credit_unit': 'workbuddy:credits',
        'credits_per_1m_tokens': 35,
      });
      expect(t.creditUnits, hasLength(1));
      expect(t.creditUnits.single.credits, 3.5);
      expect(t.singleUnit, isTrue);
      expect(creditSummary(t.creditUnits), '3.5 积分');
      expect(creditSummary(const [], empty: '0 积分'), '0 积分');
    });

    test('UsageData 解析 credit_by_account / credit_by_model 与行级 credit_by_unit', () {
      final d = UsageData.fromJson({
        'totals': {'requests': 2, 'credits': 3, 'credit_samples': 2, 'credit_unit': 'workbuddy:credits'},
        'by_account': [
          {
            'key': 'uid_1',
            'extra': '主号',
            'requests': 2,
            'total_tokens': 100,
            'credits': 0,
            'credit_samples': 0,
            'credit_by_unit': [
              {'unit': 'workbuddy:credits', 'key': 'workbuddy:credits', 'credits': 2.5, 'credit_samples': 2},
            ],
          },
        ],
        'credit_by_account': [
          {
            'unit': 'workbuddy:credits',
            'key': 'uid_1',
            'realm': 'cn',
            'nickname': '主号',
            'requests': 2,
            'credits': 2.5,
            'credit_samples': 2,
            'credit_tokens': 100,
            'credits_per_1m_tokens': 25000,
          },
        ],
        'credit_by_model': [
          {
            'unit': 'workbuddy:credits',
            'key': 'claude-sonnet-4-5',
            'rate': '0.52',
            'requests': 2,
            'credits': 2.5,
            'credit_samples': 2,
            'credit_tokens': 100,
            'credits_per_1m_tokens': 25000,
          },
        ],
        'window_from': '2026-12-15T00:00:00+08:00',
      });
      expect(d.byAccount.single.creditUnits.single.credits, 2.5);
      expect(d.creditsForAccount('uid_1').single.nickname, '主号');
      expect(d.creditByModel.single.rate, '0.52');
      expect(d.creditByModel.single.unitLabel, 'WorkBuddy 积分');
      expect(d.windowFrom, isNotNull);
      expect(creditSummary(d.byAccount.single.creditUnits), '2.5 积分');
    });

    test('ProviderUsage 解析 charge_known 并汇总历史消耗', () {
      final d = ProvidersData.fromJson({
        'usage': [
          {
            'target': 'traework:cn',
            'account_id': 'a',
            'model': 'm1',
            'requests': 10,
            'charge': 1.5,
            'charge_known': 9,
            'unit': '积分',
          },
          {
            'target': 'traework:cn',
            'account_id': 'a',
            'model': 'm2',
            'requests': 5,
            'charge': 0.5,
            'charge_known': 5,
            'unit': '积分',
          },
          {
            'target': 'qoder:cn',
            'account_id': 'b',
            'model': 'm3',
            'requests': 3,
            'charge': 0,
            'charge_known': 0,
            'unit': '积分',
          },
        ],
      });
      expect(d.usageForAccount('a'), hasLength(2));
      expect(d.usage.first.chargeKnown, 9);
      expect(providerChargeSummary(d.usageForAccount('a')), '2 积分');
      expect(providerChargeSummary(d.usageForAccount('b'), empty: ''), '');
    });
  });
}
