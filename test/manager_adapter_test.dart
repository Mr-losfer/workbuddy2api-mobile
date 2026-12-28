import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wb_panel/core/adapter.dart';
import 'package:wb_panel/core/api.dart';
import 'package:wb_panel/core/manager_adapter.dart';
import 'package:wb_panel/core/models.dart';
import 'package:wb_panel/state/app_state.dart';

/// 用 dart:io HttpServer 模拟真实 manager JSON，零第三方依赖覆盖反射映射。
class _MockManager {
  late HttpServer _server;
  final List<String> paths = [];
  final List<String?> authHeaders = [];
  final List<String?> cookieHeaders = [];

  String? healthService = 'workbuddy-manager';
  bool panelOverview = false;
  String? loginCookie = 'wb_session=token_abc; Path=/; HttpOnly; SameSite=Lax';
  int loginStatus = 200;
  final Map<String, dynamic> fixtures = {};

  Future<String> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((req) async {
      final path = req.uri.path;
      final query = req.uri.query;
      paths.add('${req.method} $path${query.isEmpty ? '' : '?$query'}');
      authHeaders.add(req.headers.value('authorization'));
      cookieHeaders.add(req.headers.value('cookie'));

      var status = 200;
      Object body;
      final extraHeaders = <String, String>{};

      if (path == '/api/healthz') {
        if (healthService == null) {
          status = 404;
          body = {'error': 'not found'};
        } else {
          body = {'ok': true, 'service': healthService};
        }
      } else if (path == '/panel/api/overview') {
        if (panelOverview) {
          body = {'total': 1};
        } else {
          status = 404;
          body = {'error': 'not found'};
        }
      } else if (path == '/api/login') {
        Map<String, dynamic> payload = const {};
        try {
          payload = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        } catch (_) {}
        final valid = payload['username'] is String &&
            (payload['username'] as String).isNotEmpty &&
            payload['password'] is String &&
            (payload['password'] as String).isNotEmpty;
        status = valid ? loginStatus : 401;
        if (status == 200 && loginCookie != null) {
          extraHeaders['Set-Cookie'] = loginCookie!;
        }
        body = status == 200 ? {'ok': true} : {'detail': '用户名或密码错误'};
      } else if (fixtures.containsKey(path)) {
        body = fixtures[path]!;
      } else {
        status = 404;
        body = {'error': 'not found'};
      }

      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      extraHeaders.forEach((k, v) => req.response.headers.add(k, v));
      req.response.write(jsonEncode(body));
      await req.response.close();
    });
    return 'http://127.0.0.1:${_server.port}';
  }

  Future<void> stop() => _server.close(force: true);
}

Future<void> _withManager(
  Future<void> Function(_MockManager mock, String base) body,
) async {
  final mock = _MockManager()..fixtures.addAll(_fixtures);
  final base = await mock.start();
  try {
    await body(mock, base);
  } finally {
    await mock.stop();
  }
}

Map<String, dynamic> get _fixtures => {
      '/api/accounts': {
        'total': 3,
        'accounts': [
          {
            'uid': 'u1',
            'file': 'workbuddy-a1.json',
            'nickname': 'A1',
            'credits': 1200,
            'cooling': false,
            'disabled': false,
            'manual_disabled': false,
            'disabled_by_panel': false,
            'in_flight': 1,
            'success_count': 10,
            'err_total': 2,
            'consecutive_fails': 0,
            'enterprise_id': '',
            'checkin_today': 1700000000,
            'realm': 'cn',
            'rate_limited_models': [
              {'model': 'm1', 'reset_at': '2026-12-20T10:00:00Z', 'reason': '6004'},
            ],
          },
          {
            'uid': 'u2',
            'file': 'workbuddy-a2.json',
            'nickname': 'B',
            'cooling': true,
            'cool_remaining_sec': 120,
            'manual_disabled': false,
            'in_flight': 2,
            'rate_limited_models': [
              {'model': 'm1', 'reset_at': '2026-12-20T09:00:00Z'},
              {'model': 'm2', 'reset_at': '2026-12-20T11:00:00Z'},
            ],
          },
          {
            'uid': 'u3',
            'file': 'workbuddy-a3.json',
            'manual_disabled': true,
            'manual_reason': '人工停用',
            'disabled_by_panel': true,
            'disabled_reason': '临时禁用',
            'in_flight': 0,
          },
        ],
      },
      '/api/accounts/credits-snapshot': {
        'snapshot_at': 1798481652,
        'count': 3,
        'known_count': 3,
        'active_count': 3,
        'accounts': [
          {'uid': 'u1', 'credits': 1500, 'known': true, 'active': true},
          {'uid': 'u2', 'credits': 800, 'known': true, 'active': true},
          {'uid': 'u3', 'credits': 300, 'known': false, 'active': true},
        ],
      },
      '/api/stats/realtime': {
        'available': true,
        'days': 1,
        'updated_at': 1798481724,
        'client_inflight': 2,
        'rpm_60': 10,
        'rpm_5m': 7.6,
        'rpm_3m': 10.7,
        'peaks': {'concurrency': 5, 'rpm': 36, 'samples': 1406},
        'series': {
          'window': 180,
          'step': 15,
          'start': 1798481550,
          'end': 1798481730,
          'rpm': [0, 0, 3, 5, 8, 6],
          'concurrency': [2, 3, 4, 3, 2, 3],
        },
        'inflight': 2,
        'busy_accounts': 1,
        'accounts_total': 3,
        'per_account_limit': 3,
        'capacity': 9,
        'full_accounts': 0,
        'healthy': 2,
        'sticky': 15,
      },
      '/api/stats/summary': {
        'today_requests': 10,
        'today_tokens': 5000,
        'today_credit': 2.5,
        'week_requests': 60,
        'week_tokens': 30000,
        'week_credit': 15,
        'total_requests': 100,
        'total_tokens': 50000,
        'total_credit': 50,
        'failures': {
          'today_4xx': 1,
          'today_5xx': 1,
          'week_4xx': 3,
          'week_5xx': 2,
        },
      },
      '/api/system/versions': {'manager': '2.3.4'},
      '/api/stats/hourly': [
        {'day': '2026-12-20', 'hour': 0, 'requests': 3, 'prompt_tokens': 100,
          'completion_tokens': 50, 'credit': 0.5, 'failed': 1},
        {'day': '2026-12-20', 'hour': 1, 'requests': 2, 'prompt_tokens': 40,
          'completion_tokens': 10, 'credit': 0.3, 'failed': 0},
      ],
      '/api/stats/daily': [
        {'day': '2026-12-19', 'requests': 5, 'prompt_tokens': 200,
          'completion_tokens': 100, 'credit': 1.0, 'failed': 1},
        {'day': '2026-12-20', 'requests': 8, 'prompt_tokens': 300,
          'completion_tokens': 150, 'credit': 2.0, 'failed': 2},
      ],
      '/api/stats/by-model': [
        {'name': 'm1', 'requests': 5, 'prompt_tokens': 100,
          'completion_tokens': 50, 'credit': 1.5},
        {'name': 'm2', 'requests': 2, 'prompt_tokens': 20,
          'completion_tokens': 10, 'credit': 0},
      ],
      '/api/stats/by-account': {
        'items': [
          {'day': '2026-12-20', 'account': 'A1(u1)', 'nickname': 'A1', 'uid8': 'u1',
            'requests': 3, 'tokens': 150, 'credit': 0.9},
          {'day': '2026-12-19', 'account': 'A1(u1)', 'nickname': 'A1', 'uid8': 'u1',
            'requests': 2, 'tokens': 100, 'credit': 0.6},
          {'day': '2026-12-20', 'account': 'B(u2)', 'nickname': 'B', 'uid8': 'u2',
            'requests': 1, 'tokens': 50, 'credit': 0.2},
        ],
        'total': 3,
        'truncated': false,
      },
      '/api/stats/by-key': [
        {'name': 'key-1', 'requests': 4, 'prompt_tokens': 80,
          'completion_tokens': 20, 'credit': 0.8},
      ],
      '/api/logs': {
        'total': 2,
        'items': [
          {
            'id': 11,
            'ts': DateTime.utc(2026, 12, 20, 10).millisecondsSinceEpoch ~/ 1000,
            'status': 200,
            'model': 'm1',
            'mapped_model': 'mapped-m1',
            'account': 'A1(u1)',
            'latency_ms': 120,
            'first_token_ms': 30,
            'prompt_tokens': 10,
            'completion_tokens': 20,
            'credit': 0.5,
            'ip': '1.2.3.4',
            'ua': 'curl',
            'key_name': 'k1',
            'realm': 'cn',
          },
          {
            'id': 12,
            'ts': '2026-12-20T09:00:00Z',
            'status': 429,
            'model': 'm2',
            'error': 'rate limit',
            'latency_ms': 40,
          },
        ],
      },
      '/api/models': {
        'models': [
          {
            'id': 'm1',
            'name': 'Model 1',
            'vendor': 'v',
            'credits': '0.5',
            'context_length': 128000,
            'max_output_tokens': 8192,
            'supports_tool_call': true,
            'supports_images': false,
            'supports_reasoning': true,
            'target': 'cn',
          },
        ],
        'count': 1,
      },
      '/api/task-logs': {
        'logs': [
          {'ts': '2026-12-20T10:00:00Z', 'kind': 'checkin', 'nickname': 'A1',
            'uid': 'u1', 'message': 'done', 'message_cn': '签到成功'},
        ],
        'total': 1,
      },
      '/api/checkin-logs': {
        'items': [
          {'ts': '2026-12-20T11:00:00Z', 'nickname': 'B', 'uid': 'u2',
            'message': '今日已签'},
        ],
        'total': 1,
      },
      '/api/accounts/checkin-all': {'ok': true},
      '/api/accounts/workbuddy-a1.json/checkin': {'ok': true},
      '/api/accounts/workbuddy-a1.json/credits': {'credits': 1200},
      '/api/accounts/workbuddy-a1.json/test': {'ok': true, 'message': 'ok'},
    };

void main() {
  group('ManagerAdapter 反射映射', () {
    test('overview 状态计数、disabled 三字段合并、inFlightFull、modelLocks 与 filename 缓存',
        () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final o = await adapter.overview();
        expect(o.version, '2.3.4');
        expect(o.total, 3);
        expect(o.healthy, 1);
        expect(o.cooling, 1);
        expect(o.disabled, 1); // manual_disabled + disabled_by_panel 合并
        expect(o.paused, 0);
        expect(o.inFlightFull, 3);
        expect(o.accounts.map((a) => a.filename).toList(), [
          'workbuddy-a1.json',
          'workbuddy-a2.json',
          'workbuddy-a3.json',
        ]);
        expect(o.accounts.first.checkinDone, isTrue);
        expect(o.accounts.first.enterprise, isFalse);
        expect(o.accounts[2].disabledReason, '临时禁用');
        expect(o.accounts[1].coolRemainingSec, 120);
        expect(o.modelLocks, hasLength(2));
        final m1 = o.modelLocks.firstWhere((l) => l.model == 'm1');
        expect(m1.locked, 2);
        expect(m1.total, 3);
        expect(m1.servable, 1);
        expect(m1.state, 'partial');
        expect(m1.unlockAt, '2026-12-20T09:00:00Z');
        expect(mock.paths, contains('GET /api/accounts'));
        expect(mock.paths, contains('GET /api/stats/summary'));
        expect(mock.paths, contains('GET /api/system/versions'));
        expect(mock.paths, contains('GET /api/accounts/credits-snapshot'));
        expect(mock.authHeaders.every((h) => h == 'Bearer wbt_test'), isTrue);
      });
    });

    test('credits-snapshot 按 uid 覆盖积分，known=false 与 0 回退为 null', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final o = await adapter.overview();
        // u1 快照 1500 覆盖 /api/accounts 的 1200；u2 快照补齐缺失积分
        expect(o.accounts[0].credits, 1500);
        expect(o.accounts[1].credits, 800);
        // u3 known=false 被忽略且无 /api/accounts 回退值
        expect(o.accounts[2].credits, isNull);
        expect(o.totalCredits, 2300); // 排除禁用账号 u3

        // testConnection 同样走只读快照，不触发上游余额查询
        final conn = await adapter.testConnection();
        expect(conn.accounts.first.credits, 1500);
        expect(mock.paths.where((p) => p.contains('credits?force=true')), isEmpty);

        // 无快照且 /api/accounts[].credits 为 0 时显示「—」（null），不误导为 0
        mock.fixtures.remove('/api/accounts/credits-snapshot');
        final accounts = Map<String, dynamic>.from(mock.fixtures['/api/accounts'] as Map);
        final list = (accounts['accounts'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        list[0]['credits'] = 0;
        accounts['accounts'] = list;
        mock.fixtures['/api/accounts'] = accounts;
        final fallback = await adapter.overview();
        expect(fallback.accounts.first.credits, isNull);
        expect(fallback.totalCredits, 0);
      });
    });

    test('ts 为 Unix 秒 / 毫秒整数或纯数字字符串时转为本地 ISO 时间', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final m = await adapter.requestMetrics();
        final first = m.recent.first;
        final parsed = DateTime.parse(first.time);
        expect(parsed.toUtc(), DateTime.utc(2026, 12, 20, 10));
        expect(parsed.year, DateTime.now().year);
        // _mapRequestMetrics 内部同样受益
        expect(m.recent.last.time, '2026-12-20T09:00:00Z');

        final sec = DateTime.utc(2026, 12, 20, 10).millisecondsSinceEpoch ~/ 1000;
        final ms = DateTime.utc(2026, 12, 20, 10).millisecondsSinceEpoch;
        for (final raw in [sec, '$sec', ms, '$ms']) {
          final logs = Map<String, dynamic>.from(mock.fixtures['/api/logs'] as Map);
          final items = (logs['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          items[0]['ts'] = raw;
          logs['items'] = items;
          mock.fixtures['/api/logs'] = logs;
          final ev = await adapter.requestLogs(limit: 5);
          expect(DateTime.parse(ev.first.time).toUtc(), DateTime.utc(2026, 12, 20, 10),
              reason: 'raw=$raw');
        }
      });
    });

    test('manager realtime 映射，panel realtime 抛 UnsupportedException', () async {
      await _withManager((mock, base) async {
        final manager = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final rt = await manager.realtime();
        expect(mock.paths, contains('GET /api/stats/realtime'));
        expect(rt.available, isTrue);
        expect(rt.clientInflight, 2);
        expect(rt.inflight, 2);
        expect(rt.rpm60, 10);
        expect(rt.rpm5m, 7.6);
        expect(rt.rpm3m, 10.7);
        expect(rt.peakConcurrency, 5);
        expect(rt.peakRpm, 36);
        expect(rt.capacity, 9);
        expect(rt.healthy, 2);
        expect(rt.sticky, 15);
        expect(rt.rpmSeries, [0, 0, 3, 5, 8, 6]);
        expect(rt.concurrencySeries, [2, 3, 4, 3, 2, 3]);
        expect(rt.updatedAt, 1798481724);
        expect(RealtimeStats.empty.available, isFalse);

        final panel = PanelAdapter(
          ApiClient(baseUrl: base, apiKey: 'sk-panel', root: '/panel/api'),
        );
        await expectLater(
          panel.realtime(),
          throwsA(isA<UnsupportedException>()),
        );
      });
    });

    test('usage today 走 hourly，d7 走 daily?days=7，汇总与 creditUnits 单单位', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final today = await adapter.usage(preset: RangePreset.today);
        expect(mock.paths.any((p) => p.startsWith('GET /api/stats/hourly?day=')), isTrue);
        expect(today.buckets, 2);
        expect(today.series.first.t, matches(r'^\d{4}-\d{2}-\d{2}T00$'));
        expect(today.totals.requests, 10);
        expect(today.totals.promptTokens, 140);
        expect(today.totals.completionTokens, 60);
        expect(today.totals.totalTokens, 200);
        expect(today.totals.errors, 1);
        expect(today.totals.credits, 2.5);
        expect(today.totals.creditUnits, hasLength(1));
        expect(today.totals.creditUnits.single.unit, ManagerAdapter.creditUnit);
        expect(today.byModel.first.key, 'm1');
        expect(today.byModel.first.creditUnits.single.credits, 1.5);
        expect(today.creditByModel.single.key, 'm1');
        expect(today.byAccount, hasLength(2));
        expect(today.byAccount.first.key, 'A1(u1)');
        expect(today.byAccount.first.extra, 'A1');
        expect(today.byAccount.first.requests, 5);
        expect(today.byAccount.first.totalTokens, 250);
        expect(today.creditByAccount, hasLength(2));
        expect(today.byKey.single.key, 'key-1');

        mock.paths.clear();
        final week = await adapter.usage(preset: RangePreset.d7);
        expect(mock.paths, contains('GET /api/stats/daily?days=7'));
        expect(mock.paths, contains('GET /api/stats/by-model?days=7'));
        expect(mock.paths, contains('GET /api/stats/by-account?days=7'));
        expect(mock.paths, contains('GET /api/stats/by-key?days=7'));
        expect(week.totals.requests, 60);
        expect(week.totals.credits, 15);
        expect(week.totals.errors, 3); // series.failed 求和优先
      });
    });

    test('errors 在 series 无 failed 字段时回退 failures 分档', () async {
      await _withManager((mock, base) async {
        mock.fixtures['/api/stats/daily'] = [
          {'day': '2026-12-19', 'requests': 5, 'prompt_tokens': 100,
            'completion_tokens': 50, 'credit': 1.0},
        ];
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final week = await adapter.usage(preset: RangePreset.d7);
        expect(week.totals.errors, 5); // week_4xx 3 + week_5xx 2
      });
    });

    test('requestMetrics / requestLogs / models / version / logs 映射', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        final m = await adapter.requestMetrics();
        expect(m.completed, 10);
        expect(m.failed, 2);
        expect(m.succeeded, 8);
        expect(m.successRate, 80);
        expect(m.recent, hasLength(2));
        expect(m.recent.first.requestId, 'log_11');
        expect(m.recent.first.ok, isTrue);
        expect(m.recent.first.outcome, 'success');
        expect(m.recent.first.model, 'm1');
        expect(m.recent.first.durationMs, 120);
        expect(m.recent.first.ttfbMs, 30);
        expect(m.recent.first.creditKnown, isTrue);
        expect(m.recent.first.creditUnit, ManagerAdapter.creditUnit);
        expect(m.recent.first.clientIp, '1.2.3.4');
        expect(m.recent.first.apiKey, 'k1');
        expect(m.recent.last.ok, isFalse);
        expect(m.recent.last.outcome, 'http_error');

        final logs = await adapter.requestLogs(limit: 10, outcome: 'error');
        expect(mock.paths, contains('GET /api/logs?page=1&size=10&status=error'));
        expect(logs, hasLength(1));
        expect(logs.single.error, 'rate limit');

        final filtered = await adapter.requestLogs(
          limit: 10,
          from: '2026-12-20T09:30:00Z',
          model: 'm1',
        );
        expect(filtered, hasLength(1));
        expect(filtered.single.requestId, 'log_11');

        final models = await adapter.models();
        expect(models, hasLength(1));
        expect(models.single.name, 'Model 1');
        expect(models.single.contextLength, 128000);
        expect(models.single.supportsTools, isTrue);
        expect(models.single.supportsReasoning, isTrue);
        expect(models.single.supportsImages, isFalse);

        expect((await adapter.version())['version'], '2.3.4');

        final entries = await adapter.logs();
        expect(entries, hasLength(2));
        expect(entries.first.ch, 'checkin');
        expect(entries.first.text, contains('[签到] B'));
        expect(entries.last.ch, 'task');
        expect(entries.last.text, contains('[checkin] A1 签到成功'));
      });
    });

    test('写操作使用 filename 主键，test 包装为 AppState 可解析结果', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        await adapter.overview(); // 填充 _filenameByUid
        await adapter.checkinAll();
        await adapter.accountAction('u1', 'checkin');
        await adapter.accountAction('u1', 'balance');
        expect(mock.paths, contains('POST /api/accounts/checkin-all'));
        expect(mock.paths, contains('POST /api/accounts/workbuddy-a1.json/checkin'));
        expect(mock.paths, contains('GET /api/accounts/workbuddy-a1.json/credits?force=true'));

        final liveness = await adapter.accountLiveness('u1') as Map;
        final result = liveness['result'] as Map;
        expect(result['ok'], isTrue);
        expect(result['status'], 200);
        expect(mock.paths, contains('POST /api/accounts/workbuddy-a1.json/test'));
      });
    });

    test('不支持能力抛 UnsupportedException', () async {
      await _withManager((mock, base) async {
        final adapter = ManagerAdapter(baseUrl: base, credential: 'wbt_test');
        expect(adapter.mode, SiteMode.manager);
        expect(adapter.supports(Capability.logs), isTrue);
        expect(adapter.supports(Capability.capacity), isTrue);
        for (final c in Capability.values
            .where((c) => c != Capability.logs && c != Capability.capacity)) {
          expect(adapter.supports(c), isFalse, reason: c.name);
        }
        await expectLater(
            adapter.providers(), throwsA(isA<UnsupportedException>()));
        await expectLater(
            adapter.packages(), throwsA(isA<UnsupportedException>()));
        await expectLater(
            adapter.creditLog(), throwsA(isA<UnsupportedException>()));
        await expectLater(
            adapter.accountNote('u1', 'x'),
            throwsA(isA<UnsupportedException>()));
        await expectLater(
            adapter.accountPriority('u1', 10),
            throwsA(isA<UnsupportedException>()));
        await expectLater(
            adapter.accountAction('u1', 'disable'),
            throwsA(isA<UnsupportedException>()));
        expect(
          const UnsupportedException('providers', SiteMode.manager).toString(),
          contains('workbuddy-manager'),
        );
      });
    });
  });

  group('ApiClient.detectMode / loginManager', () {
    test('healthz 命中 manager、overview 命中 panel、双失配报错', () async {
      await _withManager((mock, base) async {
        expect(await ApiClient.detectMode(base), SiteMode.manager);
        expect(mock.paths, contains('GET /api/healthz'));
        expect(mock.authHeaders.every((h) => h == null), isTrue);

        mock.healthService = null;
        mock.panelOverview = true;
        expect(await ApiClient.detectMode(base), SiteMode.panel);
        expect(mock.paths, contains('GET /panel/api/overview'));

        mock.panelOverview = false;
        await expectLater(
          ApiClient.detectMode(base),
          throwsA(isA<ApiException>()),
        );
      });
    });

    test('loginManager 解析 Set-Cookie 的 wb_session，缺失时抛 AuthException',
        () async {
      await _withManager((mock, base) async {
        final cookie = await ApiClient.loginManager(base, 'admin', 'secret');
        expect(cookie, 'wb_session=token_abc');
        expect(mock.paths, contains('POST /api/login'));

        mock.loginCookie = null;
        await expectLater(
          ApiClient.loginManager(base, 'admin', 'secret'),
          throwsA(isA<AuthException>()),
        );

        mock.loginStatus = 401;
        mock.loginCookie = null;
        await expectLater(
          ApiClient.loginManager(base, 'admin', 'wrong'),
          throwsA(isA<AuthException>()),
        );
      });
    });

    test('ApiClient authType cookie 显式携带 Cookie 头且 authHeader 归一化', () async {
      await _withManager((mock, base) async {
        final client = ApiClient(
          baseUrl: base,
          apiKey: 'token_abc',
          root: '/api',
          authType: 'cookie',
        );
        expect(client.authHeader, 'wb_session=token_abc');
        await client.requestGet('stats/summary');
        expect(mock.cookieHeaders.first, 'wb_session=token_abc');
        expect(mock.authHeaders.first, isNull);

        final wrapped = ApiClient(
          baseUrl: base,
          apiKey: 'wb_session=token_abc',
          root: '/api',
          authType: 'cookie',
        );
        expect(wrapped.authHeader, 'wb_session=token_abc');
        expect(
          ApiClient(baseUrl: base, apiKey: 'wbt_x').authHeader,
          'Bearer wbt_x',
        );
      });
    });
  });

  group('AppState.probeSite 自动识别', () {
    test('manager 模式：healthz 识别 → 用户名密码换取 Cookie → 连通性校验用 Cookie 头',
        () async {
      await _withManager((mock, base) async {
        final state = AppState();
        final res = await state.probeSite(
          baseUrl: base,
          credential: '',
          authType: 'cookie',
          username: 'admin',
          password: 'secret',
        );
        expect(res.mode, SiteMode.manager);
        expect(res.authType, 'cookie');
        expect(res.credential, 'wb_session=token_abc');
        expect(res.overview.total, 3);
        expect(mock.paths, contains('GET /api/healthz'));
        expect(mock.paths, contains('POST /api/login'));
        expect(mock.paths, contains('GET /api/accounts'));
        expect(mock.cookieHeaders.contains('wb_session=token_abc'), isTrue);
        expect(mock.authHeaders.every((h) => h == null), isTrue);
      });
    });

    test('panel 模式：overview 识别 → 强制 bearer 鉴权并校验连通性', () async {
      await _withManager((mock, base) async {
        mock.healthService = null;
        mock.panelOverview = true;
        final state = AppState();
        final res = await state.probeSite(
          baseUrl: base,
          credential: 'sk-panel',
          authType: 'cookie', // panel 模式应归一化为 bearer
        );
        expect(res.mode, SiteMode.panel);
        expect(res.authType, 'bearer');
        expect(res.credential, 'sk-panel');
        expect(res.overview.total, 1);
        expect(mock.paths, contains('GET /panel/api/overview'));
        expect(mock.authHeaders.contains('Bearer sk-panel'), isTrue);
        expect(mock.cookieHeaders.every((h) => h == null), isTrue);
      });
    });

    test('manager 模式缺少令牌与用户名密码时抛 AuthException', () async {
      await _withManager((mock, base) async {
        final state = AppState();
        await expectLater(
          state.probeSite(
            baseUrl: base,
            credential: '',
            authType: 'cookie',
          ),
          throwsA(isA<AuthException>()),
        );
      });
    });
  });
}
