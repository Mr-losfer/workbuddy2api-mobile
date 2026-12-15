import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class UsagePage extends StatefulWidget {
  const UsagePage({super.key});

  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  RangePreset _range = RangePreset.today;
  UsageData? _data;
  bool _loading = true;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(_range));
  }

  Future<void> _load(RangePreset range, {bool force = false}) async {
    setState(() {
      _range = range;
      _loading = true;
      _error = null;
    });
    try {
      final state = context.read<AppState>();
      final data = await state.usageFor(range, force: force);
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    final state = context.read<AppState>();
    await state.refresh(silent: true);
    if (mounted) await _load(_range, force: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = _data;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: FilterChips<RangePreset>(
            values: RangePreset.values.where((r) => r != RangePreset.custom).toList(),
            selected: _range,
            labelOf: (r) => r.label,
            onSelect: (r) => _load(r, force: true),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: theme.colorScheme.primary,
            backgroundColor: Theme.of(context).cardTheme.color,
            child: _loading && data == null
                ? const _UsageSkeleton()
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    children: [
                      if (_error != null)
                        AppCard(
                          child: Row(
                            children: [
                              Icon(Icons.cloud_off_rounded, color: context.colors.warning, size: 18),
                              const SizedBox(width: 10),
                              Expanded(child: Text(_error!, style: theme.textTheme.bodySmall)),
                              TextButton(onPressed: _refresh, child: const Text('重试')),
                            ],
                          ),
                        )
                      else ...[
                        _SummaryCard(data: data ?? UsageData.empty, range: _range),
                        const SizedBox(height: 12),
                        _CreditCard(data: data ?? UsageData.empty, range: _range),
                        const SizedBox(height: 12),
                        _BreakdownCard(data: data ?? UsageData.empty, tab: _tab, onTab: (t) => setState(() => _tab = t)),
                        const SizedBox(height: 12),
                        _RangeNote(data: data, range: _range),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data, required this.range});

  final UsageData data;
  final RangePreset range;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final t = data.totals;
    final units = t.creditUnits;
    final single = units.length == 1 ? units.first : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('用量总览', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Pill(label: range.label, dense: true),
              const Spacer(),
              if (data.buckets > 0)
                Text('${data.buckets} 个时间桶', style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(Fmt.tokens(t.totalTokens), style: AppTheme.numeric(context, size: 36)),
              const SizedBox(width: 6),
              Text('token', style: theme.textTheme.bodySmall?.copyWith(fontSize: 12)),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${Fmt.count(t.requests)} 次请求',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      )),
                  Text('${Fmt.count(t.errors)} 次失败', style: theme.textTheme.labelSmall),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          UsageTrendChart(points: data.series, height: 150),
          const SizedBox(height: 14),
          Row(
            children: [
              _Metric(label: '成功率', value: Fmt.pct(t.successRate),
                  color: t.successRate >= 95 ? colors.success : colors.warning),
              _Metric(label: '平均延迟', value: Fmt.ms(t.avgLatencyMs)),
              _Metric(label: '缓存命中', value: t.cacheRate == null ? '—' : Fmt.pct(t.cacheRate)),
              _Metric(label: '平均速度', value: '${t.avgTokensPerSecond.toStringAsFixed(0)}'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Metric(label: '输入 token', value: Fmt.tokens(t.promptTokens)),
              _Metric(label: '输出 token', value: Fmt.tokens(t.completionTokens)),
              _Metric(
                label: '消耗积分',
                value: single != null
                    ? Fmt.credit(single.credits)
                    : (units.length > 1 ? '${units.length} 个平台' : '—'),
                color: units.isNotEmpty ? theme.colorScheme.primary : null,
              ),
              _Metric(
                label: '每百万 token',
                value: single?.creditsPer1m == null ? '—' : Fmt.credit(single!.creditsPer1m),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color ?? theme.colorScheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.data, required this.tab, required this.onTab});

  final UsageData data;
  final int tab;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = switch (tab) {
      0 => [...data.byModel]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens)),
      1 => [...data.byAccount]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens)),
      _ => [...data.byKey]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens)),
    };
    final total = rows.fold<double>(0, (s, r) => s + r.totalTokens);
    final maxV = rows.isEmpty ? 1.0 : (rows.first.totalTokens == 0 ? 1.0 : rows.first.totalTokens);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _Segmented(
                  labels: const ['模型', '账号', '密钥'],
                  index: tab,
                  onChanged: onTab,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: Text('这个区间没有可聚合的数据', style: theme.textTheme.bodySmall),
              ),
            ),
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text('${i + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[i].displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5),
                            ),
                            if (rows[i].creditUnits.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                '消耗 ${creditSummary(rows[i].creditUnits)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        Fmt.tokens(rows[i].totalTokens),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      SizedBox(
                        width: 54,
                        child: Text(
                          total <= 0 ? '' : '${(rows[i].totalTokens * 100 / total).toStringAsFixed(1)}%',
                          textAlign: TextAlign.right,
                          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (rows[i].totalTokens / maxV).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: context.colors.grid,
                      valueColor: AlwaysStoppedAnimation(
                        tab == 1 ? context.colors.chartAlt : theme.colorScheme.primary.withOpacity(0.85),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B1119) : const Color(0xFFF1F4FA),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: i == index
                        ? (isDark ? const Color(0xFF1B2534) : Colors.white)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: i == index && !isDark
                        ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                        : null,
                  ),
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                      color: i == index ? theme.colorScheme.primary : theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CreditCard extends StatefulWidget {
  const _CreditCard({required this.data, required this.range});

  final UsageData data;
  final RangePreset range;

  @override
  State<_CreditCard> createState() => _CreditCardState();
}

class _CreditCardState extends State<_CreditCard> {
  int _tab = 0;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.data;
    final totals = data.totals;
    final units = totals.creditUnits;
    final rows = _tab == 0 ? data.creditByAccount : data.creditByModel;
    final shown = _expanded ? rows.length : (rows.length > 6 ? 6 : rows.length);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('积分消耗', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Pill(label: widget.range.label, dense: true),
              const Spacer(),
              if (units.isNotEmpty)
                Text('${Fmt.count(totals.creditSampleTotal)} 笔已知扣费',
                    style: theme.textTheme.labelSmall),
            ],
          ),
          if (units.isEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '这个区间没有上游返回积分的扣费记录（升级前只有 token 的历史不会伪造积分）。',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.5),
            ),
          ] else ...[
            const SizedBox(height: 12),
            for (var i = 0; i < units.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _CreditUnitBlock(
                unit: units[i],
                showLabel: units.length > 1 || units[i].unitKey != 'workbuddy:credits',
              ),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 14),
              _Segmented(
                labels: const ['按账号', '按模型'],
                index: _tab,
                onChanged: (v) => setState(() {
                  _tab = v;
                  _expanded = false;
                }),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < shown; i++)
                _CreditRow(
                  usage: rows[i],
                  isModel: _tab == 1,
                  showUnit: rows[i].unitKey != 'workbuddy:credits' || _tab == 1 && rows.length > 1 && units.length > 1,
                ),
              if (rows.length > 6)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(_expanded ? '收起' : '展开全部 ${rows.length} 项'),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CreditUnitBlock extends StatelessWidget {
  const _CreditUnitBlock({required this.unit, required this.showLabel});

  final CreditUsage unit;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primary.withOpacity(0.10)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.local_fire_department_rounded, size: 13, color: primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        showLabel ? unit.unitLabel : '消耗积分',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(Fmt.credit(unit.credits), style: AppTheme.numeric(context, size: 24)),
                    const SizedBox(width: 5),
                    Text('积分', style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${Fmt.count(unit.creditSamples)} 笔已知扣费',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5)),
              const SizedBox(height: 3),
              Text(
                unit.creditsPer1m == null ? '— / 1M token' : '${Fmt.credit(unit.creditsPer1m)} / 1M token',
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CreditRow extends StatelessWidget {
  const _CreditRow({required this.usage, required this.isModel, required this.showUnit});

  final CreditUsage usage;
  final bool isModel;
  final bool showUnit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = isModel ? (usage.key.isEmpty ? '未命名' : usage.key) : usage.displayName;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (isModel && usage.rate != null && usage.rate!.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Pill(label: '倍率 ${usage.rate}', dense: true),
                    ],
                    if (showUnit) ...[
                      const SizedBox(width: 5),
                      Pill(label: usage.unitPlatform, dense: true),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${Fmt.count(usage.creditSamples)} 笔 · '
                  '${usage.creditsPer1m == null ? '—' : Fmt.credit(usage.creditsPer1m)} / 1M token',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            Fmt.credit(usage.credits),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 3),
          Text('积分', style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
        ],
      ),
    );
  }
}

class _RangeNote extends StatelessWidget {
  const _RangeNote({required this.data, required this.range});
  final UsageData? data;
  final RangePreset range;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final since = data?.since;
    final generated = data?.generated;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '统计口径：网关本地用量账本，按整点对齐；「今天」以手机本地 00:00 起算。\n'
            '积分消耗仅统计上游返回积分的请求；多平台计费单位不同，按平台分开统计、不相加。',
            style: theme.textTheme.labelSmall?.copyWith(height: 1.5),
          ),
          if (since != null) ...[
            const SizedBox(height: 4),
            Text('账本起始 ${Fmt.dateTime(since)}', style: theme.textTheme.labelSmall),
          ],
          if (generated != null) ...[
            const SizedBox(height: 2),
            Text('生成于 ${Fmt.time(generated)}', style: theme.textTheme.labelSmall),
          ],
        ],
      ),
    );
  }
}

class _UsageSkeleton extends StatelessWidget {
  const _UsageSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: const [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 80, height: 13),
              SizedBox(height: 18),
              Skeleton(width: 160, height: 32, radius: 9),
              SizedBox(height: 18),
              Skeleton(height: 130),
              SizedBox(height: 16),
              Row(children: [
                Expanded(child: Skeleton(height: 26)),
                SizedBox(width: 12),
                Expanded(child: Skeleton(height: 26)),
                SizedBox(width: 12),
                Expanded(child: Skeleton(height: 26)),
              ]),
            ],
          ),
        ),
        SizedBox(height: 12),
        AppCard(child: Skeleton(height: 200)),
      ],
    );
  }
}
