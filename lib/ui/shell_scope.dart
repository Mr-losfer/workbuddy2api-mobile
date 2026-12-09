import 'package:flutter/material.dart';

/// 让页面内部能切换底部导航（例如首页卡片「查看全部」跳到用量页）。
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.index,
    required this.openTab,
    required super.child,
  });

  final int index;
  final ValueChanged<int> openTab;

  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  static void go(BuildContext context, int index) => maybeOf(context)?.openTab(index);

  @override
  bool updateShouldNotify(ShellScope oldWidget) => oldWidget.index != index;
}
