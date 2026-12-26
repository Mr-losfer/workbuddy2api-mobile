import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../state/app_state.dart';
import '../shell_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/unsupported_panel.dart';
import 'accounts_page.dart';
import 'home_page.dart';
import 'onboarding_page.dart';
import 'requests_page.dart';
import 'settings_page.dart';
import 'sites_page.dart';
import 'update_sheet.dart';
import 'usage_page.dart';
import 'web_page.dart';

class ShellPage extends StatefulWidget {
  const ShellPage({super.key, this.initialIndex = 0, this.autoCheck = true});

  /// 仅用于截图 / 测试时直接定位到某个 Tab。
  final int initialIndex;

  /// 测试环境关闭自动检查更新。
  final bool autoCheck;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  late int _index = widget.initialIndex;

  @override
  void initState() {
    super.initState();
    if (!widget.autoCheck) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      autoCheckUpdate(context, info.version);
    });
  }

  static const _titles = ['总览', '用量', '请求', '账号', '设置'];
  static const _pages = <Widget>[
    HomePage(),
    UsagePage(),
    RequestsPage(),
    AccountsPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final site = state.site;
    final showMode = site?.isManager == true ||
        state.sites.map((s) => s.mode).toSet().length > 1;

    return PopScope(
      canPop: _index == 0,
      onPopInvoked: (didPop) {
        if (!didPop && _index != 0) setState(() => _index = 0);
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 18,
          title: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(anim),
                child: child,
              ),
            ),
            child: Text(_titles[_index], key: ValueKey(_index)),
          ),
          actions: [
            _SitePill(
              name: site?.name ?? '未连接',
              mode: showMode ? site?.siteMode : null,
              onTap: () => _showSites(context),
            ),
            const SizedBox(width: 2),
            IconButton(
              tooltip: '打开网页版',
              onPressed: site == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => WebPage(
                          url: '${site.baseUrl}${site.siteMode.webPath}',
                          title: site.name,
                        ),
                      )),
              icon: const Icon(Icons.public_rounded, size: 21),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: ShellScope(
          index: _index,
          openTab: (i) => setState(() => _index = i),
          child: Column(
            children: [
              if (state.authFailed)
                _AuthBanner(
                  managerCookie: state.site?.isManager == true &&
                      state.site?.authType == 'cookie',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => SiteFormPage(existing: state.site)),
                  ),
                ),
              if (state.error != null && state.hasData && !state.authFailed)
                _ErrorBanner(message: state.error!),
              Expanded(
                child: IndexedStack(index: _index, children: _pages),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: '总览',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights_rounded),
              label: '用量',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: '请求',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_alt_outlined),
              selectedIcon: Icon(Icons.people_alt_rounded),
              label: '账号',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: '设置',
            ),
          ],
        ),
      ),
    );
  }

  void _showSites(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _SiteSwitcherSheet(),
    );
  }
}

class _SitePill extends StatelessWidget {
  const _SitePill({required this.name, required this.onTap, this.mode});

  final String name;
  final VoidCallback onTap;
  final SiteMode? mode;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 7, 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF141B26) : const Color(0xFFEFF3FA),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: isDark ? const Color(0xFF202B3A) : const Color(0xFFE1E7F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const StatusDot(color: Color(0xFF34D399), size: 6, glow: true),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 76),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            if (mode != null) ...[
              const SizedBox(width: 5),
              ModeBadge(mode: mode!),
            ],
            const Icon(Icons.expand_more_rounded, size: 15),
          ],
        ),
      ),
    );
  }
}

class _SiteSwitcherSheet extends StatelessWidget {
  const _SiteSwitcherSheet();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final showMode = state.sites.map((s) => s.mode).toSet().length > 1;
    return SheetBody(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('切换站点', style: theme.textTheme.titleLarge),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SitesPage()));
                },
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('管理'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final site in state.sites)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () {
                  if (site.id != state.site?.id) state.switchSite(site.id);
                  Navigator.of(context).pop();
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: site.id == state.site?.id
                        ? theme.colorScheme.primary.withOpacity(0.08)
                        : (theme.brightness == Brightness.dark
                            ? const Color(0xFF111823)
                            : const Color(0xFFF7F9FD)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: site.id == state.site?.id
                          ? theme.colorScheme.primary.withOpacity(0.35)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          site.name.characters.first.toUpperCase(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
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
                                  child: Text(site.name,
                                      style: theme.textTheme.titleMedium?.copyWith(fontSize: 14)),
                                ),
                                if (showMode || site.isManager) ...[
                                  const SizedBox(width: 6),
                                  ModeBadge(mode: site.siteMode),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(site.host, style: theme.textTheme.labelSmall),
                          ],
                        ),
                      ),
                      if (site.id == state.site?.id)
                        Icon(Icons.check_circle_rounded,
                            size: 19, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SiteFormPage()));
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加站点'),
          ),
        ],
      ),
    );
  }
}

class _AuthBanner extends StatelessWidget {
  const _AuthBanner({required this.onTap, this.managerCookie = false});
  final VoidCallback onTap;
  final bool managerCookie;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.danger.withOpacity(0.1),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          child: Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 15, color: colors.danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    managerCookie ? '会话已过期，请重新登录' : '密钥失效，数据可能不是最新的',
                    style: TextStyle(fontSize: 12, color: colors.danger)),
              ),
              Text('去更新', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.danger)),
              Icon(Icons.chevron_right_rounded, size: 16, color: colors.danger),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      color: colors.warning.withOpacity(0.1),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 14, color: colors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: colors.warning),
            ),
          ),
        ],
      ),
    );
  }
}
