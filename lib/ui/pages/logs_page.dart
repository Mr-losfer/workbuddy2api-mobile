import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum _LogLevel { all, warn, error }

enum _LogChannel { all, task, sys, checkin }

String _levelOf(String text) {
  if (RegExp(r'error|失败|错误', caseSensitive: false).hasMatch(text)) return 'error';
  if (RegExp(r'warn|冷却|熔断', caseSensitive: false).hasMatch(text)) return 'warn';
  return 'info';
}

/// 运行日志：面板内存里的最近 500 行任务 / 系统日志，支持频道、级别与关键字筛选。
class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  final TextEditingController _search = TextEditingController();
  List<LogEntry> _entries = const [];
  bool _loading = true;
  String? _error;
  _LogChannel _ch = _LogChannel.all;
  _LogLevel _level = _LogLevel.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final list = await context.read<AppState>().fetchLogs();
      if (!mounted) return;
      setState(() {
        _entries = list;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<LogEntry> _filtered(_LogChannel channel) {
    final kw = _search.text.trim().toLowerCase();
    final out = <LogEntry>[];
    for (final e in _entries.reversed) {
      if (channel == _LogChannel.task && e.ch != 'task') continue;
      if (channel == _LogChannel.sys && e.ch != 'sys') continue;
      if (channel == _LogChannel.checkin && e.ch != 'checkin') continue;
      if (_level != _LogLevel.all) {
        final lv = _levelOf(e.text);
        if (_level == _LogLevel.error && lv != 'error') continue;
        if (_level == _LogLevel.warn && lv == 'info') continue;
      }
      if (kw.isNotEmpty && !e.text.toLowerCase().contains(kw)) continue;
      out.add(e);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<AppState>();
    final managerChannels = state.api?.mode == SiteMode.manager;
    final channels = managerChannels
        ? const [_LogChannel.all, _LogChannel.task, _LogChannel.checkin]
        : const [_LogChannel.all, _LogChannel.task, _LogChannel.sys];
    final effectiveChannel =
        managerChannels && _ch == _LogChannel.sys ? _LogChannel.checkin : _ch;
    final list = _filtered(effectiveChannel);
    final errorCount = _entries.where((e) => _levelOf(e.text) == 'error').length;

    return Scaffold(
      appBar: AppBar(title: const Text('运行日志')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: '搜索日志内容',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: FilterChips<_LogChannel>(
                  values: channels,
                  selected: effectiveChannel,
                  labelOf: (v) => switch (v) {
                    _LogChannel.all => '全部',
                    _LogChannel.task => '任务',
                    _LogChannel.sys => '系统',
                    _LogChannel.checkin => '签到',
                  },
                  onSelect: (v) => setState(() => _ch = v),
                  padding: const EdgeInsets.only(left: 16, right: 8),
                ),
              ),
              PopupMenuButton<_LogLevel>(
                initialValue: _level,
                onSelected: (v) => setState(() => _level = v),
                color: Theme.of(context).cardTheme.color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                itemBuilder: (_) => [
                  for (final v in _LogLevel.values)
                    PopupMenuItem(
                      value: v,
                      height: 38,
                      child: Text(
                        switch (v) {
                          _LogLevel.all => '全部级别',
                          _LogLevel.warn => '警告及以上',
                          _LogLevel.error => '仅错误',
                        },
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
                child: Container(
                  margin: const EdgeInsets.only(right: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        switch (_level) {
                          _LogLevel.all => '全部级别',
                          _LogLevel.warn => '警告及以上',
                          _LogLevel.error => '仅错误',
                        },
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_drop_down_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
            child: Row(
              children: [
                Text('${list.length} 行 · 最新在上', style: theme.textTheme.labelSmall),
                const Spacer(),
                if (errorCount > 0)
                  Text('$errorCount 条错误', style: theme.textTheme.labelSmall?.copyWith(color: context.colors.danger)),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              color: theme.colorScheme.primary,
              backgroundColor: Theme.of(context).cardTheme.color,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                children: [
                  if (_loading && _entries.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 50),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
                    )
                  else if (_error != null && _entries.isEmpty)
                    EmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: '读不到运行日志',
                      description: _error,
                      action: FilledButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('重试'),
                      ),
                    )
                  else if (list.isEmpty)
                    EmptyState(
                      icon: Icons.article_outlined,
                      title: _entries.isEmpty ? '还没有运行日志' : '没有匹配的日志',
                      description: _entries.isEmpty
                          ? '定时任务和网关心跳运行后，会在这里留下记录'
                          : '换个频道、级别或关键字试试',
                    )
                  else
                    for (final e in list) ...[
                      _LogTile(entry: e),
                      const SizedBox(height: 6),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final lv = _levelOf(entry.text);
    final lvColor = lv == 'error'
        ? colors.danger
        : lv == 'warn'
            ? colors.warning
            : colors.info;
    final isTask = entry.isTask;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 34,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: lv == 'info' ? theme.colorScheme.primary.withOpacity(0.35) : lvColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (isTask ? theme.colorScheme.primary : colors.info).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        entry.ch == 'checkin' ? '签到' : (isTask ? '任务' : '系统'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: isTask ? theme.colorScheme.primary : colors.info,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      Fmt.time(entry.ts),
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                    ),
                    if (lv != 'info') ...[
                      const SizedBox(width: 6),
                      Text(
                        lv == 'error' ? 'ERROR' : 'WARN',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: lvColor),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  entry.text,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
