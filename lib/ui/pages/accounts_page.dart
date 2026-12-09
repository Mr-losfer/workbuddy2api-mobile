import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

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

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  final TextEditingController _search = TextEditingController();
  _AccountFilter _filter = _AccountFilter.all;
  bool _busyAll = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => state.refresh(),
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
                      onTap: () => _showDetail(context, accounts[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _showDetail(BuildContext context, Account account) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AccountSheet(account: account),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.onTap});

  final Account account;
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
                  '${account.uid.length > 10 ? account.uid.substring(0, 10) : account.uid}'
                  '${account.lastSuccess != null ? ' · ${Fmt.ago(account.lastSuccess)}' : ''}',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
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
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.account});
  final Account account;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final a = widget.account;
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
                      Text(a.uid, style: theme.textTheme.labelSmall),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: a.uid));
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
                  if (a.creditsExpiring != null)
                    MetricRow(
                      label: '即将过期',
                      value: Fmt.credit(a.creditsExpiring),
                      valueColor: colors.warning,
                    ),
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
                      value: '${(a.coolRemainingSec! / 60).ceil()} 分钟',
                      valueColor: colors.warning,
                    ),
                  if (a.priority > 0) MetricRow(label: '优先级', value: '${a.priority}'),
                  if (a.groups.isNotEmpty) MetricRow(label: '分组', value: a.groups.join('、')),
                  if (a.lastErr != null)
                    MetricRow(label: '最近错误', value: a.lastErr!, valueColor: colors.danger),
                ],
              ),
            ),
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
                if (a.paused)
                  _ActionChip(
                    icon: Icons.play_arrow_rounded,
                    label: '恢复选号',
                    busy: _busy,
                    onTap: () => _run('resume', '恢复'),
                  )
                else
                  _ActionChip(
                    icon: Icons.pause_rounded,
                    label: '暂停选号',
                    busy: _busy,
                    onTap: () => _run('pause', '暂停'),
                  ),
                _ActionChip(
                  icon: Icons.healing_rounded,
                  label: '解冻',
                  busy: _busy,
                  onTap: () => _run('revive', '解冻'),
                ),
                _ActionChip(
                  icon: Icons.block_rounded,
                  label: '禁用',
                  danger: true,
                  busy: _busy,
                  onTap: () => _run('disable', '禁用'),
                ),
              ],
            ),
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
