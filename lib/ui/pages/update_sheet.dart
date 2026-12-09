import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/store.dart';
import '../../services/update_service.dart';
import '../../services/widget_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// 启动后静默检查更新：有新版且未被跳过时弹窗。
Future<void> autoCheckUpdate(BuildContext context, String currentVersion) async {
  if (!Store.autoUpdate()) return;
  final last = Store.lastUpdateCheck();
  if (last != null && DateTime.now().difference(last).inHours < 6) return;

  final info = await UpdateService.check();
  await UpdateService.markChecked();
  if (!context.mounted || info == null) return;
  if (!UpdateService.isNewer(info.version, currentVersion)) return;
  if (Store.skippedVersion() == info.version) return;
  await showUpdateDialog(context, info, currentVersion);
}

/// 手动检查更新。
Future<void> manualCheckUpdate(BuildContext context, String currentVersion) async {
  final messenger = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _CheckingDialog(),
  );
  UpdateInfo? info;
  String? error;
  try {
    info = await UpdateService.check();
    await UpdateService.markChecked();
  } catch (e) {
    error = '$e';
  }
  if (!context.mounted) return;
  Navigator.of(context).pop();

  if (error != null) {
    messenger.showSnackBar(SnackBar(content: Text('检查更新失败：$error')));
    return;
  }
  if (info == null) {
    messenger.showSnackBar(const SnackBar(content: Text('暂时获取不到更新信息，请稍后再试')));
    return;
  }
  if (!UpdateService.isNewer(info.version, currentVersion)) {
    messenger.showSnackBar(SnackBar(content: Text('已是最新版本 v$currentVersion')));
    return;
  }
  await showUpdateDialog(context, info, currentVersion);
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo info, String currentVersion) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateDialog(info: info, currentVersion: currentVersion),
  );
}

class _CheckingDialog extends StatelessWidget {
  const _CheckingDialog();

  @override
  Widget build(BuildContext context) {
    return const Dialog(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 26, vertical: 22),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 14),
            Text('正在检查更新…', style: TextStyle(fontSize: 13.5)),
          ],
        ),
      ),
    );
  }
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.info, required this.currentVersion});

  final UpdateInfo info;
  final String currentVersion;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  bool _downloading = false;
  bool _installing = false;
  String? _error;

  Future<void> _start() async {
    setState(() {
      _downloading = true;
      _error = null;
    });
    try {
      final path = await UpdateService.download(
        widget.info,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
            if (total > 0) _progress = received / total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _installing = true;
      });
      final ok = await WidgetBridge.installApk(path);
      if (!mounted) return;
      setState(() => _installing = false);
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = '未启动安装器，请检查「安装未知应用」权限');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _installing = false;
        _error = '下载失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final info = widget.info;
    final busy = _downloading || _installing;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 40),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.system_update_rounded,
                            size: 20, color: theme.colorScheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('发现新版本', style: theme.textTheme.titleMedium?.copyWith(fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(
                            'v${widget.currentVersion}  →  v${info.version}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11.5,
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (info.sizeText.isNotEmpty)
                        Text(info.sizeText, style: theme.textTheme.labelSmall),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('更新内容', style: theme.textTheme.labelSmall?.copyWith(fontSize: 11)),
                    const SizedBox(height: 10),
                    if (info.changelog.isEmpty)
                      Text(
                        info.notes.isEmpty ? '本次更新包含稳定性改进与细节优化。' : info.notes,
                        style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
                      )
                    else
                      for (final item in info.changelog) _ChangeLine(item: item),
                  ],
                ),
              ),
            ),
            if (_downloading || _installing) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _installing ? '正在启动安装器…' : '下载中 ${(_progress * 100).toStringAsFixed(0)}%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        if (_total > 0)
                          Text(
                            '${(_received / 1024 / 1024).toStringAsFixed(1)} / ${(_total / 1024 / 1024).toStringAsFixed(1)} MB',
                            style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _installing ? null : (_total > 0 ? _progress : null),
                        minHeight: 5,
                        backgroundColor: colors.grid,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.danger, fontSize: 11.5),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            Store.setSkippedVersion(widget.info.version);
                            Navigator.of(context).pop();
                          },
                    child: Text(busy ? '' : '跳过此版本', style: const TextStyle(fontSize: 12.5)),
                  ),
                  const Spacer(),
                  if (!busy)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('稍后'),
                    ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: busy ? null : _start,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    child: Text(_downloading
                        ? '下载中…'
                        : _installing
                            ? '安装中…'
                            : '立即更新'),
                  ),
                ],
              ),
            ),
            if (!busy)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 12, color: theme.textTheme.labelSmall?.color),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '安装包经 gh-proxy 加速下载，安装时需允许「安装未知应用」',
                        style: theme.textTheme.labelSmall?.copyWith(fontSize: 9.5),
                      ),
                    ),
                    if (info.releaseUrl != null)
                      GestureDetector(
                        onTap: () => launchUrl(Uri.parse(info.releaseUrl!),
                            mode: LaunchMode.externalApplication),
                        child: Text(
                          '发布页',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 9.5,
                            color: theme.colorScheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChangeLine extends StatelessWidget {
  const _ChangeLine({required this.item});
  final ChangelogItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final (icon, color) = switch (item.type) {
      'feature' => (Icons.auto_awesome_rounded, theme.colorScheme.primary),
      'fix' => (Icons.build_circle_outlined, colors.success),
      'perf' => (Icons.speed_rounded, colors.warning),
      'ui' => (Icons.palette_outlined, colors.chartAlt),
      _ => (Icons.circle, colors.info),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.only(
        left: item.highlight ? 10 : 0,
        top: item.highlight ? 8 : 0,
        bottom: item.highlight ? 8 : 0,
        right: item.highlight ? 10 : 0,
      ),
      decoration: item.highlight
          ? BoxDecoration(
              color: color.withOpacity(0.07),
              borderRadius: BorderRadius.circular(9),
              border: Border(left: BorderSide(color: color, width: 3)),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 13, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.text,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: item.highlight ? 12.5 : 12,
                height: 1.55,
                fontWeight: item.highlight ? FontWeight.w700 : FontWeight.w400,
                color: item.highlight ? theme.colorScheme.onSurface : theme.textTheme.bodySmall?.color,
              ),
            ),
          ),
          if (item.highlight)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Pill(label: '重点', color: color, dense: true),
            ),
        ],
      ),
    );
  }
}
