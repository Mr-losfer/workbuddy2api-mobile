import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'onboarding_page.dart';

class SitesPage extends StatelessWidget {
  const SitesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('多站管理'),
        actions: [
          IconButton(
            tooltip: '添加站点',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SiteFormPage())),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            '在多个面板之间切换，数据与密钥各自独立。顶部胶囊按钮可快速切换当前站点。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (state.sites.isEmpty)
            const EmptyState(
              icon: Icons.dns_outlined,
              title: '还没有站点',
              description: '添加一个面板域名即可开始',
            ),
          for (final site in state.sites)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        site.name.characters.first.toUpperCase(),
                        style: TextStyle(
                          fontSize: 15,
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
                              Flexible(child: Text(site.name, style: theme.textTheme.titleMedium)),
                              if (site.id == state.site?.id) ...[
                                const SizedBox(width: 8),
                                Pill(label: '当前', dense: true, color: context.colors.success),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(site.host, style: theme.textTheme.labelSmall),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded, size: 19),
                      onSelected: (v) async {
                        if (v == 'switch') {
                          await state.switchSite(site.id);
                          if (context.mounted) Navigator.of(context).pop();
                        } else if (v == 'edit') {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => SiteFormPage(existing: site),
                          ));
                        } else if (v == 'delete') {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('删除站点'),
                              content: Text('确定删除「${site.name}」？本机保存的密钥会一并移除。'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('取消')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('删除')),
                              ],
                            ),
                          );
                          if (ok == true) await state.deleteSite(site.id);
                        }
                      },
                      itemBuilder: (_) => [
                        if (site.id != state.site?.id)
                          const PopupMenuItem(value: 'switch', child: Text('切换到该站点')),
                        const PopupMenuItem(value: 'edit', child: Text('编辑')),
                        const PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SiteFormPage())),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加站点'),
          ),
        ],
      ),
    );
  }
}
