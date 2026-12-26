import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adapter.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

class LayoutEditorPage extends StatelessWidget {
  const LayoutEditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final visible = state.visibleSections;
    final hidden = state.homeOrder.where((s) => state.hiddenSections.contains(s)).toList();

    bool unsupported(HomeSection s) {
      final cap = switch (s) {
        HomeSection.capacity => Capability.capacity,
        HomeSection.expiry => Capability.expiry,
        _ => null,
      };
      return cap != null && state.api?.supports(cap) == false;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('首页布局'),
        actions: [
          TextButton(
            onPressed: () => state.resetHomeLayout(),
            child: const Text('恢复默认', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '拖动右侧手柄调整顺序，开关控制是否在首页显示。首页上也可以直接长按卡片拖动。',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(title: '显示中（${visible.length}）'),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: visible.length,
            onReorder: (oldIndex, newIndex) => state.moveSection(oldIndex, newIndex),
            itemBuilder: (context, i) {
              final s = visible[i];
              final disabled = unsupported(s);
              return Padding(
                key: ValueKey('v_${s.name}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Opacity(
                  opacity: disabled ? 0.5 : 1.0,
                  child: AppCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          enabled: !disabled,
                          child: Icon(Icons.drag_indicator_rounded,
                              size: 19, color: theme.textTheme.labelSmall?.color),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
                              const SizedBox(height: 2),
                              Text(
                                disabled ? '当前模式不支持 · ${s.subtitle}' : s.subtitle,
                                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: true,
                          onChanged: disabled
                              ? null
                              : (_) => state.setSectionHidden(s, true),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          if (hidden.isNotEmpty) ...[
            const SizedBox(height: 14),
            SectionHeader(title: '已隐藏（${hidden.length}）'),
            for (final s in hidden)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Opacity(
                  opacity: unsupported(s) ? 0.5 : 1.0,
                  child: AppCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(
                      children: [
                        Icon(Icons.visibility_off_outlined,
                            size: 17, color: theme.textTheme.labelSmall?.color),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 13,
                                    color: theme.textTheme.bodySmall?.color,
                                  )),
                              const SizedBox(height: 2),
                              Text(
                                unsupported(s) ? '当前模式不支持 · ${s.subtitle}' : s.subtitle,
                                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: false,
                          onChanged: unsupported(s)
                              ? null
                              : (_) => state.setSectionHidden(s, false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_outlined,
                    size: 17, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '「模型可用量」需要在面板里至少有该模型的一次真实请求，才能拿到实测单价来折算。',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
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
