import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wb_panel/core/api.dart';
import 'package:wb_panel/core/manager_adapter.dart';

/// 针对真实面板的联调测试（不参与 CI，默认跳过）。
///
/// panel 联调（默认 8 个用例）：
///   WB_TEST_BASE=http://127.0.0.1:7863 WB_TEST_KEY=test_key \
///   flutter test test/api_live_test.dart
///
/// manager 联调（需设置 WB_TEST_MODE=manager）：
///   WB_TEST_MODE=manager WB_TEST_BASE=http://127.0.0.1:8000 \
///   WB_TEST_TOKEN=wbt_xxx flutter test test/api_live_test.dart
///   或用户名密码模式（换取会话 Cookie）：
///   WB_TEST_MODE=manager WB_TEST_BASE=http://127.0.0.1:8000 \
///   WB_TEST_USER=admin WB_TEST_PASSWORD=secret flutter test test/api_live_test.dart
///
/// 目的是用服务端真实返回校验 Dart 模型的字段映射，避免「字段名猜错、
/// 页面全空」这类上线才发现的问题。
void main() {
  final base = Platform.environment['WB_TEST_BASE'];
  final key = Platform.environment['WB_TEST_KEY'] ?? '';
  final skip = base == null || base.isEmpty;
  final isManager = Platform.environment['WB_TEST_MODE'] == 'manager';
  final panelSkip = skip || isManager;
  final managerSkip = !isManager || skip;

  group('真实面板联调', () {
    late ApiClient api;

    setUpAll(() => api = ApiClient(baseUrl: base ?? '', apiKey: key));

    test('overview 可解析', () async {
      final o = await api.overview();
      expect(o.version, isNotEmpty);
      expect(o.total, greaterThanOrEqualTo(0));
      print('overview: total=${o.total} healthy=${o.healthy} version=${o.version}');
    }, skip: panelSkip);

    test('usage 六个区间都可解析，且聚合非空', () async {
      for (final preset in RangePreset.values.where((p) => p != RangePreset.custom)) {
        final u = await api.usage(preset: preset);
        expect(u.buckets, greaterThanOrEqualTo(0), reason: preset.label);
        print('${preset.label}: buckets=${u.buckets} tokens=${u.totals.totalTokens} '
            'models=${u.byModel.map((e) => e.key).take(3).toList()} series=${u.series.length}');
      }
      final today = await api.usage(preset: RangePreset.today);
      expect(today.totals.totalTokens, greaterThan(0));
      expect(today.byModel, isNotEmpty);
      expect(today.series, isNotEmpty);
      expect(today.totals.requests, greaterThan(today.totals.errors));
      // 积分消耗：多平台时顶层 credits=0，改由 credit_by_unit 分开统计。
      expect(today.totals.creditUnits, isNotEmpty);
      expect(today.creditByAccount, isNotEmpty);
      expect(today.creditByModel, isNotEmpty);
      expect(today.byModel.first.creditUnits, isNotEmpty);
      print('credit: units=${today.totals.creditUnits.map((e) => '${e.unitKey}=${e.credits}').toList()} '
          'accounts=${today.creditByAccount.length} models=${today.creditByModel.length}');
    }, skip: panelSkip);

    test('request_metrics 可解析', () async {
      final m = await api.requestMetrics();
      // recent 只保留进程内最近 100 条，空实例就是空的；有数据时校验字段映射。
      if (m.recent.isNotEmpty) {
        final first = m.recent.first;
        expect(first.requestId, isNotEmpty);
        expect(first.model, isNotNull);
        print('recent: ${first.model} ${first.status} ${first.durationMs}ms');
      }
      expect(m.completed, greaterThanOrEqualTo(0));
      print('metrics: completed=${m.completed} success=${m.successRate}%');
    }, skip: panelSkip);

    test('request_logs 可解析并按条件过滤', () async {
      final all = await api.requestLogs(limit: 50);
      expect(all.length, 12);
      final failed = await api.requestLogs(limit: 50, outcome: 'error');
      expect(failed.length, lessThan(all.length + 1));
      print('logs=${all.length} first=${all.first.model}/${all.first.status} '
          'error=${all.first.error}');
    }, skip: panelSkip);

    test('version 可解析', () async {
      final v = await api.version();
      expect(v['version'], isNotNull);
      print('panel version: ${v['version']}');
    }, skip: panelSkip);

    test('providers 可解析且包含新平台 raccoon:cn', () async {
      final p = await api.providers();
      expect(p.targets, contains('raccoon:cn'));
      expect(p.targets, contains('qoder:cn'));
      print('providers: ${p.accounts.length} 个账号，平台 ${p.targets.length} 个');
    }, skip: panelSkip);

    test('logs 可解析（至少有一条启动日志）', () async {
      final list = await api.logs();
      expect(list, isNotEmpty);
      expect(list.first.text, isNotEmpty);
      print('logs=${list.length} first=${list.first.ch}/${list.first.text}');
    }, skip: panelSkip);

    test('credit_log 与 packages 可解析', () async {
      final log = await api.creditLog(limit: 5);
      expect(log.limit, 5);
      final packs = await api.packages();
      expect(packs.accounts.length, greaterThanOrEqualTo(0));
      print('credit_log=${log.entries.length} packages=${packs.accounts.length}');
    }, skip: panelSkip);
  });

  group('真实 manager 联调（WB_TEST_MODE=manager）', () {
    late ManagerAdapter manager;

    setUpAll(() async {
      if (managerSkip) return;
      final token = Platform.environment['WB_TEST_TOKEN'] ?? '';
      final user = Platform.environment['WB_TEST_USER'] ?? '';
      final pwd = Platform.environment['WB_TEST_PASSWORD'] ?? '';
      final credential = token.isNotEmpty
          ? token
          : await ApiClient.loginManager(base, user, pwd);
      manager = ManagerAdapter(
        baseUrl: base,
        credential: credential,
        authType: token.isNotEmpty ? 'bearer' : 'cookie',
      );
    });

    test('/api/stats/summary 与 overview 可解析', () async {
      final summary = await manager.usage(preset: RangePreset.today);
      expect(summary.totals.requests, greaterThanOrEqualTo(0));
      final overview = await manager.overview();
      expect(overview.total, greaterThanOrEqualTo(0));
      print('manager: total=${overview.total} today=${summary.totals.requests}');
    }, skip: managerSkip);

    test('/api/accounts 可解析且包含 filename 写操作主键', () async {
      final overview = await manager.overview();
      expect(overview.accounts.length, lessThanOrEqualTo(overview.total));
      for (final a in overview.accounts.take(3)) {
        print('account: ${a.uid} file=${a.filename} status=${a.status} credits=${a.credits}');
      }
    }, skip: managerSkip);

    test('requestLogs 时间、credits-snapshot 余额与 realtime 实时状态（仅 GET）', () async {
      final logs = await manager.requestLogs(limit: 5);
      expect(logs, isNotEmpty);
      final t = DateTime.tryParse(logs.first.time);
      expect(t, isNotNull, reason: 'time=${logs.first.time}');
      expect(t!.year, DateTime.now().year);

      final overview = await manager.overview();
      expect(overview.accounts, isNotEmpty);
      expect(overview.accounts.first.credits, greaterThan(0));

      final rt = await manager.realtime();
      expect(rt.available, isTrue);
      expect(rt.rpm60, greaterThanOrEqualTo(0));
      print('realtime: rpm60=${rt.rpm60} inflight=${rt.clientInflight}/${rt.inflight} '
          'series=${rt.rpmSeries.length} totalCredits=${overview.totalCredits}');
    }, skip: managerSkip);
  });
}
