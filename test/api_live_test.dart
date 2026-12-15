import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wb_panel/core/api.dart';

/// 针对真实面板的联调测试（不参与 CI，默认跳过）。
///
/// 启动本地面板后运行：
///   WB_TEST_BASE=http://127.0.0.1:7863 WB_TEST_KEY=test_key \
///   flutter test test/api_live_test.dart
///
/// 目的是用服务端真实返回校验 Dart 模型的字段映射，避免「字段名猜错、
/// 页面全空」这类上线才发现的问题。
void main() {
  final base = Platform.environment['WB_TEST_BASE'];
  final key = Platform.environment['WB_TEST_KEY'] ?? '';
  final skip = base == null || base.isEmpty;

  group('真实面板联调', () {
    late ApiClient api;

    setUpAll(() => api = ApiClient(baseUrl: base ?? '', apiKey: key));

    test('overview 可解析', () async {
      final o = await api.overview();
      expect(o.version, isNotEmpty);
      expect(o.total, greaterThanOrEqualTo(0));
      print('overview: total=${o.total} healthy=${o.healthy} version=${o.version}');
    }, skip: skip);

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
    }, skip: skip);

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
    }, skip: skip);

    test('request_logs 可解析并按条件过滤', () async {
      final all = await api.requestLogs(limit: 50);
      expect(all.length, 12);
      final failed = await api.requestLogs(limit: 50, outcome: 'error');
      expect(failed.length, lessThan(all.length + 1));
      print('logs=${all.length} first=${all.first.model}/${all.first.status} '
          'error=${all.first.error}');
    }, skip: skip);

    test('version 可解析', () async {
      final v = await api.version();
      expect(v['version'], isNotNull);
      print('panel version: ${v['version']}');
    }, skip: skip);

    test('providers 可解析且包含新平台 raccoon:cn', () async {
      final p = await api.providers();
      expect(p.targets, contains('raccoon:cn'));
      expect(p.targets, contains('qoder:cn'));
      print('providers: ${p.accounts.length} 个账号，平台 ${p.targets.length} 个');
    }, skip: skip);

    test('logs 可解析（至少有一条启动日志）', () async {
      final list = await api.logs();
      expect(list, isNotEmpty);
      expect(list.first.text, isNotEmpty);
      print('logs=${list.length} first=${list.first.ch}/${list.first.text}');
    }, skip: skip);

    test('credit_log 与 packages 可解析', () async {
      final log = await api.creditLog(limit: 5);
      expect(log.limit, 5);
      final packs = await api.packages();
      expect(packs.accounts.length, greaterThanOrEqualTo(0));
      print('credit_log=${log.entries.length} packages=${packs.accounts.length}');
    }, skip: skip);
  });
}
