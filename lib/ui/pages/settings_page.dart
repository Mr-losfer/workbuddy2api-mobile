import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../services/widget_bridge.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'credits_page.dart';
import 'layout_editor_page.dart';
import 'logs_page.dart';
import 'providers_page.dart';
import 'sites_page.dart';
import 'update_sheet.dart';
import 'web_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _version = '1.0.0';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final site = state.site;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
      children: [
        SectionHeader(title: '站点与服务'),
        _Group(children: [
          _SettingRow(
            icon: Icons.dns_outlined,
            title: '多站管理',
            subtitle: site == null ? '还没有配置站点' : '当前：${site.name} · ${site.host}',
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SitesPage())),
          ),
          if (site?.isManager == true)
            _SettingRow(
              icon: Icons.layers_outlined,
              title: '当前模式',
              subtitle: '${site!.siteMode.label} · 点击切换站点或模式',
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SitesPage())),
            ),
          _SettingRow(
            icon: Icons.public_rounded,
            title: '网页版面板',
            subtitle: '在内置浏览器打开当前站点',
            onTap: site == null
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => WebPage(
                        url: '${site.baseUrl}${site.siteMode.webPath}',
                        title: site.name,
                      ),
                    )),
          ),
          _SettingRow(
            icon: Icons.info_outline_rounded,
            title: '服务端版本',
            subtitle: state.overview.version.isEmpty
                ? (site?.isManager == true ? '连接后显示服务版本' : '连接后显示面板版本')
                : (site?.isManager == true
                    ? 'workbuddy-manager v${state.overview.version}'
                    : 'workbuddy2api-panel v${state.overview.version} · 已运行 ${Fmt.uptime(state.overview.uptimeSec)}'),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '首页'),
        _Group(children: [
          _SettingRow(
            icon: Icons.dashboard_customize_outlined,
            title: '首页布局',
            subtitle: '${state.visibleSections.length} 个模块 · 排序与显隐',
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const LayoutEditorPage())),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '数据与工具'),
        _Group(children: [
          _SettingRow(
            icon: Icons.hub_outlined,
            title: '平台账号',
            subtitle: 'Trae / Qoder / 商汤小浣熊：额度、测活、签到',
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ProvidersPage())),
          ),
          _SettingRow(
            icon: Icons.savings_outlined,
            title: '积分与到期',
            subtitle: '积分包到期构成与积分获取流水',
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const CreditsPage())),
          ),
          _SettingRow(
            icon: Icons.article_outlined,
            title: '运行日志',
            subtitle: '任务与系统日志，按频道、级别筛选',
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const LogsPage())),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '桌面小组件', subtitle: '长按桌面空白处 → 小组件 → WorkBuddy 面板'),
        _Group(children: [
          _SettingRow(
            icon: Icons.schedule_rounded,
            title: '组件数据刷新',
            subtitle: _intervalLabel(state.widgetInterval),
            onTap: () => _pickInterval(context, state),
          ),
          _SettingRow(
            icon: Icons.widgets_outlined,
            title: '立即刷新组件',
            subtitle: '把当前数据同步到桌面小组件',
            onTap: () async {
              await state.syncNative();
              await WidgetBridge.refreshWidgets();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('已同步到桌面小组件')));
            },
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '后台与提醒'),
        _Group(children: [
          _SettingRow(
            icon: Icons.sync_rounded,
            title: '后台自动刷新',
            subtitle: '退出应用后仍按刷新频率拉取数据并更新组件',
            trailing: Switch.adaptive(
              value: state.backgroundEnabled,
              onChanged: (v) => state.setBackgroundEnabled(v),
            ),
          ),
          _SettingRow(
            icon: Icons.notifications_active_outlined,
            title: '紧急情况通知',
            subtitle: state.notificationsGranted
                ? '账号全部不可用 / 成功率骤降时推送通知'
                : '需要通知权限，点击右侧开关授权',
            trailing: Switch.adaptive(
              value: state.notifyEnabled,
              onChanged: (v) async {
                if (v && !state.notificationsGranted) {
                  final ok = await state.requestNotifications();
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('通知权限被拒绝，请在系统设置里允许通知')),
                    );
                    return;
                  }
                }
                await state.setNotifyEnabled(v);
              },
            ),
          ),
          _SettingRow(
            icon: Icons.warning_amber_rounded,
            title: '告警阈值',
            subtitle: '成功率低于 ${state.notifyRate}% 时提醒',
            onTap: () => _pickThreshold(context, state),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '更新'),
        _Group(children: [
          _SettingRow(
            icon: Icons.system_update_alt_rounded,
            title: '检查更新',
            subtitle: '当前版本 v$_version',
            onTap: () => manualCheckUpdate(context, _version),
          ),
          _SettingRow(
            icon: Icons.autorenew_rounded,
            title: '自动检查更新',
            subtitle: '启动时检查 GitHub 仓库的新版本',
            trailing: Switch.adaptive(
              value: state.autoUpdate,
              onChanged: (v) => state.setAutoUpdate(v),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '外观'),
        _Group(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Icon(Icons.dark_mode_outlined, size: 19, color: theme.textTheme.bodySmall?.color),
                const SizedBox(width: 12),
                Text('主题', style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: _ThemeSelector(
              mode: state.themeMode,
              onChanged: (m) => state.setThemeMode(m),
            ),
          ),
        ]),
        const SizedBox(height: 18),
        SectionHeader(title: '关于'),
        _Group(children: [
          _SettingRow(
            icon: Icons.auto_awesome_mosaic_outlined,
            title: '后端项目 · workbuddy2api-panel',
            subtitle: '作者 @yreidev，本应用是它的原生安卓客户端',
            onTap: () => launchUrl(
              Uri.parse('https://github.com/yreidev/workbuddy2api-panel'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          _SettingRow(
            icon: Icons.code_rounded,
            title: '客户端仓库',
            subtitle: 'github.com/Mr-losfer/workbuddy2api-mobile',
            onTap: () => launchUrl(
              Uri.parse('https://github.com/Mr-losfer/workbuddy2api-mobile'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          _SettingRow(
            icon: Icons.volunteer_activism_outlined,
            title: '开源致谢',
            subtitle: 'Flutter · Material 3 · fl_chart · 以及后端 AGPL-3.0 社区',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'WorkBuddy 面板',
              applicationVersion: 'v$_version',
              applicationLegalese: '客户端由社区维护；后端 © yreidev 与贡献者（AGPL-3.0）',
            ),
          ),
        ]),
        const SizedBox(height: 22),
        Center(
          child: Column(
            children: [
              Text('WorkBuddy 面板 · 安卓原生客户端', style: theme.textTheme.labelSmall),
              const SizedBox(height: 4),
              Text('v$_version · Material You', style: theme.textTheme.labelSmall?.copyWith(fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }

  String _intervalLabel(int minutes) {
    if (minutes >= 720) return '每 12 小时';
    if (minutes >= 360) return '每 6 小时';
    if (minutes >= 180) return '每 3 小时';
    if (minutes >= 60) return '每 ${minutes ~/ 60} 小时';
    return '每 $minutes 分钟';
  }

  void _pickInterval(BuildContext context, AppState state) {
    const options = [15, 30, 60, 180, 360, 720];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SheetBody(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('组件数据刷新频率', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('越频繁越实时，也更耗电；系统省电模式下会被合并。',
                style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 12),
            for (final m in options)
              ListTile(
                onTap: () {
                  state.setWidgetInterval(m);
                  Navigator.pop(ctx);
                },
                title: Text(_intervalLabel(m), style: const TextStyle(fontSize: 14)),
                trailing: state.widgetInterval == m
                    ? Icon(Icons.check_circle_rounded,
                        size: 19, color: Theme.of(ctx).colorScheme.primary)
                    : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
          ],
        ),
      ),
    );
  }

  void _pickThreshold(BuildContext context, AppState state) {
    var value = state.notifyRate.toDouble();
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SheetBody(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('告警阈值', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text('当今日请求成功率低于该值时推送通知。',
                  style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text('${value.round()}%',
                      style: AppTheme.numeric(ctx, size: 30)),
                  const Spacer(),
                  Text('建议 80%', style: Theme.of(ctx).textTheme.labelSmall),
                ],
              ),
              Slider(
                value: value,
                min: 50,
                max: 99,
                divisions: 49,
                label: '${value.round()}%',
                onChanged: (v) => setLocal(() => value = v),
                onChangeEnd: (v) => state.setNotifyRate(v.round()),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    state.setNotifyRate(value.round());
                    Navigator.pop(ctx);
                  },
                  child: const Text('保存'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final items = [
      (ThemeMode.system, '跟随系统', Icons.brightness_auto_rounded),
      (ThemeMode.light, '浅色', Icons.light_mode_rounded),
      (ThemeMode.dark, '深色', Icons.dark_mode_rounded),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B1119) : const Color(0xFFF1F4FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (m, label, icon) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(m),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: mode == m
                        ? (isDark ? const Color(0xFF1B2534) : Colors.white)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: mode == m && !isDark
                        ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon,
                          size: 14,
                          color: mode == m
                              ? theme.colorScheme.primary
                              : theme.textTheme.labelSmall?.color),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: mode == m ? FontWeight.w700 : FontWeight.w500,
                          color: mode == m
                              ? theme.colorScheme.primary
                              : theme.textTheme.labelSmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 52),
                child: Divider(height: 1, color: Theme.of(context).dividerTheme.color),
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: theme.textTheme.bodySmall?.color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!,
                        style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5, height: 1.35)),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: theme.textTheme.labelSmall?.color),
          ],
        ),
      ),
    );
  }
}
