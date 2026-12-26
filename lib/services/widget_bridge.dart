import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/models.dart';

/// 与原生（桌面小组件 / 后台任务 / 通知 / 安装器）通信的桥。
class WidgetBridge {
  static const _channel = MethodChannel('com.losfer.wb_panel/native');

  /// 把站点凭据与刷新策略交给原生：WorkManager 在后台按这个配置刷新小组件与告警。
  static Future<void> configure({
    required Site? site,
    required int intervalMinutes,
    required bool background,
    required bool notify,
    required int notifyRate,
    required bool notificationsGranted,
    String? mode,
    String? authType,
    String? token,
  }) async {
    if (site == null) return;
    try {
      await _channel.invokeMethod('configure', {
        'url': site.baseUrl,
        'key': site.apiKey,
        'name': site.name,
        'interval': intervalMinutes,
        'background': background,
        'notify': notify,
        'rate': notifyRate,
        'notificationsGranted': notificationsGranted,
        'mode': mode ?? SiteMode.panel.value,
        'authType': authType ?? 'bearer',
        'token': token ?? '',
      });
    } on PlatformException catch (_) {}
    on MissingPluginException catch (_) {}
  }

  /// 把最新一次拉取到的快照推给原生，用于小组件展示。
  static Future<void> pushSnapshot({
    required Site site,
    required Overview overview,
    required UsageData today,
    String? modelId,
    double? capacityTokens,
    double? usedTokens,
  }) async {
    final payload = <String, dynamic>{
      'site': site.name,
      'url': site.baseUrl,
      'total': overview.total,
      'healthy': overview.healthy,
      'cooling': overview.cooling,
      'disabled': overview.disabled,
      'paused': overview.paused,
      'in_flight': overview.inFlightFull,
      'today_tokens': today.totals.totalTokens,
      'today_requests': today.totals.requests,
      'today_errors': today.totals.errors,
      'success_rate': today.totals.successRate,
      'model': modelId ?? '',
      'capacity': capacityTokens ?? 0,
      'used': usedTokens ?? today.totals.totalTokens.toDouble(),
      'version': overview.version,
      'updated_at': DateTime.now().toIso8601String(),
    };
    try {
      await _channel.invokeMethod('pushSnapshot', {'json': jsonEncode(payload)});
    } on PlatformException catch (_) {}
    on MissingPluginException catch (_) {}
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestNotificationPermission');
      return ok ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  static Future<bool> hasNotificationPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('hasNotificationPermission');
      return ok ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  /// 打开系统安装器安装已下载的 APK。
  static Future<bool> installApk(String path) async {
    try {
      final ok = await _channel.invokeMethod<bool>('installApk', {'path': path});
      return ok ?? false;
    } on PlatformException catch (e) {
      throw Exception(e.message ?? '无法启动安装器');
    } on MissingPluginException catch (_) {
      throw Exception('当前环境不支持应用内安装');
    }
  }

  static Future<void> refreshWidgets() async {
    try {
      await _channel.invokeMethod('refreshWidgets');
    } on PlatformException catch (_) {}
    on MissingPluginException catch (_) {}
  }
}
