import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adapter.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/unsupported_panel.dart';

String creditSourceLabel(String s) => switch (s) {
      'checkin' => '每日签到',
      'task' => '成长任务',
      'compensation' => '积分补偿',
      'travel' => '猫猫旅行',
      'gift' => '新手礼包',
      'redeem' => '连登兑换',
      _ => s.isEmpty ? '其他' : s,
    };

/// 积分：到期构成（/panel/api/packages）+ 获取流水（/panel/api/credit_log）。
class CreditsPage extends StatefulWidget {
  const CreditsPage({super.key});

  @override
  State<CreditsPage> createState() => _CreditsPageState();
}

class _CreditsPageState extends State<CreditsPage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  PackagesData? _packages;
  String? _pkgError;
  bool _pkgLoading = true;

  CreditLogData? _log;
  String? _logError;
  bool _logLoading = true;
  String _source = '';

  @override
  void initState() {
    super.initState();
    _loadPackages();
    _loadLog();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadPackages() async {
    if (context.read<AppState>().api?.supports(Capability.packages) == false) return;
    if (mounted) setState(() => _pkgLoading = true);
    try {
      final data = await context.read<AppState>().fetchPackages();
      if (!mounted) return;
      setState(() {
        _packages = data;
        _pkgError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _pkgError = e is ApiException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _pkgLoading = false);
    }
  }

  Future<void> _loadLog() async {
    if (context.read<AppState>().api?.supports(Capability.creditLog) == false) return;
    if (mounted) setState(() => _logLoading = true);
    try {
      final data = await context
          .read<AppState>()
          .fetchCreditLog(limit: 200, source: _source.isEmpty ? null : _source);
      if (!mounted) return;
      setState(() {
        _log = data;
        _logError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _logError = e is ApiException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _logLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = context.watch<AppState>();
    if (state.api?.supports(Capability.packages) == false &&
        state.api?.supports(Capability.creditLog) == false) {
      return Scaffold(
        appBar: AppBar(title: const Text('积分与到期')),
        body: UnsupportedPanel(
          icon: Icons.savings_outlined,
          title: '当前模式不支持积分包与流水',
          description: '可在「账号」页查看各账号的积分余额概览。',
          mode: state.api!.mode,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('积分与到期'),
        bottom: TabBar(
          controller: _tab,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: Colors.transparent,
          tabs: const [Tab(text: '到期构成'), Tab(text: '积分流水')],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildPackages(context, theme),
          _buildLog(context, theme),
        ],
      ),
    );
  }

  // ---------------- 到期构成 ----------------

  Widget _buildPackages(BuildContext context, ThemeData theme) {
    final data = _packages;
    final accounts = data?.accounts ?? const <PackageAccount>[];
    final totalRemain = accounts.fold<int>(0, (s, a) => s + a.remain);
    var soon3 = 0;
    var soon7 = 0;
    for (final a in accounts) {
      for (final p in a.packages) {
        final d = p.daysLeft;
        if (d == null) continue;
        if (d <= 3) {
          soon3 += p.remain;
        } else if (d <= 7) {
          soon7 += p.remain;
        }
      }
    }

    return RefreshIndicator(
      onRefresh: _loadPackages,
      color: theme.colorScheme.primary,
      backgroundColor: Theme.of(context).cardTheme.color,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
        children: [
          if (_pkgError != null)
            AppCard(
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, color: context.colors.warning, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_pkgError!, style: theme.textTheme.bodySmall)),
                  TextButton(onPressed: _loadPackages, child: const Text('重试')),
                ],
              ),
            )
          else ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('全站剩余积分',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (_pkgLoading)
                        const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(Fmt.credit(totalRemain.toDouble()), style: AppTheme.numeric(context, size: 34)),
                      const SizedBox(width: 6),
                      Text('积分 · ${accounts.length} 个账号', style: theme.textTheme.labelSmall),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _MiniStat(label: '3 天内到期', value: Fmt.credit(soon3.toDouble()), color: context.colors.danger),
                      _MiniStat(label: '4–7 天内到期', value: Fmt.credit(soon7.toDouble()), color: context.colors.warning),
                      _MiniStat(label: '可估算', value: _pkgLoading ? '…' : '${accounts.where((a) => a.error == null).length} 个号'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_pkgLoading && data == null)
              const Padding(
                padding: EdgeInsets.only(top: 30),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
              )
            else if (accounts.isEmpty)
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: '没有积分包数据',
                description: '面板需要至少有一个未禁用的 WorkBuddy 账号',
              )
            else
              for (final a in accounts) ...[
                _PackageCard(account: a),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );
  }

  // ---------------- 积分流水 ----------------

  Widget _buildLog(BuildContext context, ThemeData theme) {
    final data = _log;
    final entries = data?.entries ?? const <CreditEntry>[];
    final sources = <String>[...?data?.bySource.map((s) => s.key)];

    return Column(
      children: [
        if (sources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: FilterChips<String>(
              values: ['', ...sources],
              selected: _source,
              labelOf: (s) => s.isEmpty ? '全部来源' : creditSourceLabel(s),
              onSelect: (s) {
                setState(() => _source = s);
                _loadLog();
              },
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadLog,
            color: theme.colorScheme.primary,
            backgroundColor: Theme.of(context).cardTheme.color,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
              children: [
                if (_logError != null)
                  AppCard(
                    child: Row(
                      children: [
                        Icon(Icons.cloud_off_rounded, color: context.colors.warning, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Text(_logError!, style: theme.textTheme.bodySmall)),
                        TextButton(onPressed: _loadLog, child: const Text('重试')),
                      ],
                    ),
                  )
                else ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('本区间共领取',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            if (_logLoading)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text('+${Fmt.credit((data?.total ?? 0).toDouble())}',
                                style: AppTheme.numeric(context, size: 32, color: context.colors.success)),
                            const SizedBox(width: 6),
                            Text('积分 · ${data?.count ?? 0} 笔', style: theme.textTheme.labelSmall),
                            const Spacer(),
                            if (data?.more == true)
                              Text('仅显示最近 ${data?.limit ?? 0} 笔', style: theme.textTheme.labelSmall),
                          ],
                        ),
                        if (data != null && data.bySource.length > 1) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final s in data.bySource)
                                Pill(
                                  label: '${creditSourceLabel(s.key)} +${Fmt.credit(s.credit.toDouble())}',
                                  dense: true,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_logLoading && data == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 30),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
                    )
                  else if (entries.isEmpty)
                    const EmptyState(
                      icon: Icons.savings_outlined,
                      title: '这段时间没有领到积分',
                      description: '签到、成长任务、旅行领奖等记录会逐笔出现在这里',
                    )
                  else
                    for (final e in entries) ...[
                      _CreditRow(entry: e),
                      const SizedBox(height: 8),
                    ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});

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

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.account});

  final PackageAccount account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final a = account;
    final ratio = a.size > 0 ? (a.remain / a.size).clamp(0.0, 1.0) : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  a.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
                ),
              ),
              if (a.realm != null) ...[
                Pill(label: platformName(a.realm), dense: true),
                const SizedBox(width: 6),
              ],
              Text(
                '${Fmt.credit(a.remain.toDouble())} / ${Fmt.credit(a.size.toDouble())}',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (a.error != null) ...[
            const SizedBox(height: 6),
            Text(a.error!, style: theme.textTheme.labelSmall?.copyWith(color: colors.danger)),
          ] else ...[
            if (ratio != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.primary.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation(theme.colorScheme.primary),
                ),
              ),
            ],
            if (a.packages.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final p in a.packages) _PackageRow(pkg: p),
            ] else ...[
              const SizedBox(height: 6),
              Text('没有到期明细', style: theme.textTheme.labelSmall),
            ],
          ],
        ],
      ),
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({required this.pkg});

  final CreditPackage pkg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final days = pkg.daysLeft;
    Color? color;
    if (days != null) {
      if (days <= 3) {
        color = colors.danger;
      } else if (days <= 7) {
        color = colors.warning;
      }
    }
    final exp = pkg.expiresAt;
    final expText = exp == null
        ? '长期有效'
        : '${exp.month.toString().padLeft(2, '0')}-${exp.day.toString().padLeft(2, '0')}'
            '${pkg.refresh ? ' 刷新' : ' 到期'}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              pkg.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${Fmt.count(pkg.remain)} / ${Fmt.count(pkg.size)}',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 122,
            child: Text(
              days == null
                  ? expText
                  : '$expText · ${days <= 0 ? (days < 0 ? '已过期' : '今天到期') : '剩 $days 天'}',
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreditRow extends StatelessWidget {
  const _CreditRow({required this.entry});

  final CreditEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final e = entry;
    final who = e.nickname ?? (e.uid.length > 10 ? e.uid.substring(0, 10) : e.uid);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.success.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.add_rounded, size: 17, color: colors.success),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(creditSourceLabel(e.source),
                        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    if (e.detail != null && e.detail!.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          e.detail!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '$who · ${Fmt.dateTime(e.time)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '+${Fmt.count(e.credit)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colors.success,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
