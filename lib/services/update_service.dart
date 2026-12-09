import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../core/api.dart';
import '../core/store.dart';

/// gh-proxy 前缀：国内直连 GitHub 很慢，更新清单与安装包都走代理。
const kGhProxy = 'https://gh-proxy.com/';

class ChangelogItem {
  final String type;
  final String text;
  final bool highlight;

  const ChangelogItem({this.type = 'change', required this.text, this.highlight = false});
}

class UpdateInfo {
  final String version;
  final int versionCode;
  final String apkUrl;
  final int sizeBytes;
  final String date;
  final String? releaseUrl;
  final List<ChangelogItem> changelog;
  final String notes;

  const UpdateInfo({
    required this.version,
    this.versionCode = 0,
    required this.apkUrl,
    this.sizeBytes = 0,
    this.date = '',
    this.releaseUrl,
    this.changelog = const [],
    this.notes = '',
  });

  String get sizeText => sizeBytes <= 0
      ? ''
      : '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';

  factory UpdateInfo.fromJson(Map<String, dynamic> j) {
    final rawLog = j['changelog'];
    final items = <ChangelogItem>[];
    if (rawLog is List) {
      for (final e in rawLog) {
        if (e is Map) {
          items.add(ChangelogItem(
            type: (e['type'] ?? 'change').toString(),
            text: (e['text'] ?? '').toString(),
            highlight: e['highlight'] == true,
          ));
        } else if (e is String) {
          items.add(ChangelogItem(text: e));
        }
      }
    }
    return UpdateInfo(
      version: (j['version'] ?? '').toString(),
      versionCode: (j['versionCode'] is num) ? (j['versionCode'] as num).toInt() : 0,
      apkUrl: (j['apk_url'] ?? '').toString(),
      sizeBytes: (j['size'] is num) ? (j['size'] as num).toInt() : 0,
      date: (j['date'] ?? '').toString(),
      releaseUrl: j['release_url']?.toString(),
      changelog: items,
      notes: (j['notes'] ?? '').toString(),
    );
  }
}

class UpdateService {
  static const owner = 'Mr-losfer';
  static const repo = 'workbuddy2api-mobile';

  static String get _manifestUrl =>
      '${kGhProxy}https://raw.githubusercontent.com/$owner/$repo/main/update.json';
  static String get _releaseApiUrl =>
      '${kGhProxy}https://api.github.com/repos/$owner/$repo/releases/latest';

  /// 检查更新。优先读仓库里的 update.json（字段最全），失败再退到 Releases API。
  static Future<UpdateInfo?> check() async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      validateStatus: (s) => s != null && s < 500,
    ));
    try {
      final res = await dio.get(_manifestUrl,
          options: Options(responseType: ResponseType.plain));
      if (res.statusCode == 200 && res.data is String) {
        final map = jsonDecode(res.data as String);
        if (map is Map<String, dynamic>) {
          final info = UpdateInfo.fromJson(map);
          if (info.version.isNotEmpty) return info;
        }
      }
    } catch (_) {}

    try {
      final res = await dio.get(_releaseApiUrl);
      if (res.statusCode == 200 && res.data is Map) {
        final j = res.data as Map;
        final tag = (j['tag_name'] ?? '').toString().replaceFirst('v', '');
        final body = (j['body'] ?? '').toString();
        final apk = (j['assets'] as List?)
                ?.whereType<Map>()
                .where((a) => (a['name'] ?? '').toString().endsWith('.apk'))
                .toList() ??
            const [];
        if (tag.isEmpty || apk.isEmpty) return null;
        final asset = apk.first;
        return UpdateInfo(
          version: tag,
          apkUrl: (asset['browser_download_url'] ?? '').toString(),
          sizeBytes: (asset['size'] is num) ? (asset['size'] as num).toInt() : 0,
          date: (j['published_at'] ?? '').toString(),
          releaseUrl: (j['html_url'] ?? '').toString(),
          changelog: parseMarkdownBody(body),
          notes: body,
        );
      }
    } catch (_) {}
    return null;
  }

  static List<ChangelogItem> parseMarkdownBody(String body) {
    final items = <ChangelogItem>[];
    for (final line in body.split('\n')) {
      final t = line.trim();
      if (!t.startsWith('-') && !t.startsWith('*')) continue;
      var text = t.substring(1).trim();
      if (text.isEmpty) continue;
      var highlight = false;
      if (text.contains('**')) {
        highlight = true;
        text = text.replaceAll('**', '');
      }
      items.add(ChangelogItem(text: text, highlight: highlight));
    }
    return items;
  }

  /// 语义化版本比较：返回 a 是否比 b 新。
  static bool isNewer(String a, String b) {
    List<int> parse(String v) => v
        .replaceAll(RegExp(r'^v'), '')
        .split(RegExp(r'[.+-]'))
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final x = parse(a);
    final y = parse(b);
    for (var i = 0; i < 3; i++) {
      final xv = i < x.length ? x[i] : 0;
      final yv = i < y.length ? y[i] : 0;
      if (xv != yv) return xv > yv;
    }
    return false;
  }

  static String proxyUrl(String url) {
    if (url.startsWith(kGhProxy)) return url;
    if (url.contains('github.com') || url.contains('githubusercontent.com')) {
      return '$kGhProxy$url';
    }
    return url;
  }

  /// 下载安装包到私有目录，返回文件路径。优先 gh-proxy，失败回退直连。
  static Future<String> download(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final dir = await getApplicationSupportDirectory();
    final updateDir = Directory('${dir.path}/updates');
    if (!await updateDir.exists()) await updateDir.create(recursive: true);
    final path = '${updateDir.path}/wb-panel-${info.version}.apk';

    final file = File(path);
    if (await file.exists() && await file.length() > 100 * 1024) {
      // 已下过且大小一致时直接复用
      if (info.sizeBytes == 0 || await file.length() == info.sizeBytes) return path;
      await file.delete();
    }

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 10),
      followRedirects: true,
    ));

    Future<void> fetch(String url) async {
      await dio.download(url, path, onReceiveProgress: onProgress,
          deleteOnError: true);
    }

    final proxied = proxyUrl(info.apkUrl);
    try {
      await fetch(proxied);
    } catch (_) {
      if (proxied != info.apkUrl) {
        await fetch(info.apkUrl);
      } else {
        rethrow;
      }
    }

    final len = await file.length();
    if (len < 100 * 1024) {
      throw ApiException('下载的安装包不完整，请重试');
    }
    return path;
  }

  static Future<void> markChecked() => Store.setLastUpdateCheck(DateTime.now());
}
