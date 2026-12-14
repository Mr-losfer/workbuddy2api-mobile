import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class ModelsPage extends StatefulWidget {
  const ModelsPage({super.key});

  @override
  State<ModelsPage> createState() => _ModelsPageState();
}

class _ModelsPageState extends State<ModelsPage> {
  final TextEditingController _search = TextEditingController();
  String _target = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final colors = context.colors;
    final usage = <String, UsageRow>{};
    for (final row in state.weekUsage.byModel) {
      usage[row.displayName] = row;
    }

    final q = _search.text.trim().toLowerCase();
    final targets = <String>[];
    for (final m in state.models) {
      if (m.targetId.isNotEmpty && !targets.contains(m.targetId)) targets.add(m.targetId);
    }
    final models = state.models
        .where((m) => _target.isEmpty || m.targetId == _target)
        .where((m) => q.isEmpty || m.id.toLowerCase().contains(q) || (m.vendor ?? '').toLowerCase().contains(q))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('模型目录')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: '搜索模型 / 厂商',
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
          if (targets.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: FilterChips<String>(
                values: ['', ...targets],
                selected: _target,
                labelOf: (t) => t.isEmpty ? '全部平台' : platformName(t),
                onSelect: (t) => setState(() => _target = t),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => state.refresh(silent: true),
              color: theme.colorScheme.primary,
              backgroundColor: Theme.of(context).cardTheme.color,
              child: models.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 40),
                        EmptyState(
                          icon: Icons.layers_outlined,
                          title: '模型目录为空',
                          description: '面板需要至少一个可用账号才能拉取上游模型列表',
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: models.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        if (i == models.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              '共 ${models.length} 个模型 · 目录实时取自上游，切换账号后可能变化',
                              style: theme.textTheme.labelSmall,
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        final m = models[i];
                        final u = usage[m.bareId] ?? usage[m.id];
                        return AppCard(
                          padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      m.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  if (m.enterpriseOnly)
                                    const Pill(label: '企业专属', dense: true, color: Color(0xFFA78BFA)),
                                  if (u != null) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      Fmt.tokens(u.totalTokens),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                m.id,
                                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (m.targetId.isNotEmpty)
                                    Pill(
                                      label: m.platformLabel,
                                      dense: true,
                                      color: colors.info,
                                    ),
                                  if (m.vendor != null) Pill(label: m.vendor!, dense: true),
                                  if (m.credits != null)
                                    Pill(
                                      label: '${m.credits} 积分',
                                      dense: true,
                                      color: colors.warning,
                                    ),
                                  if (m.contextLength != null)
                                    Pill(
                                      label: '${Fmt.tokens(m.contextLength)} 上下文',
                                      dense: true,
                                      color: colors.info,
                                    ),
                                  if (m.supportsImages)
                                    Pill(label: '图像', dense: true, color: colors.chartAlt),
                                  if (m.supportsTools)
                                    Pill(label: '工具', dense: true, color: colors.chartAlt),
                                  if (m.supportsReasoning)
                                    Pill(
                                      label: m.defaultEffort == null ? '推理' : '推理 · ${m.defaultEffort}',
                                      dense: true,
                                      color: theme.colorScheme.primary,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
