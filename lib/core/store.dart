import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 本地持久化：站点、首页布局、提醒阈值、小组件刷新频率。
/// API 密钥优先放进系统 KeyStore（flutter_secure_storage），不可用时回落到私有 SP。
class Store {
  static const _kSites = 'sites_json';
  static const _kCurrent = 'current_site';
  static const _kHomeOrder = 'home_order';
  static const _kHomeHidden = 'home_hidden';
  static const _kTheme = 'theme_mode';
  static const _kWidgetInterval = 'widget_interval';
  static const _kBackground = 'background_enabled';
  static const _kNotify = 'notify_enabled';
  static const _kNotifyRate = 'notify_rate';
  static const _kAutoUpdate = 'auto_update';
  static const _kCapacityModel = 'capacity_model';
  static const _kSkippedVersion = 'skipped_version';
  static const _kLastUpdateCheck = 'last_update_check';
  static const _kKeyPrefix = 'apikey_';

  static late SharedPreferences _sp;
  static final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static final Map<String, String> _keyCache = {};

  static Future<void> init() async {
    _sp = await SharedPreferences.getInstance();
  }

  // ---------- 站点 ----------

  static List<Site> loadSites() {
    final raw = _sp.getString(_kSites);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map<String, dynamic>>()
          .map((j) {
            final site = Site.fromJson(j);
            site.apiKey = _keyCache[site.id] ?? (j['apiKey'] as String? ?? '');
            return site;
          })
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// `mode` / `authType` 随 [Site.toJson] 自动落入 `sites_json`；
  /// 凭据键 `_kKeyPrefix` 保持不变，老站点零迁移。
  static Future<void> saveSites(List<Site> sites) async {
    final list = sites.map((s) {
      _keyCache[s.id] = s.apiKey;
      final j = s.toJson();
      j.remove('apiKey');
      return j;
    }).toList();
    await _sp.setString(_kSites, jsonEncode(list));
    for (final s in sites) {
      try {
        await _secure.write(key: '$_kKeyPrefix${s.id}', value: s.apiKey);
      } catch (_) {
        // 部分 ROM 的 KeyStore 不可用：内存缓存 + SP 仍能工作
        await _sp.setString('${_kKeyPrefix}${s.id}', s.apiKey);
      }
    }
  }

  static Future<void> loadKeys(List<Site> sites) async {
    for (final s in sites) {
      if (s.apiKey.isNotEmpty) continue;
      try {
        final v = await _secure.read(key: '$_kKeyPrefix${s.id}');
        if (v != null && v.isNotEmpty) {
          s.apiKey = v;
          continue;
        }
      } catch (_) {}
      s.apiKey = _sp.getString('${_kKeyPrefix}${s.id}') ?? '';
    }
  }

  static String? currentSiteId() => _sp.getString(_kCurrent);
  static Future<void> setCurrentSite(String id) => _sp.setString(_kCurrent, id);

  // ---------- 首页布局 ----------

  static List<HomeSection> homeOrder() {
    final raw = _sp.getString(_kHomeOrder);
    if (raw == null) return HomeSection.values;
    final ids = raw.split(',').where((e) => e.isNotEmpty).toList();
    final result = <HomeSection>[];
    for (final id in ids) {
      final section = HomeSection.values.where((s) => s.name == id).firstOrNull;
      if (section != null) result.add(section);
    }
    for (final s in HomeSection.values) {
      if (!result.contains(s)) result.add(s);
    }
    return result;
  }

  static Future<void> saveHomeOrder(List<HomeSection> order) =>
      _sp.setString(_kHomeOrder, order.map((e) => e.name).join(','));

  static Set<HomeSection> homeHidden() {
    final raw = _sp.getString(_kHomeHidden);
    if (raw == null || raw.isEmpty) return {};
    final ids = raw.split(',').toSet();
    return HomeSection.values.where((s) => ids.contains(s.name)).toSet();
  }

  static Future<void> saveHomeHidden(Set<HomeSection> hidden) =>
      _sp.setString(_kHomeHidden, hidden.map((e) => e.name).join(','));

  // ---------- 偏好 ----------

  static ThemeMode themeMode() {
    return switch (_sp.getString(_kTheme)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static Future<void> setThemeMode(ThemeMode mode) =>
      _sp.setString(_kTheme, switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      });

  static int widgetInterval() => _sp.getInt(_kWidgetInterval) ?? 30;
  static Future<void> setWidgetInterval(int minutes) =>
      _sp.setInt(_kWidgetInterval, minutes);

  static bool backgroundEnabled() => _sp.getBool(_kBackground) ?? true;
  static Future<void> setBackgroundEnabled(bool v) =>
      _sp.setBool(_kBackground, v);

  static bool notifyEnabled() => _sp.getBool(_kNotify) ?? true;
  static Future<void> setNotifyEnabled(bool v) => _sp.setBool(_kNotify, v);

  static int notifyRate() => _sp.getInt(_kNotifyRate) ?? 80;
  static Future<void> setNotifyRate(int v) => _sp.setInt(_kNotifyRate, v);

  static bool autoUpdate() => _sp.getBool(_kAutoUpdate) ?? true;
  static Future<void> setAutoUpdate(bool v) => _sp.setBool(_kAutoUpdate, v);

  static String? capacityModel() => _sp.getString(_kCapacityModel);
  static Future<void> setCapacityModel(String id) =>
      _sp.setString(_kCapacityModel, id);

  static String? skippedVersion() => _sp.getString(_kSkippedVersion);
  static Future<void> setSkippedVersion(String v) =>
      _sp.setString(_kSkippedVersion, v);

  static DateTime? lastUpdateCheck() {
    final ms = _sp.getInt(_kLastUpdateCheck);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  static Future<void> setLastUpdateCheck(DateTime t) =>
      _sp.setInt(_kLastUpdateCheck, t.millisecondsSinceEpoch);
}
