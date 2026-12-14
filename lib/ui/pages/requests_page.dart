import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum _OutcomeFilter {
  all('全部'),
  success('成功'),
  error('错误'),
  interrupted('中断');

  const _OutcomeFilter(this.label);
  final String label;

  bool match(RequestEvent e) {
    return switch (this) {
      _OutcomeFilter.all => true,
      _OutcomeFilter.success => e.outcome == 'success',
      _OutcomeFilter.error =>
        e.outcome == 'http_error' || e.outcome == 'stream_error' || e.outcome == 'ledger_pending',
      _OutcomeFilter.interrupted => e.outcome == 'interrupted',
    };
  }
}

class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key});

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  final TextEditingController _search = TextEditingController();
  _OutcomeFilter _filter = _OutcomeFilter.all;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadRequests();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final state = context.read<AppState>();
    await Future.wait([state.refresh(silent: true), state.loadRequests()]);
  }

  List<RequestEvent> _filtered(AppState state) {
    final kw = _search.text.trim().toLowerCase();
    return state.requestLogs.where((e) {
      if (!_filter.match(e)) return false;
      if (kw.isEmpty) return true;
      final text = [
        e.model,
        e.account,
        e.accountId,
        e.clientIp,
        e.userAgent,
        e.apiKey,
        e.error,
        e.requestId,
        e.proxy,
      ].whereType<String>().join(' ').toLowerCase();
      return text.contains(kw);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final list = _filtered(state);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: '搜索模型 / 账号 / IP / 请求 ID',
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
            ],
          ),
        ),
        FilterChips<_OutcomeFilter>(
          values: _OutcomeFilter.values,
          selected: _filter,
          labelOf: (v) => v.label,
          onSelect: (v) => setState(() => _filter = v),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text('${list.length} 条记录', style: theme.textTheme.labelSmall),
              const Spacer(),
              Text('默认最近请求', style: theme.textTheme.labelSmall),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: theme.colorScheme.primary,
            backgroundColor: Theme.of(context).cardTheme.color,
            child: list.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 60),
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: state.requestLogs.isEmpty ? '还没有请求记录' : '没有匹配的记录',
                        description: state.requestLogs.isEmpty
                            ? '网关收到请求后，这里会实时出现明细'
                            : '换个关键字或筛选条件试试',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: list.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      if (i == list.length) return _footer(context, state);
                      return AppCard(
                        padding: EdgeInsets.zero,
                        onTap: () => showRequestDetail(context, list[i]),
                        child: RequestTile(event: list[i]),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context, AppState state) {
    final theme = Theme.of(context);
    if (state.requestLimit >= 1000) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(child: Text('已经显示最近 1000 条', style: theme.textTheme.labelSmall)),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: TextButton.icon(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  await state.loadMoreRequests();
                  if (mounted) setState(() => _loading = false);
                },
          icon: _loading
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.expand_more_rounded, size: 18),
          label: Text(_loading ? '加载中…' : '加载更多'),
        ),
      ),
    );
  }
}

/// 单条请求：首页精简版与列表完整版共用。
class RequestTile extends StatelessWidget {
  const RequestTile({super.key, required this.event, this.dense = false});

  final RequestEvent event;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final color = _outcomeColor(event.outcome, colors);

    if (dense) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            StatusDot(color: color, size: 6),
            const SizedBox(width: 8),
            SizedBox(
              width: 120,
              child: Text(
                event.model ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12, color: theme.colorScheme.onSurface),
              ),
            ),
            Expanded(
              child: Text(
                event.account ?? event.clientIp ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ),
            Text(
              event.tokens == null ? Fmt.ms(event.durationMs) : Fmt.tokens(event.tokens),
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 38,
              child: Text(
                Fmt.time(event.time),
                textAlign: TextAlign.right,
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(color: color, size: 7),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  event.model ?? '未知模型',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${event.status}',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${event.account ?? '—'} · ${Fmt.time(event.time)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 11),
                ),
              ),
              Text(
                [
                  if (event.tokens != null) '${Fmt.tokens(event.tokens)} tok',
                  Fmt.ms(event.durationMs),
                  if (event.creditKnown) Fmt.credit(event.credit),
                ].join('  ·  '),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (event.error != null && event.error!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              event.error!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: colors.danger, fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }

  static Color _outcomeColor(String outcome, AppColors colors) {
    if (outcome == 'success') return colors.success;
    if (outcome == 'interrupted') return colors.warning;
    if (outcome.isEmpty) return colors.info;
    return colors.danger;
  }
}

void showRequestDetail(BuildContext context, RequestEvent e) {
  final theme = Theme.of(context);
  final colors = context.colors;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SheetBody(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: RequestTile._outcomeColor(e.outcome, colors).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '${e.status} ${e.outcomeLabel}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: RequestTile._outcomeColor(e.outcome, colors),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.model ?? '未知模型',
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: e.requestId));
                    ScaffoldMessenger.of(ctx)
                        .showSnackBar(const SnackBar(content: Text('已复制请求 ID')));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  tooltip: '复制请求 ID',
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (e.error != null && e.error!.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.danger.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  e.error!,
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.danger, height: 1.5),
                ),
              ),
            MetricRow(label: '时间', value: Fmt.dateTime(e.time)),
            if (e.target != null) MetricRow(label: '平台', value: platformName(e.target)),
            MetricRow(label: '账号', value: e.account ?? e.accountId ?? '—'),
            MetricRow(label: '耗时', value: '${Fmt.ms(e.durationMs)}  ·  首字 ${Fmt.ms(e.ttfbMs)}'),
            MetricRow(label: 'Token', value: '入 ${Fmt.count(e.promptTokens)} / 出 ${Fmt.count(e.completionTokens)}'),
            MetricRow(
              label: '积分',
              value: e.creditKnown
                  ? '${Fmt.credit(e.credit)}${e.creditUnit != null ? ' ${e.creditUnit}' : ''}'
                  : '未返回',
            ),
            MetricRow(
              label: '缓存命中',
              value: e.cacheRate == null
                  ? '—'
                  : '${Fmt.pct(e.cacheRate)} · 命中 ${Fmt.count(e.cacheHitTokens)} / 未命中 ${Fmt.count(e.cacheMissTokens)}',
            ),
            MetricRow(label: '密钥', value: e.apiKey ?? '—'),
            MetricRow(label: '来源 IP', value: e.clientIp ?? '—'),
            MetricRow(label: '代理', value: e.proxy ?? '—'),
            MetricRow(label: 'UA', value: e.userAgent ?? '—'),
            MetricRow(label: '请求 ID', value: e.requestId),
          ],
        ),
      ),
    ),
  );
}
