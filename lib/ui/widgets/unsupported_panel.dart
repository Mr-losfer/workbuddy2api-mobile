import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../widgets/common.dart';

/// 当前站点模式的小标签，仅 manager 或多模式共存时展示。
class ModeBadge extends StatelessWidget {
  const ModeBadge({super.key, required this.mode, this.dense = true});

  final SiteMode mode;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 9, vertical: dense ? 2 : 4),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        mode.value,
        style: TextStyle(
          fontSize: dense ? 9 : 11,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
      ),
    );
  }
}

/// 不支持能力的统一降级视图：点明模式与原因，并提供前往可用页面的按钮。
class UnsupportedPanel extends StatelessWidget {
  const UnsupportedPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
    this.mode = SiteMode.manager,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;
  final SiteMode mode;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ModeBadge(mode: mode, dense: false),
          const SizedBox(height: 8),
          EmptyState(
            icon: icon,
            title: title,
            description: '当前模式：${mode.value}\n'
                '不支持的原因是上游未提供对应接口。$description',
            action: action,
          ),
        ],
      ),
    );
  }
}
