import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/adapter.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum _AccountFilter {
  all('全部'),
  healthy('正常'),
  cooling('冷却'),
  paused('暂停'),
  disabled('禁用');

  const _AccountFilter(this.label);
  final String label;
}

/// 消耗统计区间用词：今日 / 近 7 天 / 近 30 天 / 全部。
String _rangeWord(RangePreset r) => switch (r) {
      RangePreset.today => '今日',
      RangePreset.d7 => '近 7 天',
      RangePreset.d30 => '近 30 天',
      RangePreset.all => '全部',
      _ => r.label,
    };

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  final TextEditingController _search = TextEditingController();
  _AccountFilter _filter = _AccountFilter.all;
  bool _busyAll = false;
  RangePreset _creditRange = RangePreset.today;
  UsageData? _creditUsage;
  bool _creditLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCredit());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadCredit({bool force = false}) async {
    if (!mounted) return;
    setState(() => _creditLoading = true);
    try {
      final data = await context.read<AppState>().usageFor(_creditRange, force: force);
      if (!mounted) return;
      setState(() {
        _creditUsage = data;
        _creditLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _creditLoading = false);
    }
  }

  Future<void> _refreshAll() async {
    final state = context.read<AppState>();
    await state.refresh();
    if (!mounted) return;
    await _loadCredit(force: true);
  }

  void _setCreditRange(RangePreset r) {
    if (r == _creditRange) return;
    setState(() => _creditRange = r);
    _loadCredit();
  }

  bool _match(Account a) {
    if (_filter != _AccountFilter.all) {
      final ok = switch (_filter) {
        _AccountFilter.healthy => a.status == 'healthy',
        _AccountFilter.cooling => a.status == 'cooling',
        _AccountFilter.paused => a.status == 'paused',
        _AccountFilter.disabled => a.status == 'disabled',
        _ => true,
      };
      if (!ok) return false;
    }
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return a.displayName.toLowerCase().contains(q) ||
        a.uid.toLowerCase().contains(q) ||
        (a.note ?? '').toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final accounts = state.overview.accounts.where(_match).toList()
      ..sort((a, b) {
        final rank = {'healthy': 0, 'cooling': 1, 'paused': 2, 'disabled': 3};
        final r = (rank[a.status] ?? 4).compareTo(rank[b.status] ?? 4);
        if (r != 0) return r;
        return (b.credits ?? 0).compareTo(a.credits ?? 0);
      });
    final creditMap = <String, List<CreditUsage>>{};
    for (final c in _creditUsage?.creditByAccount ?? const <CreditUsage>[]) {
      creditMap.putIfAbsent(c.key, () => []).add(c);
    }
    final totalUnits = _creditUsage?.totals.creditUnits ?? const <CreditUsage>[];
    final rangeWord = _rangeWord(_creditRange);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: '搜索昵称 / 备注 / UID',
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
        FilterChips<_AccountFilter>(
          values: _AccountFilter.values,
          selected: _filter,
          labelOf: (v) => v.label,
          onSelect: (v) => setState(() => _filter = v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 2),
          child: Row(
            children: [
              Text(
                '${accounts.length} 个账号 · 总余额 ${Fmt.credit(state.overview.totalCredits)}',
                style: theme.textTheme.labelSmall,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _busyAll
                    ? null
                    : () async {
                        setState(() => _busyAll = true);
                        final err = await state.checkinAll();
                        if (!mounted) return;
                        setState(() => _busyAll = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err ?? '已触发全量签到')),
                        );
                      },
                icon: _busyAll
                    ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.task_alt_rounded, size: 15),
                label: const Text('全部签到', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 1, 16, 2),
          child: Row(
            children: [
              PopupMenuButton<RangePreset>(
                initialValue: _creditRange,
                onSelected: _setCreditRange,
                tooltip: '切换消耗统计区间',
                position: PopupMenuPosition.under,
                color: Theme.of(context).cardTheme.color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                itemBuilder: (_) => [
                  for (final r in const [RangePreset.today, RangePreset.d7, RangePreset.d30, RangePreset.all])
                    PopupMenuItem(
                      value: r,
                      height: 38,
                      child: Text(
                        '${_rangeWord(r)}消耗',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: r == _creditRange ? FontWeight.w700 : FontWeight.w400,
                          color: r == _creditRange ? theme.colorScheme.primary : null,
                        ),
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_fire_department_rounded, size: 13, color: theme.colorScheme.primary),
                      const SizedBox(width: 3),
                      Text(
                        '$rangeWord消耗',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded, size: 16, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _creditLoading && _creditUsage == null
                    ? Text('积分消耗加载中…', style: theme.textTheme.labelSmall)
                    : Text(
                        creditSummary(totalUnits, empty: '暂无扣费记录'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            color: theme.colorScheme.primary,
            backgroundColor: Theme.of(context).cardTheme.color,
            child: accounts.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 50),
                      EmptyState(
                        icon: Icons.people_alt_outlined,
                        title: state.overview.accounts.isEmpty ? '账号池是空的' : '没有匹配的账号',
                        description: state.overview.accounts.isEmpty
                            ? '在面板里添加账号后，这里会自动出现'
                            : '换个筛选条件试试',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: accounts.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => _AccountCard(
                      account: accounts[i],
                      creditUnits: creditMap[accounts[i].uid] ?? const [],
                      creditLoaded: _creditUsage != null,
                      rangeWord: rangeWord,
                      onTap: () => _showDetail(
                        context,
                        accounts[i],
                        creditMap[accounts[i].uid] ?? const [],
                        rangeWord,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showDetail(
    BuildContext context,
    Account account,
    List<CreditUsage> creditUnits,
    String rangeWord,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AccountSheet(
        account: account,
        creditUnits: creditUnits,
        rangeWord: rangeWord,
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.creditUnits,
    required this.creditLoaded,
    required this.rangeWord,
    required this.onTap,
  });

  final Account account;
  final List<CreditUsage> creditUnits;
  final bool creditLoaded;
  final String rangeWord;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final color = switch (account.status) {
      'healthy' => colors.success,
      'cooling' => colors.warning,
      'paused' => colors.info,
      _ => colors.danger,
    };

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              account.displayName.characters.first.toUpperCase(),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (account.status != 'healthy')
                      Pill(label: account.statusLabel, color: color, dense: true),
                    if (account.enterprise) ...[
                      const SizedBox(width: 4),
                      const Pill(label: '企业', dense: true),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${account.filename ?? (account.uid.length > 10 ? account.uid.substring(0, 10) : account.uid)}'
                  '${account.lastSuccess != null ? ' · ${Fmt.ago(account.lastSuccess)}' : ''}',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (account.rateLimitedModels.isNotEmpty ||
                    account.proxyBlocked != null ||
                    (account.creditsExpiring ?? 0) > 0 ||
                    account.groups.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if ((account.creditsExpiring ?? 0) > 0)
                        Pill(
                          label: '将过期 ${Fmt.credit(account.creditsExpiring)}',
                          color: colors.warning,
                          dense: true,
                        ),
                      if (account.rateLimitedModels.isNotEmpty)
                        Pill(
                          label: '模型限额 ${account.rateLimitedModels.length}',
                          color: colors.warning,
                          dense: true,
                        ),
                      if (account.proxyBlocked != null) const Pill(label: '代理受限', dense: true),
                      for (final g in account.groups.take(2)) Pill(label: g, dense: true),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  account.credits == null ? '—' : Fmt.credit(account.credits),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  account.successRate == null ? '无请求' : '成功 ${Fmt.pct(account.successRate, digits: 0)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: (account.successRate ?? 100) >= 95 ? colors.success : colors.warning,
                  ),
                ),
                const SizedBox(height: 2),
                Tooltip(
                  message: '$rangeWord消耗',
                  child: Text(
                    creditLoaded
                        ? '消耗 ${creditSummary(creditUnits, empty: '0 积分')}'
                        : '消耗 —',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: creditLoaded && creditUnits.isNotEmpty
                          ? theme.colorScheme.primary
                          : theme.textTheme.labelSmall?.color,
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

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.account, this.creditUnits = const [], this.rangeWord = '今日'});
  final Account account;
  final List<CreditUsage> creditUnits;
  final String rangeWord;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  bool _busy = false;

  Future<void> _run(String action, String label) async {
    setState(() => _busy = true);
    final err = await context.read<AppState>().accountAction(widget.account.uid, action);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? '$label成功')),
    );
    if (err == null) Navigator.of(context).maybePop();
  }

  Future<void> _liveness() async {
    setState(() => _busy = true);
    final msg = await context.read<AppState>().accountLiveness(widget.account.uid);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg ?? '测活完成')));
  }

  Future<void> _editNote() async {
    final controller = TextEditingController(text: widget.account.note ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑备注', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 32,
          decoration: const InputDecoration(hintText: '例如：主力号 / 备用 / 公司账号'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(controller.text), child: const Text('保存')),
        ],
      ),
    );
    if (value == null || !mounted) return;
    final err = await context.read<AppState>().updateAccountNote(widget.account.uid, value.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? '备注已保存')));
    if (err == null) Navigator.of(context).maybePop();
  }

  Future<void> _editPriority() async {
    final options = [0, 10, 20, 30, 50, 80];
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('优先级（越小越先用）', style: TextStyle(fontSize: 15)),
        children: [
          for (final p in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(p),
              child: Row(
                children: [
                  Text(p == 0 ? '默认（0）' : '$p'),
                  const Spacer(),
                  if (widget.account.priority == p)
                    Icon(Icons.check_rounded, size: 17, color: Theme.of(ctx).colorScheme.primary),
                ],
              ),
            ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    final err = await context.read<AppState>().updateAccountPriority(widget.account.uid, value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? '优先级已更新')));
    if (err == null) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final appState = context.watch<AppState>();
    final a = widget.account;
    final id = a.filename ?? a.uid;
    final supports = (Capability c) => appState.api?.supports(c) != false;
    final hasUnsupported = !supports(Capability.accountPause) ||
        !supports(Capability.accountNote) ||
        !supports(Capability.accountDisable);
    final color = switch (a.status) {
      'healthy' => colors.success,
      'cooling' => colors.warning,
      'paused' => colors.info,
      _ => colors.danger,
    };

    return SheetBody(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    a.displayName.characters.first.toUpperCase(),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.displayName, style: theme.textTheme.titleLarge?.copyWith(fontSize: 17)),
                      const SizedBox(height: 3),
                      Text(id, style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: id));
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('已复制 UID')));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Pill(label: a.statusLabel, color: color),
                const SizedBox(width: 8),
                if (a.checkinDone) const Pill(label: '今日已签到', color: Color(0xFF34D399)),
                if (a.inFlight > 0) ...[
                  const SizedBox(width: 8),
                  Pill(label: '并发 ${a.inFlight}', color: colors.info),
                ],
              ],
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  MetricRow(label: '剩余积分', value: Fmt.credit(a.credits)),
                  MetricRow(label: '累计获得', value: Fmt.credit(a.creditsTotal)),
                  MetricRow(
                    label: '${widget.rangeWord}消耗',
                    value: creditSummary(widget.creditUnits, empty: '0 积分'),
                    valueColor: widget.creditUnits.isEmpty ? null : theme.colorScheme.primary,
                  ),
                  if (a.creditsExpiring != null && a.creditsExpiring! > 0)
                    MetricRow(
                      label: '即将过期',
                      value: a.creditsEarliestExpiry == null
                          ? Fmt.credit(a.creditsExpiring)
                          : '${Fmt.credit(a.creditsExpiring)} · 最早 ${Fmt.dateTime(a.creditsEarliestExpiry)}',
                      valueColor: colors.warning,
                    ),
                  if (a.note != null) MetricRow(label: '备注', value: a.note!),
                  MetricRow(
                    label: '成功率',
                    value: a.successRate == null ? '—' : Fmt.pct(a.successRate),
                  ),
                  MetricRow(label: '累计请求', value: '${Fmt.count(a.successCount + a.errTotal)}'),
                  MetricRow(label: '累计 token', value: Fmt.tokens(a.tokens.totalTokens)),
                  MetricRow(label: '最后成功', value: Fmt.ago(a.lastSuccess)),
                  if (a.coolRemainingSec != null)
                    MetricRow(
                      label: '冷却剩余',
                      value: '${(a.coolRemainingSec! / 60).ceil()} 分钟'
                          '${a.coolKind != null ? ' · ${a.coolKind}' : ''}',
                      valueColor: colors.warning,
                    ),
                  if (a.coolReason != null) MetricRow(label: '冷却原因', value: a.coolReason!),
                  if (a.lastLiveness != null)
                    MetricRow(
                      label: '最近测活',
                      value: a.lastLiveness!.ok
                          ? '成功 · ${Fmt.ms(a.lastLiveness!.durationMs)} · ${Fmt.ago(a.lastLiveness!.at)}'
                          : '失败 · ${a.lastLiveness!.error ?? a.lastLiveness!.status}',
                      valueColor: a.lastLiveness!.ok ? colors.success : colors.danger,
                    ),
                  if (a.priority > 0) MetricRow(label: '优先级', value: '${a.priority}'),
                  if (a.groups.isNotEmpty) MetricRow(label: '分组', value: a.groups.join('、')),
                  if (a.lastErr != null)
                    MetricRow(label: '最近错误', value: a.lastErr!, valueColor: colors.danger),
                ],
              ),
            ),
            if (a.rateLimitedModels.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('模型级限额', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in a.rateLimitedModels)
                    Pill(
                      label: '${m.model} · ${m.kindLabel}'
                          '${m.until != null ? ' · ${Fmt.time(m.until)} 恢复' : ''}',
                      color: colors.warning,
                      dense: true,
                    ),
                ],
              ),
            ],
            if (a.blockedModels.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('屏蔽模型', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in a.blockedModels)
                    Pill(label: '${m.auto ? '自动 · ' : ''}${m.model}', dense: true),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Text('运维操作', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ActionChip(
                  icon: Icons.account_balance_wallet_outlined,
                  label: '刷新余额',
                  busy: _busy,
                  onTap: () => _run('balance', '刷新余额'),
                ),
                _ActionChip(
                  icon: Icons.task_alt_rounded,
                  label: '立即签到',
                  busy: _busy,
                  onTap: () => _run('checkin', '签到'),
                ),
                if (a.paused && supports(Capability.accountResume))
                  _ActionChip(
                    icon: Icons.play_arrow_rounded,
                    label: '恢复选号',
                    busy: _busy,
                    onTap: () => _run('resume', '恢复'),
                  )
                else if (!a.paused && supports(Capability.accountPause))
                  _ActionChip(
                    icon: Icons.pause_rounded,
                    label: '暂停选号',
                    busy: _busy,
                    onTap: () => _run('pause', '暂停'),
                  ),
                if (supports(Capability.accountRevive))
                  _ActionChip(
                    icon: Icons.healing_rounded,
                    label: '解冻',
                    busy: _busy,
                    onTap: () => _run('revive', '解冻'),
                  ),
                _ActionChip(
                  icon: Icons.monitor_heart_outlined,
                  label: '测活',
                  busy: _busy,
                  onTap: _liveness,
                ),
                if (supports(Capability.accountNote))
                  _ActionChip(
                    icon: Icons.edit_note_rounded,
                    label: '编辑备注',
                    busy: _busy,
                    onTap: _editNote,
                  ),
                if (supports(Capability.accountPriority))
                  _ActionChip(
                    icon: Icons.low_priority_rounded,
                    label: '优先级',
                    busy: _busy,
                    onTap: _editPriority,
                  ),
                if (supports(Capability.accountDisable))
                  _ActionChip(
                    icon: Icons.block_rounded,
                    label: '禁用',
                    danger: true,
                    busy: _busy,
                    onTap: () => _run('disable', '禁用'),
                  ),
              ],
            ),
            if (hasUnsupported) ...[
              const SizedBox(height: 10),
              Text(
                '当前模式不支持该操作（上游未提供对应接口）',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool busy;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = danger ? context.colors.danger : theme.colorScheme.primary;
    return InkWell(
      onTap: busy ? null : onTap,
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
            Text(label,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}
