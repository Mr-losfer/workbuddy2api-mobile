import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/adapter.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../../state/capacity.dart';
import '../shell_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import 'credits_page.dart';
import 'models_page.dart';
import 'requests_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sections = state.visibleSections.where((s) {
      final cap = switch (s) {
        HomeSection.capacity => Capability.capacity,
        HomeSection.expiry => Capability.expiry,
        _ => null,
      };
      return cap == null || state.api?.supports(cap) != false;
    }).toList();

    if (!state.hasData && state.refreshing) return const _HomeSkeleton();
    if (!state.hasData && state.error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: '暂时读不到数据',
        description: state.error,
        action: FilledButton.icon(
          onPressed: () => state.refresh(),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('重试'),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => state.refresh(),
      color: Theme.of(context).colorScheme.primary,
      backgroundColor: Theme.of(context).cardTheme.color,
      child: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 26),
        header: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusLine(updatedAt: state.updatedAt, sections: sections.length),
            if (state.site?.isManager == true && state.realtime.available)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _RealtimeCard(stats: state.realtime),
              ),
          ],
        ),
        itemCount: sections.length,
        buildDefaultDragHandles: false,
        onReorder: (oldIndex, newIndex) {
          HapticFeedback.selectionClick();
          state.moveSection(oldIndex, newIndex);
        },
        proxyDecorator: (child, index, animation) {
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              return Transform.scale(
                scale: 1 + 0.02 * animation.value,
                child: Material(
                  color: Colors.transparent,
                  elevation: 12 * animation.value,
                  borderRadius: BorderRadius.circular(22),
                  shadowColor: Colors.black54,
                  child: child,
                ),
              );
            },
          );
        },
        itemBuilder: (context, index) {
          final section = sections[index];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(section.name),
            index: index,
            child: Padding(
              padding: EdgeInsets.only(bottom: index == sections.length - 1 ? 0 : 12),
              child: _SectionView(section: section, state: state),
            ),
          );
        },
      ),
    );
  }
}

class _SectionView extends StatelessWidget {
  const _SectionView({required this.section, required this.state});

  final HomeSection section;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return switch (section) {
      HomeSection.capacity => _CapacityCard(state: state),
      HomeSection.kpi => _KpiCard(state: state),
      HomeSection.usage => _UsageCard(state: state),
      HomeSection.models => _ModelsCard(state: state),
      HomeSection.accounts => _AccountsCard(state: state),
      HomeSection.requests => _RequestsCard(state: state),
      HomeSection.locks => _LocksCard(state: state),
      HomeSection.expiry => _ExpiryCard(state: state),
    };
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.updatedAt, required this.sections});

  final DateTime? updatedAt;
  final int sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
      child: Row(
        children: [
          const StatusDot(color: Color(0xFF34D399), size: 6, glow: true),
          const SizedBox(width: 7),
          Text(
            updatedAt == null ? '尚未同步' : '更新于 ${Fmt.ago(updatedAt!.toIso8601String())}',
            style: theme.textTheme.labelSmall,
          ),
          const Spacer(),
          Icon(Icons.drag_indicator_rounded, size: 13, color: theme.textTheme.labelSmall?.color),
          const SizedBox(width: 2),
          Text('长按卡片排序', style: theme.textTheme.labelSmall),
          if (sections == 0) ...[
            const SizedBox(width: 8),
            Icon(Icons.error_outline_rounded, size: 13, color: colors.warning),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 实时运行状态（manager）

class _RealtimeCard extends StatelessWidget {
  const _RealtimeCard({required this.stats});

  final RealtimeStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = context.colors;
    final rpm = Fmt.credit(stats.rpm60);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          colors.success.withOpacity(0.10),
          scheme.primary.withOpacity(0.03),
          (theme.brightness == Brightness.dark ? const Color(0xFF0F141D) : Colors.white),
        ],
        stops: const [0, 0.5, 1],
      ),
      borderColor: colors.success.withOpacity(0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_rounded, size: 17, color: colors.success),
              const SizedBox(width: 6),
              Text('实时运行状态',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Pill(label: '健康 ${stats.healthy}', color: colors.success, dense: true),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '当前并发',
                  value: '${stats.clientInflight} / ${stats.inflight}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _MiniStat(label: '1 分钟 RPM', value: rpm)),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStat(
                  label: '5 分钟 RPM',
                  value: Fmt.credit(stats.rpm5m),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '峰值并发 / 峰值 RPM',
                  value: '${stats.peakConcurrency} / ${stats.peakRpm}',
                  valueFontSize: 12.5,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStat(
                  label: '容量 / 健康 / 黏性',
                  value: '${stats.capacity} / ${stats.healthy} / ${stats.sticky}',
                  valueFontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('近 3 分钟 RPM 走势', style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5)),
              const Spacer(),
              Text('峰值 ${stats.peakRpm}', style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5)),
            ],
          ),
          const SizedBox(height: 6),
          _RpmBars(stats.rpmSeries, colors.success),
        ],
      ),
    );
  }
}

class _RpmBars extends StatelessWidget {
  const _RpmBars(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final data = values.isEmpty ? const <double>[0] : values;
    final max = data.fold<double>(0, (m, v) => v > m ? v : m);
    final peak = max <= 0 ? 1.0 : max;
    return Container(
      height: 40,
      alignment: Alignment.bottomCenter,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final v in data) ...[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Container(
                  height: (v / peak * 38).clamp(2.0, 38.0),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.30 + 0.70 * (v / peak).clamp(0.0, 1.0)),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(2.5)),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 模型可用量

class _CapacityCard extends StatelessWidget {
  const _CapacityCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cap = state.capacity;
    final isManager = state.site?.isManager == true;
    final units = state.todayUsage.totals.creditUnits;
    final modelLabel = cap.modelId.isEmpty
        ? '选择模型'
        : (state.models.where((m) => m.bareId == cap.modelId).firstOrNull?.displayName ??
            cap.modelId);

    return AppCard(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          scheme.primary.withOpacity(0.14),
          scheme.primary.withOpacity(0.03),
          (theme.brightness == Brightness.dark ? const Color(0xFF0F141D) : Colors.white),
        ],
        stops: const [0, 0.45, 1],
      ),
      borderColor: scheme.primary.withOpacity(0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Text('模型可用量', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              if (isManager)
                const Pill(label: '按今日均价', dense: true)
              else
                _ModelChip(
                  label: modelLabel,
                  onTap: () => _showModelPicker(context, state),
                ),
            ],
          ),
          const SizedBox(height: 16),
          // 主视觉：今日用量积分（多平台不可相加，紧凑逐项展示）
          Text('今日消耗积分', style: theme.textTheme.labelSmall?.copyWith(fontSize: 11)),
          const SizedBox(height: 5),
          if (units.length > 1)
            CreditUnitsChips(
              units: units,
              emptyText: '暂无扣费',
              alignment: WrapAlignment.start,
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  units.isEmpty ? '—' : Fmt.credit(units.first.credits),
                  style: AppTheme.numeric(
                    context,
                    size: 38,
                    color: units.isEmpty ? theme.textTheme.bodySmall?.color : scheme.onSurface,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  units.isEmpty
                      ? ''
                      : (units.first.unitKey == 'workbuddy:credits'
                          ? '积分'
                          : units.first.unitLabel),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('今日已用 ${Fmt.tokens(cap.usedTokens)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  )),
              const Spacer(),
              Text(
                cap.usedPercent == null ? '—' : Fmt.pct(cap.usedPercent, digits: 2),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ThinBar(value: (cap.usedPercent ?? 0) / 100, height: 7),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '总积分',
                  value: Fmt.credit(state.overview.totalCredits),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStat(
                  label: '预估能用',
                  value: cap.hasData ? '${CapacityEstimate.magnitude(cap.tokens)} token' : '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '可撑天数',
                  value: _daysLabel(cap.daysLeft),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStat(
                  label: isManager ? '今日均价' : '中位单价',
                  value: isManager
                      ? (cap.creditsPer1m == null
                          ? '—'
                          : '${Fmt.credit(cap.creditsPer1m)} 积分/1M token')
                      : (cap.costPer1k == null ? '—' : '${cap.costPer1k!.toStringAsFixed(2)}/1k'),
                  valueFontSize: isManager ? 11.5 : 13,
                ),
              ),
            ],
          ),
          if (cap.unlimitedAccounts > 0) ...[
            const SizedBox(height: 10),
            Text(
              '另有 ${cap.unlimitedAccounts} 个不限量企业号未计入估算',
              style: theme.textTheme.labelSmall,
            ),
          ],
        ],
      ),
    );
  }

  static String _daysLabel(double? days) {
    if (days == null || days <= 0) return '—';
    if (days >= 999) return '999+ 天';
    return '${days.toStringAsFixed(days >= 10 ? 0 : 1)} 天';
  }

  void _showModelPicker(BuildContext context, AppState state) {
    final ids = <String>{};
    for (final m in state.models) {
      ids.add(m.bareId);
    }
    for (final row in state.todayUsage.byModel) {
      final k = row.key.contains(':') ? row.key.split(':').last : row.key;
      if (k.isNotEmpty) ids.add(k);
    }
    for (final a in state.overview.accounts) {
      for (final mc in a.modelCosts) {
        ids.add(mc.model.contains(':') ? mc.model.split(':').last : mc.model);
      }
    }
    final list = ids.where((e) => e.isNotEmpty).toList()..sort();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ModelPickerSheet(
        models: list,
        selected: capModelId(state),
        onSelect: (id) {
          state.setCapacityModel(id);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  String capModelId(AppState state) => state.capacityModel.isNotEmpty
      ? state.capacityModel
      : CapacityEstimate.pickDefaultModel(
          state.todayUsage, state.overview, state.models.map((m) => m.bareId).toList());
}

class _ModelChip extends StatelessWidget {
  const _ModelChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 5, 6, 5),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withOpacity(0.12),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 15, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}

class _ModelPickerSheet extends StatefulWidget {
  const _ModelPickerSheet({required this.models, required this.selected, required this.onSelect});

  final List<String> models;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  State<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<_ModelPickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = widget.models
        .where((m) => m.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.66,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('选择模型', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('按该模型的实测单价估算全站可用 token',
                      style: theme.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: const InputDecoration(
                      hintText: '搜索模型',
                      isDense: true,
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: '没有匹配的模型',
                      compact: true,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final id = filtered[i];
                        final selected = id == widget.selected;
                        return ListTile(
                          onTap: () => widget.onSelect(id),
                          title: Text(id, style: const TextStyle(fontSize: 13.5)),
                          trailing: selected
                              ? Icon(Icons.check_circle_rounded,
                                  size: 19, color: theme.colorScheme.primary)
                              : null,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 账号概览

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = state.overview;
    final colors = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('账号概览', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Pill(
                label: '健康率 ${Fmt.pct(o.healthRate, digits: 0)}',
                color: o.healthRate >= 80 ? colors.success : colors.warning,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _BigStat(value: '${o.total}', label: '账号总数'),
              _divider(context),
              _BigStat(value: '${o.healthy}', label: '健康', color: colors.success),
              _divider(context),
              _BigStat(value: '${o.cooling}', label: '冷却', color: colors.warning),
              _divider(context),
              _BigStat(value: '${o.disabled}', label: '禁用', color: colors.danger),
            ],
          ),
          const SizedBox(height: 16),
          HealthBar(
            healthy: o.healthy,
            cooling: o.cooling,
            disabled: o.disabled,
            paused: o.paused,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.pause_circle_outline_rounded, size: 13, color: theme.textTheme.labelSmall?.color),
              const SizedBox(width: 4),
              Text('暂停 ${o.paused}', style: theme.textTheme.labelSmall),
              const SizedBox(width: 12),
              Icon(Icons.bolt_rounded, size: 13, color: theme.textTheme.labelSmall?.color),
              const SizedBox(width: 4),
              Text('并发 ${o.inFlightFull}', style: theme.textTheme.labelSmall),
              const SizedBox(width: 12),
              Icon(Icons.link_rounded, size: 13, color: theme.textTheme.labelSmall?.color),
              const SizedBox(width: 4),
              Text('黏性 ${o.stickySessions}', style: theme.textTheme.labelSmall),
              const Spacer(),
              Text('v${o.version}', style: theme.textTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) => Container(
        width: 1,
        height: 26,
        margin: const EdgeInsets.only(top: 6),
        color: Theme.of(context).dividerTheme.color,
      );
}

class _BigStat extends StatelessWidget {
  const _BigStat({required this.value, required this.label, this.color});
  final String value;
  final String label;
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
            style: AppTheme.numeric(context, size: 25, color: color ?? theme.colorScheme.onSurface),
          ),
          const SizedBox(height: 4),
          Text(label, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.valueFontSize = 13,
  });
  final String label;
  final String value;
  final double valueFontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5)),
        const SizedBox(height: 3),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: valueFontSize,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 用量趋势

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = state.todayUsage.totals;
    final week = state.weekUsage;
    final colors = context.colors;
    return AppCard(
      onTap: () => ShellScope.go(context, 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('用量趋势', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Pill(label: '近 7 天', dense: true),
              const Spacer(),
              Icon(Icons.chevron_right_rounded, size: 18, color: theme.textTheme.labelSmall?.color),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(Fmt.tokens(totals.totalTokens), style: AppTheme.numeric(context, size: 30)),
              const SizedBox(width: 6),
              Text('今日 token', style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5)),
              const Spacer(),
              Text('${Fmt.count(totals.requests)} 次请求', style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.primary.withOpacity(0.10)),
            ),
            child: totals.creditUnits.length > 1
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.local_fire_department_rounded, size: 15, color: theme.colorScheme.primary),
                          const SizedBox(width: 5),
                          Text(
                            '今日消耗积分',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('按平台分开统计', style: theme.textTheme.labelSmall?.copyWith(fontSize: 9.5)),
                        ],
                      ),
                      const SizedBox(height: 7),
                      CreditUnitsChips(
                        units: totals.creditUnits,
                        emptyText: '暂无扣费',
                        alignment: WrapAlignment.start,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Icon(Icons.local_fire_department_rounded, size: 15, color: theme.colorScheme.primary),
                      const SizedBox(width: 5),
                      Text(
                        '今日消耗积分',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: CreditUnitsChips(units: totals.creditUnits, emptyText: '暂无扣费'),
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 10),
          UsageTrendChart(points: week.series, height: 140),
          const SizedBox(height: 12),
          Row(
            children: [
              _TinyMetric(label: '成功率', value: Fmt.pct(totals.successRate, digits: 1),
                  color: totals.successRate >= 95 ? colors.success : colors.warning),
              _TinyMetric(label: '平均延迟', value: Fmt.ms(totals.avgLatencyMs)),
              _TinyMetric(label: '缓存命中', value: totals.cacheRate == null ? '—' : Fmt.pct(totals.cacheRate)),
              _TinyMetric(label: '平均速度', value: '${totals.avgTokensPerSecond.toStringAsFixed(0)} t/s'),
            ],
          ),
        ],
      ),
    );
  }
}

class _TinyMetric extends StatelessWidget {
  const _TinyMetric({required this.label, required this.value, this.color});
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
          Text(value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color ?? theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 模型消耗

class _ModelsCard extends StatelessWidget {
  const _ModelsCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = [...state.weekUsage.byModel]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
    final top = rows.take(4).toList();
    final max = top.isEmpty ? 1 : (top.first.totalTokens == 0 ? 1 : top.first.totalTokens);
    final colors = context.colors;

    return AppCard(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const ModelsPage())),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('模型消耗', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Pill(label: '近 7 天', dense: true),
              const Spacer(),
              Text('全部 ${rows.length}', style: theme.textTheme.labelSmall),
              Icon(Icons.chevron_right_rounded, size: 16, color: theme.textTheme.labelSmall?.color),
            ],
          ),
          const SizedBox(height: 12),
          if (top.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('还没有用量记录', style: theme.textTheme.bodySmall),
            ),
          for (var i = 0; i < top.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 132,
                    child: Text(
                      top[i].displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (top[i].totalTokens / max).clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: colors.grid,
                        valueColor: AlwaysStoppedAnimation(
                          Color.lerp(theme.colorScheme.primary, colors.chartAlt, i / 4)!,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 72,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Fmt.tokens(top[i].totalTokens),
                          textAlign: TextAlign.right,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (top[i].creditUnits.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            creditSummary(top[i].creditUnits),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 账号健康

class _AccountsCard extends StatelessWidget {
  const _AccountsCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final accounts = [...state.overview.accounts]
      ..sort((a, b) => (b.credits ?? 0).compareTo(a.credits ?? 0));
    final top = accounts.take(4).toList();

    return AppCard(
      onTap: () => ShellScope.go(context, 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('账号健康', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('按余额排序', style: theme.textTheme.labelSmall),
              Icon(Icons.chevron_right_rounded, size: 16, color: theme.textTheme.labelSmall?.color),
            ],
          ),
          const SizedBox(height: 10),
          if (top.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('账号池是空的', style: theme.textTheme.bodySmall),
            ),
          for (final a in top)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  StatusDot(
                    color: a.status == 'healthy'
                        ? colors.success
                        : a.status == 'cooling'
                            ? colors.warning
                            : a.status == 'paused'
                                ? colors.info
                                : colors.danger,
                    size: 7,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      a.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5),
                    ),
                  ),
                  if (a.successRate != null)
                    Text(
                      Fmt.pct(a.successRate, digits: 0),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: a.successRate! >= 95 ? colors.success : colors.warning,
                      ),
                    ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 62,
                    child: Text(
                      a.credits == null ? '—' : Fmt.credit(a.credits),
                      textAlign: TextAlign.right,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        fontFeatures: const [FontFeature.tabularFigures()],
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

// ---------------------------------------------------------------- 最近请求

class _RequestsCard extends StatelessWidget {
  const _RequestsCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = state.metrics.recent.take(4).toList();
    final colors = context.colors;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      onTap: () => ShellScope.go(context, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('最近请求', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              const StatusDot(color: Color(0xFF34D399), size: 6, glow: true),
              const SizedBox(width: 5),
              Text('实时', style: theme.textTheme.labelSmall),
              const Spacer(),
              if (state.metrics.inFlight > 0)
                Pill(label: '${state.metrics.inFlight} 进行中', dense: true, color: colors.info),
              Icon(Icons.chevron_right_rounded, size: 16, color: theme.textTheme.labelSmall?.color),
            ],
          ),
          const SizedBox(height: 6),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text('还没有请求', style: theme.textTheme.bodySmall),
            ),
          for (final e in recent) RequestTile(event: e, dense: true),
          const SizedBox(height: 2),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- 模型限流

class _LocksCard extends StatelessWidget {
  const _LocksCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final locks = state.overview.modelLocks;
    if (locks.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_clock_rounded, size: 16, color: colors.warning),
              const SizedBox(width: 6),
              Text('模型限流', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('${locks.length} 个模型', style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 12),
          for (final l in locks.take(4))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.realm == 'global' ? 'G · ' : 'CN · '}${l.model}',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text('${l.locked}/${l.total}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                  const SizedBox(width: 8),
                  Pill(label: l.stateLabel, color: colors.warning, dense: true),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpiryCard extends StatelessWidget {
  const _ExpiryCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final list = state.overview.expiringAccounts;
    final total = state.overview.expiringCredits;
    final now = DateTime.now();

    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const CreditsPage()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: colors.warning.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.hourglass_bottom_rounded, size: 15, color: colors.warning),
              ),
              const SizedBox(width: 8),
              Text('积分到期',
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (total > 0)
                Text('${Fmt.credit(total)} 积分临期',
                    style: theme.textTheme.labelSmall?.copyWith(color: colors.warning, fontSize: 11)),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 17, color: theme.textTheme.labelSmall?.color),
            ],
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            Text('没有即将到期的积分，可以放心用', style: theme.textTheme.bodySmall?.copyWith(fontSize: 12))
          else
            for (final a in list.take(4)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5),
                      ),
                    ),
                    Text(
                      '${Fmt.credit(a.creditsExpiring)} 积分',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ExpiryPill(expiry: a.creditsEarliestExpiry, now: now),
                  ],
                ),
              ),
            ],
          if (list.length > 4)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('还有 ${list.length - 4} 个账号有临期积分 · 点击查看明细',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5)),
            ),
        ],
      ),
    );
  }
}

class _ExpiryPill extends StatelessWidget {
  const _ExpiryPill({required this.expiry, required this.now});
  final String? expiry;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = Fmt.parseTime(expiry);
    if (t == null) return const Pill(label: '未注明', dense: true);
    final days = t.difference(now).inHours / 24;
    final color = days <= 3 ? colors.danger : (days <= 7 ? colors.warning : colors.info);
    final label = days < 0 ? '已过期' : (days < 1 ? '今天到期' : '剩 ${days.ceil()} 天');
    return Pill(label: label, color: color, dense: true);
  }
}

// ---------------------------------------------------------------- 骨架

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Row(children: const [
          Skeleton(width: 90, height: 12),
          Spacer(),
          Skeleton(width: 60, height: 12),
        ]),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Skeleton(width: 110, height: 14),
              SizedBox(height: 20),
              Skeleton(width: 180, height: 34, radius: 10),
              SizedBox(height: 16),
              Skeleton(height: 7),
              SizedBox(height: 18),
              Row(children: [
                Expanded(child: Skeleton(height: 30)),
                SizedBox(width: 14),
                Expanded(child: Skeleton(height: 30)),
                SizedBox(width: 14),
                Expanded(child: Skeleton(height: 30)),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            children: const [
              Skeleton(height: 14, width: 100),
              SizedBox(height: 18),
              Skeleton(height: 90),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(child: Skeleton(height: 140)),
      ],
    );
  }
}
