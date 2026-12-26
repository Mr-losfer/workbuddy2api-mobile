import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adapter.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../shell_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/unsupported_panel.dart';

/// 平台账号（Trae / Qoder / 商汤小浣熊）：1.16.0-beta.12 起面板新增的能力。
/// 支持查看额度/测活/签到，以及商汤小浣熊的「领移动分」。
class ProvidersPage extends StatefulWidget {
  const ProvidersPage({super.key});

  @override
  State<ProvidersPage> createState() => _ProvidersPageState();
}

class _ProvidersPageState extends State<ProvidersPage> {
  bool _loading = true;
  String? _error;
  String _target = '';
  bool _busyAll = false;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (context.read<AppState>().api?.supports(Capability.providers) == false) return;
    final err = await context.read<AppState>().refreshProviders();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = err;
    });
  }

  Future<void> _run(ProviderAccount a, String action, {Map<String, dynamic>? body, required String label}) async {
    if (_busyId != null) return;
    setState(() => _busyId = a.id);
    final msg = await context.read<AppState>().providerAction(a.id, action, body: body);
    if (!mounted) return;
    setState(() => _busyId = null);
    _toast(msg ?? '$label成功');
  }

  Future<void> _liveness(ProviderAccount a) async {
    var model = a.livenessModel ?? '';
    if (model.isEmpty) {
      if (a.models.isEmpty) {
        _toast('该账号还没有可用模型，请先在面板里刷新模型目录');
        return;
      }
      model = await _pickModel(a) ?? '';
      if (model.isEmpty) return;
    }
    await _run(a, 'liveness', body: {'model': model}, label: '测活');
  }

  Future<String?> _pickModel(ProviderAccount a) {
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SheetBody(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('选择测活模型', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('选一个便宜的模型测试账号是否可用', style: Theme.of(ctx).textTheme.labelSmall),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: a.models.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final m = a.models[i];
                  return AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    onTap: () => Navigator.of(ctx).pop(m.id),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name.isNotEmpty ? m.name : m.id,
                                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(fontSize: 13)),
                              Text(m.id, style: Theme.of(ctx).textTheme.labelSmall?.copyWith(fontSize: 10)),
                            ],
                          ),
                        ),
                        if (m.tools) const Pill(label: '工具', dense: true),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _batch(String action) async {
    final state = context.read<AppState>();
    final accounts = state.providersData.accounts;
    List<String> ids;
    if (action == 'checkin') {
      ids = accounts.where((a) => a.supportsCheckin && !a.disabled).map((a) => a.id).toList();
      if (ids.isEmpty) {
        _toast('没有支持签到的平台账号（当前仅 TraeWork 国内支持）');
        return;
      }
    } else {
      ids = accounts.where((a) => !a.disabled && (a.livenessModel ?? '').isNotEmpty).map((a) => a.id).toList();
      if (ids.isEmpty) {
        _toast('没有配置批量测活模型的账号，请点单个账号手动测活');
        return;
      }
    }
    setState(() => _busyAll = true);
    final msg = await state.providerBatch(ids, action);
    if (!mounted) return;
    setState(() => _busyAll = false);
    _toast(msg ?? '已提交');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final colors = context.colors;
    if (state.api?.supports(Capability.providers) == false) {
      return Scaffold(
        appBar: AppBar(title: const Text('平台账号')),
        body: UnsupportedPanel(
          icon: Icons.hub_outlined,
          title: '当前模式不支持平台账号',
          description: '可在「账号」页查看 WorkBuddy 账号池与签到、测活状态。',
          mode: state.api!.mode,
          action: FilledButton.icon(
            onPressed: () => ShellScope.go(context, 3),
            icon: const Icon(Icons.people_alt_outlined, size: 18),
            label: const Text('查看账号池'),
          ),
        ),
      );
    }
    final all = state.providersData.accounts;
    final targets = <String>[];
    for (final a in all) {
      for (final t in a.targets) {
        if (!targets.contains(t)) targets.add(t);
      }
    }
    final accounts = _target.isEmpty ? all : all.where((a) => a.targets.contains(_target)).toList();
    final hasCheckin = all.any((a) => a.supportsCheckin && !a.disabled);
    final hasBatchLiveness = all.any((a) => !a.disabled && (a.livenessModel ?? '').isNotEmpty);

    return Scaffold(
      appBar: AppBar(
        title: const Text('平台账号'),
        actions: [
          if (hasCheckin)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: TextButton.icon(
                onPressed: _busyAll ? null : () => _batch('checkin'),
                icon: const Icon(Icons.task_alt_rounded, size: 16),
                label: const Text('全部签到', style: TextStyle(fontSize: 12)),
              ),
            ),
          if (hasBatchLiveness)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: _busyAll ? null : () => _batch('liveness'),
                icon: const Icon(Icons.monitor_heart_outlined, size: 16),
                label: const Text('全部测活', style: TextStyle(fontSize: 12)),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (targets.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: FilterChips<String>(
                values: ['', ...targets],
                selected: _target,
                labelOf: (t) => t.isEmpty ? '全部' : platformName(t),
                onSelect: (t) => setState(() => _target = t),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              color: theme.colorScheme.primary,
              backgroundColor: Theme.of(context).cardTheme.color,
              child: _loading && all.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      children: const [Skeleton(height: 120), SizedBox(height: 10), Skeleton(height: 120)],
                    )
                  : all.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            EmptyState(
                              icon: Icons.hub_outlined,
                              title: _error != null ? '读不到平台账号' : '还没有平台账号',
                              description: _error ??
                                  '在面板「账号池 → 添加账号」里接入 Trae / Qoder / 商汤小浣熊后，这里就能随时查看额度与测活',
                            ),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 4, bottom: 8),
                              child: Text(
                                '${accounts.length} 个账号 · 支持测活、刷新额度、签到'
                                '${all.any((a) => a.isRaccoon) ? '、领移动分' : ''}',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                            for (final a in accounts) ...[
                              _ProviderCard(
                                account: a,
                                usage: state.providersData.usageForAccount(a.id),
                                busy: _busyId == a.id,
                                onTap: () => _showDetail(a),
                                onLiveness: () => _liveness(a),
                                onQuota: () => _run(a, 'quota', body: {'force': true}, label: '刷新额度'),
                                onCheckin: () => _run(a, 'checkin', label: '签到'),
                                onReward: () => _run(a, 'raccoon/mobile-reward', label: '领移动分'),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (accounts.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 60),
                                child: Center(
                                  child: Text('这个平台下没有账号', style: theme.textTheme.labelSmall),
                                ),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 12, color: colors.info),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        '平台账号的额度与签到数据来自上游接口，刷新可能有几秒延迟',
                                        style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDetail(ProviderAccount a) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProviderSheet(
        account: a,
        usage: context.read<AppState>().providersData.usageForAccount(a.id),
        onAction: (action, {body, required label}) {
          Navigator.of(context).pop();
          _run(a, action, body: body, label: label);
        },
        onLiveness: () {
          Navigator.of(context).pop();
          _liveness(a);
        },
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.account,
    this.usage = const [],
    required this.busy,
    required this.onTap,
    required this.onLiveness,
    required this.onQuota,
    required this.onCheckin,
    required this.onReward,
  });

  final ProviderAccount account;
  final List<ProviderUsage> usage;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onLiveness;
  final VoidCallback onQuota;
  final VoidCallback onCheckin;
  final VoidCallback onReward;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final a = account;
    final color = switch (a.statusKey) {
      'healthy' => colors.success,
      'cooling' => colors.warning,
      'paused' => colors.info,
      'error' => colors.warning,
      _ => colors.danger,
    };
    final live = a.lastLiveness;
    final quota = a.quota?.snapshot;
    final total = quota?.total ?? 0;
    final used = quota?.used ?? 0;
    final ratio = total > 0 ? (used / total).clamp(0.0, 1.0) : null;
    final spent = providerChargeSummary(usage, empty: '');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  a.displayName.characters.first.toUpperCase(),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            a.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pill(label: a.statusLabel, color: color, dense: true),
                        if (a.inFlight > 0) ...[
                          const SizedBox(width: 4),
                          Pill(label: '并发 ${a.inFlight}', color: colors.info, dense: true),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${a.platformLabel} · ${a.models.length} 个模型'
                      '${a.quota?.checkedAt != null ? ' · 额度 ${Fmt.ago(a.quota!.checkedAt)}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    a.quotaText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    live == null
                        ? '未测活'
                        : (live.ok ? '测活正常 ${Fmt.ago(live.at)}' : '测活失败 ${Fmt.ago(live.at)}'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: live == null ? null : (live.ok ? colors.success : colors.danger),
                    ),
                  ),
                  if (spent.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      '累计消耗 $spent',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (ratio != null) ...[
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: color.withOpacity(0.12),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ],
          if (a.error != null && a.error!.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              a.error!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: colors.danger, fontSize: 10.5),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniAction(
                icon: Icons.monitor_heart_outlined,
                label: '测活',
                busy: busy,
                onTap: onLiveness,
              ),
              const SizedBox(width: 6),
              _MiniAction(
                icon: Icons.account_balance_wallet_outlined,
                label: '额度',
                busy: busy,
                onTap: onQuota,
              ),
              if (a.supportsCheckin) ...[
                const SizedBox(width: 6),
                _MiniAction(
                  icon: Icons.task_alt_rounded,
                  label: a.lastCheckin?.statusLabel == '已签到' || a.lastCheckin?.statusLabel == '今日已签'
                      ? '已签'
                      : '签到',
                  busy: busy,
                  onTap: onCheckin,
                ),
              ],
              if (a.isRaccoon) ...[
                const SizedBox(width: 6),
                _MiniAction(
                  icon: Icons.card_giftcard_rounded,
                  label: a.mobileReward?.status == 'granted' || a.mobileReward?.status == 'already_granted'
                      ? '已领'
                      : '领移动分',
                  busy: busy,
                  onTap: onReward,
                ),
              ],
              const Spacer(),
              Icon(Icons.chevron_right_rounded, size: 18, color: theme.textTheme.labelSmall?.color),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({required this.icon, required this.label, required this.onTap, this.busy = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: busy ? null : onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withOpacity(0.16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              SizedBox(width: 11, height: 11, child: CircularProgressIndicator(strokeWidth: 1.8, color: color))
            else
              Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}

class _ProviderSheet extends StatelessWidget {
  const _ProviderSheet({
    required this.account,
    this.usage = const [],
    required this.onAction,
    required this.onLiveness,
  });

  final ProviderAccount account;
  final List<ProviderUsage> usage;
  final void Function(String action, {Map<String, dynamic>? body, required String label}) onAction;
  final VoidCallback onLiveness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final a = account;
    final live = a.lastLiveness;
    final quota = a.quota?.snapshot;
    final checkin = a.lastCheckin;
    final reward = a.mobileReward;

    return SheetBody(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(a.displayName, style: theme.textTheme.titleLarge?.copyWith(fontSize: 17)),
                ),
                Pill(label: a.statusLabel, dense: true),
              ],
            ),
            const SizedBox(height: 4),
            Text('${a.id} · ${a.platformLabel}', style: theme.textTheme.labelSmall),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  MetricRow(label: '额度', value: a.quotaText),
                  if (providerChargeSummary(usage, empty: '').isNotEmpty)
                    MetricRow(
                      label: '历史累计消耗',
                      value: providerChargeSummary(usage, empty: ''),
                      valueColor: theme.colorScheme.primary,
                    ),
                  if (quota?.used != null || quota?.total != null)
                    MetricRow(
                      label: '已用 / 总额',
                      value: '${FmtLite.credit(quota?.used)} / ${FmtLite.credit(quota?.total)}',
                    ),
                  if (quota?.expiresAt != null)
                    MetricRow(label: '额度到期', value: Fmt.dateTime(quota!.expiresAt)),
                  if (quota?.refreshAt != null)
                    MetricRow(label: '额度刷新', value: Fmt.dateTime(quota!.refreshAt)),
                  if (a.quota?.checkedAt != null)
                    MetricRow(label: '额度查询于', value: Fmt.dateTime(a.quota!.checkedAt)),
                  MetricRow(label: '模型数', value: '${a.models.length}'),
                  if (a.livenessModel != null)
                    MetricRow(label: '测活模型', value: a.livenessModel!),
                  if (live != null)
                    MetricRow(
                      label: '最近测活',
                      value: live.ok
                          ? '成功 · ${Fmt.ms(live.durationMs)} · 首字 ${Fmt.ms(live.ttfbMs)}'
                          : '失败 · ${live.error ?? live.status}',
                      valueColor: live.ok ? colors.success : colors.danger,
                    ),
                  if (live != null) MetricRow(label: '测活时间', value: Fmt.dateTime(live.at)),
                  if (checkin != null) ...[
                    MetricRow(label: '最近签到', value: '${checkin.statusLabel} · ${Fmt.dateTime(checkin.checkedAt)}'),
                    if (checkin.credits != null)
                      MetricRow(label: '签到积分', value: Fmt.credit(checkin.credits)),
                  ],
                  if (reward != null) ...[
                    MetricRow(label: '移动分', value: reward.statusLabel),
                    if (reward.checkedAt != null)
                      MetricRow(label: '领取时间', value: Fmt.dateTime(reward.checkedAt)),
                    if (reward.message != null) MetricRow(label: '说明', value: reward.message!),
                  ],
                  if (a.priority > 0) MetricRow(label: '优先级', value: '${a.priority}'),
                  if (a.groups.isNotEmpty) MetricRow(label: '分组', value: a.groups.join('、')),
                  if (a.error != null)
                    MetricRow(label: '最近错误', value: a.error!, valueColor: colors.danger),
                ],
              ),
            ),
            if (a.blockedModels.isNotEmpty || a.autoBlockedModels.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('屏蔽模型', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in a.autoBlockedModels)
                    Pill(label: '自动 · ${m.model}', color: colors.warning, dense: true),
                  for (final m in a.blockedModels) Pill(label: m, dense: true),
                ],
              ),
            ],
            if (quota != null && quota.packages.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('额度包', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: [
                    for (final p in quota.packages)
                      MetricRow(
                        label: p.name,
                        value: p.unlimited
                            ? '不限量'
                            : '${FmtLite.credit(p.total)}${p.unit.isNotEmpty ? ' ${p.unit}' : ''}',
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text('操作', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SheetAction(icon: Icons.monitor_heart_outlined, label: '测活', onTap: onLiveness),
                _SheetAction(
                  icon: Icons.account_balance_wallet_outlined,
                  label: '刷新额度',
                  onTap: () => onAction('quota', body: {'force': true}, label: '刷新额度'),
                ),
                if (a.supportsCheckin)
                  _SheetAction(
                    icon: Icons.task_alt_rounded,
                    label: '立即签到',
                    onTap: () => onAction('checkin', label: '签到'),
                  ),
                if (a.isRaccoon)
                  _SheetAction(
                    icon: Icons.card_giftcard_rounded,
                    label: '领移动分',
                    onTap: () => onAction('raccoon/mobile-reward', label: '领移动分'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: color.withOpacity(0.18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}
