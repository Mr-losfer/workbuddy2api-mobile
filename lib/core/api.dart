import 'package:dio/dio.dart';

import 'models.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);

  @override
  String toString() => message;
}

class AuthException extends ApiException {
  AuthException([String message = '密钥无效或已过期']) : super(message, 401);
}

/// 时间范围预设，与 Web 面板的 timerange.ts 保持同一口径。
enum RangePreset {
  today('今天'),
  h24('24 小时'),
  d3('3 天'),
  d7('7 天'),
  d30('30 天'),
  all('全部'),
  custom('自定义');

  const RangePreset(this.label);
  final String label;

  String get query {
    return switch (this) {
      RangePreset.today => 'from=${_todaySeconds()}',
      RangePreset.h24 => 'hours=24',
      RangePreset.d3 => 'hours=72',
      RangePreset.d7 => 'hours=168',
      RangePreset.d30 => 'hours=720',
      RangePreset.all => 'hours=0',
      RangePreset.custom => 'hours=24',
    };
  }

  static int _todaySeconds() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 1000;
  }
}

String normalizeBaseUrl(String raw) {
  var v = raw.trim();
  if (v.isEmpty) return v;
  if (!v.startsWith('http://') && !v.startsWith('https://')) {
    v = 'https://$v';
  }
  while (v.endsWith('/')) {
    v = v.substring(0, v.length - 1);
  }
  if (v.endsWith('/panel')) {
    v = v.substring(0, v.length - '/panel'.length);
  }
  return v;
}

class ApiClient {
  final String baseUrl;
  final String apiKey;

  /// 接口根路径：panel 为 `/panel/api`，manager 为 `/api`。默认保持不变。
  final String root;

  /// `'bearer'` 或 `'cookie'`，默认 `'bearer'`。
  final String authType;
  late final Dio _dio;

  ApiClient({
    required String baseUrl,
    required String apiKey,
    this.root = '/panel/api',
    this.authType = 'bearer',
  })  : baseUrl = normalizeBaseUrl(baseUrl),
        apiKey = apiKey.trim() {
    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 12),
      headers: {
        if (apiKey.isNotEmpty)
          (authType == 'cookie' ? 'Cookie' : 'Authorization'): authHeader,
        'Accept': 'application/json',
      },
      validateStatus: (s) => s != null && s < 500,
    ));
  }

  String get _root => '$baseUrl$root';

  /// 供测试与原生桥对齐的鉴权头值。
  String get authHeader => authType == 'cookie'
      ? (apiKey.startsWith('wb_session=') ? apiKey : 'wb_session=$apiKey')
      : 'Bearer $apiKey';

  Future<dynamic> requestGet(String path, {Map<String, dynamic>? query}) =>
      _get(path, query: query);

  Future<dynamic> requestPost(
    String path, {
    Object? data,
    Duration? receiveTimeout,
  }) => _post(path, data: data, receiveTimeout: receiveTimeout);

  Future<dynamic> _get(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get('$_root/$path', queryParameters: query);
      return _handle(res);
    } on DioException catch (e) {
      throw ApiException(_dioMessage(e));
    }
  }

  Future<dynamic> _post(String path,
      {Object? data, Duration? receiveTimeout}) async {
    try {
      final res = await _dio.post(
        '$_root/$path',
        data: data ?? {},
        options: receiveTimeout == null
            ? null
            : Options(receiveTimeout: receiveTimeout),
      );
      return _handle(res);
    } on DioException catch (e) {
      throw ApiException(_dioMessage(e));
    }
  }

  /// 无鉴权探测站点模式：先 `/api/healthz` 命中 manager，再 `/panel/api/overview` 命中 panel。
  /// 先于凭据发送，避免 manager 的 401 干扰识别。
  static Future<SiteMode> detectMode(String baseUrl) async {
    final normalized = normalizeBaseUrl(baseUrl);
    if (normalized.isEmpty) throw ApiException('请填写站点域名');
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 12),
      headers: const {'Accept': 'application/json'},
      validateStatus: (s) => s != null && s < 500,
    ));
    try {
      final health = await dio.get('$normalized/api/healthz');
      if (health.statusCode == 200 &&
          health.data is Map &&
          health.data['service'] == 'workbuddy-manager') {
        return SiteMode.manager;
      }
    } on DioException catch (_) {
      // 继续回退探测 panel
    }
    try {
      final panel = await dio.get('$normalized/panel/api/overview');
      if ((panel.statusCode ?? 0) < 400 && panel.data is Map) {
        return SiteMode.panel;
      }
    } on DioException catch (_) {
      // 两种模式均未命中
    }
    throw ApiException('无法识别站点模式，请手动选择');
  }

  /// 用户名密码换取 manager 会话 Cookie；返回 `wb_session=<token>` 存入 [Site.apiKey]。
  /// dio 默认不持久化 Cookie，故由 `authType='cookie'` 显式发送 `Cookie` 头。
  static Future<String> loginManager(
    String baseUrl,
    String username,
    String password,
  ) async {
    final normalized = normalizeBaseUrl(baseUrl);
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 12),
      headers: const {'Accept': 'application/json'},
      validateStatus: (s) => s != null && s < 500,
    ));
    Response res;
    try {
      res = await dio.post(
        '$normalized/api/login',
        data: {'username': username, 'password': password},
      );
    } on DioException catch (e) {
      throw ApiException(_dioMessage(e));
    }
    final status = res.statusCode ?? 0;
    if (status == 401 || status == 403) {
      throw AuthException('用户名或密码错误');
    }
    if (status >= 400) {
      final body = res.data;
      final msg = body is Map
          ? (body['detail']?.toString() ?? body['error']?.toString() ?? 'HTTP $status')
          : 'HTTP $status';
      throw ApiException(msg, status);
    }
    final cookies = res.headers['set-cookie'] as Object?;
    final rawCookies = <String>[];
    if (cookies is Iterable) {
      for (final c in cookies) {
        rawCookies.add(c.toString());
      }
    } else if (cookies is String) {
      rawCookies.add(cookies);
    }
    for (final c in rawCookies) {
      final match = RegExp(r'wb_session=([^;]+)').firstMatch(c);
      if (match != null) return 'wb_session=${match.group(1)}';
    }
    throw AuthException('登录失败：未返回会话 Cookie');
  }

  dynamic _handle(Response res) {
    final status = res.statusCode ?? 0;
    if (status == 401 || status == 403) {
      throw AuthException();
    }
    if (status >= 400) {
      final body = res.data;
      final msg = body is Map ? (body['error']?.toString() ?? 'HTTP $status') : 'HTTP $status';
      throw ApiException(msg, status);
    }
    return res.data;
  }

  static String _dioMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return '连接超时，请检查域名与网络';
      case DioExceptionType.connectionError:
        return '无法连接到站点，请检查域名 / HTTPS 证书';
      case DioExceptionType.badCertificate:
        return 'HTTPS 证书校验失败';
      case DioExceptionType.cancel:
        return '请求已取消';
      default:
        final msg = e.response?.data;
        if (msg is Map && msg['error'] != null) return msg['error'].toString();
        return e.message ?? '网络请求失败';
    }
  }

  Future<Overview> overview() async {
    final data = await _get('overview');
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return Overview.fromJson(data);
  }

  Future<UsageData> usage({RangePreset preset = RangePreset.today, DateTime? from, DateTime? to}) async {
    final q = <String, dynamic>{};
    if (preset == RangePreset.custom && from != null && to != null) {
      q['from'] = from.millisecondsSinceEpoch ~/ 1000;
      q['to'] = to.millisecondsSinceEpoch ~/ 1000;
    } else {
      final parts = preset.query.split('=');
      q[parts[0]] = parts[1];
    }
    final data = await _get('usage', query: q);
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return UsageData.fromJson(data);
  }

  Future<RequestMetrics> requestMetrics() async {
    final data = await _get('request_metrics');
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return RequestMetrics.fromJson(data);
  }

  Future<List<RequestEvent>> requestLogs({
    int limit = 200,
    String? from,
    String? to,
    String? outcome,
    String? model,
  }) async {
    final data = await _get('request_logs', query: {
      'limit': limit,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (outcome != null && outcome.isNotEmpty) 'outcome': outcome,
      if (model != null && model.isNotEmpty) 'model': model,
    });
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    final list = data['entries'];
    if (list is! List) return const [];
    return list.whereType<Map<String, dynamic>>().map(RequestEvent.fromJson).toList();
  }

  Future<List<AiModel>> models() async {
    final data = await _get('models');
    final list = data is List ? data : (data is Map ? data['models'] : null);
    if (list is! List) return const [];
    return list.whereType<Map<String, dynamic>>().map(AiModel.fromJson).toList();
  }

  Future<Map<String, dynamic>> version() async {
    final data = await _get('version');
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  /// 单号运维操作：revive / pause / resume / disable / remove / checkin / balance
  Future<void> accountAction(String uid, String action) async {
    await _post('accounts/$uid/$action');
  }

  Future<void> checkinAll() async {
    await _post('checkin_all');
  }

  /// 修改账号备注（传空字符串即清除）。
  Future<void> accountNote(String uid, String note) async {
    await _post('accounts/$uid/note', data: {'note': note});
  }

  /// 修改账号优先级（0～99，越小越先用）。
  Future<void> accountPriority(String uid, int priority) async {
    await _post('accounts/$uid/priority', data: {'priority': priority});
  }

  /// 单号测活：发一条最短的真实对话，返回 {result, reply}。
  Future<dynamic> accountLiveness(String uid) async {
    return _post('accounts/$uid/liveness', data: const {});
  }

  // ---------- 平台账号（Trae / Qoder / 商汤小浣熊，1.16.0-beta.12+） ----------

  Future<ProvidersData> providers() async {
    final data = await _get('providers');
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return ProvidersData.fromJson(data);
  }

  /// 单号操作：liveness / quota / checkin / raccoon/mobile-reward
  Future<dynamic> providerAction(String id, String action, {Map<String, dynamic>? body}) async {
    return _post('providers/accounts/${Uri.encodeComponent(id)}/$action', data: body ?? const {});
  }

  /// 批量操作：liveness / checkin
  Future<dynamic> providerBatch(List<String> ids, String action) async {
    return _post('providers/batch', data: {'ids': ids, 'action': action});
  }

  // ---------- 积分与日志 ----------

  Future<PackagesData> packages() async {
    final data = await _get('packages');
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return PackagesData.fromJson(data);
  }

  Future<CreditLogData> creditLog({int limit = 200, String? uid, String? source}) async {
    final data = await _get('credit_log', query: {
      'limit': limit,
      if (uid != null && uid.isNotEmpty) 'uid': uid,
      if (source != null && source.isNotEmpty) 'source': source,
    });
    if (data is! Map<String, dynamic>) throw ApiException('返回格式异常');
    return CreditLogData.fromJson(data);
  }

  Future<List<LogEntry>> logs() async {
    final data = await _get('logs');
    final list = data is Map<String, dynamic> ? data['entries'] : null;
    if (list is! List) return const [];
    return list.whereType<Map<String, dynamic>>().map(LogEntry.fromJson).toList();
  }

  /// 连通性测试：返回站点版本号与账号数。
  Future<Overview> testConnection() => overview();
}
