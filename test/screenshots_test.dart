import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wb_panel/core/manager_adapter.dart';
import 'package:wb_panel/core/models.dart';
import 'package:wb_panel/services/update_service.dart';
import 'package:wb_panel/state/app_state.dart';
import 'package:wb_panel/ui/pages/accounts_page.dart';
import 'package:wb_panel/ui/pages/credits_page.dart';
import 'package:wb_panel/ui/pages/logs_page.dart';
import 'package:wb_panel/ui/pages/models_page.dart';
import 'package:wb_panel/ui/pages/onboarding_page.dart';
import 'package:wb_panel/ui/pages/providers_page.dart';
import 'package:wb_panel/ui/pages/shell_page.dart';
import 'package:wb_panel/ui/pages/update_sheet.dart';
import 'package:wb_panel/ui/theme/app_theme.dart';

import 'mock_data.dart';

/// 生成 README / Release 用的界面截图：
///   flutter test test/screenshots_test.dart --update-goldens
Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = File(path).readAsBytesSync();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))));
    await loader.load();
  }

  const cjk = 'test/fonts/NotoSansSC-Regular.otf';
  if (!File(cjk).existsSync()) return;
  await load('NotoSansSC', cjk);
  await load('Roboto', cjk);
  const icons =
      '/root/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(icons).existsSync()) await load('MaterialIcons', icons);
}

/// manager 截图专用：屏蔽 ShellPage 内 RequestsPage 初始化触发的真实网络请求，
/// 其余展示数据仍完全来自 _seed() 注入，保证截图确定性。
class _NoNetworkAppState extends AppState {
  @override
  Future<void> loadRequests({int? limit}) async {}
}

AppState _seed({AppState Function() create = AppState.new}) {
  final state = create();
  final site = Site(id: 'demo', name: '主力站点', baseUrl: 'https://panel.example.com', apiKey: 'sk-demo');
  state.sites = [site];
  state.site = site;
  state.overview = mockOverview();
  state.todayUsage = mockToday();
  state.weekUsage = mockWeek();
  state.metrics = mockMetrics();
  state.models = mockModels();
  state.requestLogs = mockMetrics().recent;
  state.updatedAt = DateTime.now();
  state.capacityModel = 'claude-sonnet-4-5';
  state.notificationsGranted = true;
  state.debugUsageCache[RangePresetStrings.today] = mockToday();
  state.debugUsageCache[RangePresetStrings.d7] = mockWeek();
  state.debugInjected = true;
  state.providersData = mockProviders();
  state.providersLoaded = true;
  state.debugPackages = mockPackages();
  state.debugCreditLog = mockCreditLog();
  state.debugLogs = mockLogs();
  return state;
}

/// 避免测试里依赖 api.dart 枚举名字面量，单独放常量。
class RangePresetStrings {
  static const today = 'today';
  static const d7 = 'd7';
}

Widget _frame(AppState state, Widget child) {
  final light = AppTheme.light();
  final dark = AppTheme.dark();
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _withFont(light),
      darkTheme: _withFont(dark),
      themeMode: ThemeMode.dark,
      home: child,
    ),
  );
}

ThemeData _withFont(ThemeData base) {
  const family = 'NotoSansSC';
  final text = base.textTheme.apply(fontFamily: family);
  return base.copyWith(
    textTheme: text,
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: family),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(fontFamily: family),
    ),
    // 按钮主题里的 textStyle 没带字体族，测试环境需要显式指定，否则落回方块字形。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: family,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: family,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

Future<void> _shoot(WidgetTester tester, Widget app, String name, {Future<void> Function()? after}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 150));
  if (after != null) {
    await after();
    await tester.pump(const Duration(milliseconds: 500));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await _loadFonts();
  });

  testWidgets('01 home dark', (tester) async {
    await _shoot(tester, _frame(_seed(), const ShellPage(autoCheck: false)), '01_home');
  });

  testWidgets('02 usage', (tester) async {
    await _shoot(tester, _frame(_seed(), const ShellPage(initialIndex: 1, autoCheck: false)), '02_usage');
  });

  testWidgets('03 requests', (tester) async {
    await _shoot(tester, _frame(_seed(), const ShellPage(initialIndex: 2, autoCheck: false)), '03_requests');
  });

  testWidgets('04 accounts', (tester) async {
    await _shoot(tester, _frame(_seed(), const ShellPage(initialIndex: 3, autoCheck: false)), '04_accounts');
  });

  testWidgets('05 settings', (tester) async {
    await _shoot(tester, _frame(_seed(), const ShellPage(initialIndex: 4, autoCheck: false)), '05_settings');
  });

  testWidgets('06 onboarding', (tester) async {
    await _shoot(tester, _frame(AppState(), const OnboardingPage()), '06_onboarding');
  });

  testWidgets('07 models', (tester) async {
    await _shoot(tester, _frame(_seed(), const ModelsPage()), '07_models');
  });

  testWidgets('08 update', (tester) async {
    final info = UpdateInfo(
      version: '1.1.0',
      versionCode: 2,
      apkUrl: 'https://github.com/Mr-losfer/workbuddy2api-mobile/releases/download/v1.1.0/wb-panel-1.1.0.apk',
      sizeBytes: 24500000,
      date: '2026-12-20',
      changelog: const [
        ChangelogItem(
          type: 'feature',
          text: '首页新增「模型可用量」卡片：按实测单价估算全站剩余可产出 token',
          highlight: true,
        ),
        ChangelogItem(type: 'feature', text: '新增三种桌面小组件，支持 15 分钟~12 小时刷新'),
        ChangelogItem(type: 'fix', text: '修复多站切换后用量图表偶发不刷新的问题', highlight: true),
        ChangelogItem(type: 'perf', text: '请求列表分页加载，首屏速度提升 40%'),
        ChangelogItem(type: 'ui', text: '页面标题并入导航栏，首页支持长按拖动排序'),
      ],
    );
    await _shoot(
      tester,
      _frame(
        _seed(),
        Scaffold(
          backgroundColor: const Color(0xFF05070C),
          body: Center(child: UpdateDialog(info: info, currentVersion: '1.0.0')),
        ),
      ),
      '08_update',
    );
  });

  testWidgets('09 home light', (tester) async {
    final state = _seed();
    final app = ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _withFont(AppTheme.light()),
        darkTheme: _withFont(AppTheme.dark()),
        themeMode: ThemeMode.light,
        home: const ShellPage(autoCheck: false),
      ),
    );
    await _shoot(tester, app, '09_home_light');
  });

  testWidgets('10 providers', (tester) async {
    await _shoot(tester, _frame(_seed(), const ProvidersPage()), '10_providers');
  });

  testWidgets('11 credits packages', (tester) async {
    await _shoot(tester, _frame(_seed(), const CreditsPage()), '11_credits');
  });

  testWidgets('12 credit log', (tester) async {
    await _shoot(
      tester,
      _frame(_seed(), const CreditsPage()),
      '12_credit_log',
      after: () async {
        await tester.tap(find.text('积分流水'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('13 logs', (tester) async {
    await _shoot(tester, _frame(_seed(), const LogsPage()), '13_logs');
  });

  testWidgets('14 account sheet', (tester) async {
    await _shoot(
      tester,
      _frame(_seed(), const Scaffold(body: AccountsPage())),
      '14_account_sheet',
      after: () async {
        await tester.tap(find.text('Lin').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      },
    );
  });

  testWidgets('15 usage credit', (tester) async {
    await _shoot(
      tester,
      _frame(_seed(), const ShellPage(initialIndex: 1, autoCheck: false)),
      '15_usage_credit',
      after: () async {
        await tester.drag(find.byType(ListView).first, const Offset(0, -520));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('16 home models', (tester) async {
    await _shoot(
      tester,
      _frame(_seed(), const ShellPage(autoCheck: false)),
      '16_home_models',
      after: () async {
        await tester.drag(find.byType(ReorderableListView).first, const Offset(0, -620));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('17 usage breakdown', (tester) async {
    await _shoot(
      tester,
      _frame(_seed(), const ShellPage(initialIndex: 1, autoCheck: false)),
      '17_usage_breakdown',
      after: () async {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1250));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('18 manager home', (tester) async {
    final state = _seed(create: _NoNetworkAppState.new);
    state.site = Site(
      id: 'mgr',
      name: 'Manager 站点',
      baseUrl: 'https://mgr.example.com',
      apiKey: 'wbt_demo',
      mode: 'workbuddy-manager',
      authType: 'bearer',
    );
    state.sites = [state.site!];
    state.api = ManagerAdapter(
      baseUrl: state.site!.baseUrl,
      credential: state.site!.apiKey,
      authType: 'bearer',
    );
    // manager 只有单一积分单位 workbuddy:credits，覆盖 panel 注入的多平台积分条。
    const singleUnit = CreditUsage(
      key: 'workbuddy:credits',
      unit: 'workbuddy:credits',
      credits: 523.4,
      requests: 3610,
      creditSamples: 3610,
      creditTokens: 128400000,
      creditsPer1m: 4075.4,
    );
    UsageData managerUsage(UsageData src) => UsageData(
          totals: UsageTotals(
            requests: src.totals.requests,
            errors: src.totals.errors,
            promptTokens: src.totals.promptTokens,
            completionTokens: src.totals.completionTokens,
            totalTokens: src.totals.totalTokens,
            credits: src.totals.credits,
            creditSamples: src.totals.creditSamples,
            creditsPer1m: src.totals.creditsPer1m,
            creditUnits: const [singleUnit],
            cacheHitTokens: src.totals.cacheHitTokens,
            cacheMissTokens: src.totals.cacheMissTokens,
            avgLatencyMs: src.totals.avgLatencyMs,
            avgTokensPerSecond: src.totals.avgTokensPerSecond,
          ),
          byModel: src.byModel,
          byAccount: src.byAccount,
          byKey: src.byKey,
          series: src.series,
          buckets: src.buckets,
          generated: src.generated,
          since: src.since,
          windowFrom: src.windowFrom,
          windowTo: src.windowTo,
        );
    final today = managerUsage(mockToday());
    final week = managerUsage(mockWeek());
    state.todayUsage = today;
    state.weekUsage = week;
    state.debugUsageCache[RangePresetStrings.today] = today;
    state.debugUsageCache[RangePresetStrings.d7] = week;
    // 注入只读 realtime 快照，展示 manager 首页实时运行状态卡片。
    state.realtime = const RealtimeStats(
      available: true,
      clientInflight: 2,
      inflight: 2,
      rpm60: 10,
      rpm5m: 7.6,
      rpm3m: 10.7,
      peakConcurrency: 5,
      peakRpm: 36,
      capacity: 9,
      healthy: 2,
      sticky: 15,
      rpmSeries: [0, 0, 3, 5, 8, 6, 4, 7, 9, 10, 8, 6],
      concurrencySeries: [2, 3, 4, 3, 2, 3, 4, 5, 3, 2, 2, 2],
      updatedAt: 1798481724,
    );
    await _shoot(tester, _frame(state, const ShellPage(autoCheck: false)), '18_manager_home');
  });
}
