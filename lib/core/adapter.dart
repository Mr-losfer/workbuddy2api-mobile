/// 后端适配器契约：把不同上游（panel / manager）反射映射到既有展示模型。
/// UI 只通过 [BackendAdapter.supports] 判定能力边界，不按模式分叉渲染。
library;

import 'api.dart';
import 'models.dart';

/// 可降级 / 可开关的能力集合。
enum Capability {
  providers,
  packages,
  creditLog,
  capacity,
  expiry,
  accountNote,
  accountPriority,
  accountPause,
  accountResume,
  accountRevive,
  accountDisable,
  accountRemove,
  logs,
}

/// 当前模式不支持某项能力时抛出，避免产生无意义 404 与告警横幅。
class UnsupportedException implements Exception {
  final String capability;
  final SiteMode mode;

  const UnsupportedException(this.capability, this.mode);

  @override
  String toString() => '当前模式（${mode.value}）不支持 $capability';
}

/// 与 [ApiClient] 同名的 18 个取数 / 写操作方法，统一输出既有模型。
abstract class BackendAdapter {
  SiteMode get mode;

  bool supports(Capability c);

  Future<Overview> overview();

  Future<UsageData> usage({
    RangePreset preset = RangePreset.today,
    DateTime? from,
    DateTime? to,
  });

  Future<RequestMetrics> requestMetrics();

  Future<List<RequestEvent>> requestLogs({
    int limit = 200,
    String? from,
    String? to,
    String? outcome,
    String? model,
  });

  Future<List<AiModel>> models();

  Future<Map<String, dynamic>> version();

  Future<void> accountAction(String uid, String action);

  Future<void> checkinAll();

  Future<void> accountNote(String uid, String note);

  Future<void> accountPriority(String uid, int priority);

  Future<dynamic> accountLiveness(String uid);

  Future<ProvidersData> providers();

  Future<dynamic> providerAction(String id, String action,
      {Map<String, dynamic>? body});

  Future<dynamic> providerBatch(List<String> ids, String action);

  Future<PackagesData> packages();

  Future<CreditLogData> creditLog({
    int limit = 200,
    String? uid,
    String? source,
  });

  Future<List<LogEntry>> logs();

  Future<Overview> testConnection();

  /// 可选能力：manager 实时运行状态；panel 与未提供该接口的实现默认不支持。
  Future<RealtimeStats> realtime() async =>
      throw UnsupportedException('realtime', mode);
}

/// `workbuddy2api-panel` 适配器：逐方法委托现有 [ApiClient]，全能力支持。
class PanelAdapter extends BackendAdapter {
  PanelAdapter(this.client);

  final ApiClient client;

  @override
  SiteMode get mode => SiteMode.panel;

  @override
  bool supports(Capability c) => true;

  @override
  Future<Overview> overview() => client.overview();

  @override
  Future<UsageData> usage({
    RangePreset preset = RangePreset.today,
    DateTime? from,
    DateTime? to,
  }) => client.usage(preset: preset, from: from, to: to);

  @override
  Future<RequestMetrics> requestMetrics() => client.requestMetrics();

  @override
  Future<List<RequestEvent>> requestLogs({
    int limit = 200,
    String? from,
    String? to,
    String? outcome,
    String? model,
  }) => client.requestLogs(
        limit: limit,
        from: from,
        to: to,
        outcome: outcome,
        model: model,
      );

  @override
  Future<List<AiModel>> models() => client.models();

  @override
  Future<Map<String, dynamic>> version() => client.version();

  @override
  Future<void> accountAction(String uid, String action) =>
      client.accountAction(uid, action);

  @override
  Future<void> checkinAll() => client.checkinAll();

  @override
  Future<void> accountNote(String uid, String note) =>
      client.accountNote(uid, note);

  @override
  Future<void> accountPriority(String uid, int priority) =>
      client.accountPriority(uid, priority);

  @override
  Future<dynamic> accountLiveness(String uid) => client.accountLiveness(uid);

  @override
  Future<ProvidersData> providers() => client.providers();

  @override
  Future<dynamic> providerAction(String id, String action,
          {Map<String, dynamic>? body}) =>
      client.providerAction(id, action, body: body);

  @override
  Future<dynamic> providerBatch(List<String> ids, String action) =>
      client.providerBatch(ids, action);

  @override
  Future<PackagesData> packages() => client.packages();

  @override
  Future<CreditLogData> creditLog({
    int limit = 200,
    String? uid,
    String? source,
  }) => client.creditLog(limit: limit, uid: uid, source: source);

  @override
  Future<List<LogEntry>> logs() => client.logs();

  @override
  Future<Overview> testConnection() => client.testConnection();
}
