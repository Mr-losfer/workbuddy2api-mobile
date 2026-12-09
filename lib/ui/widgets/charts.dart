import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../theme/app_theme.dart';

/// 用量趋势折线：面积渐变 + 触摸提示，X 轴按时间桶标注。
class UsageTrendChart extends StatelessWidget {
  const UsageTrendChart({
    super.key,
    required this.points,
    this.height = 168,
    this.showRequests = false,
  });

  final List<UsagePoint> points;
  final double height;
  final bool showRequests;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);

    if (points.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text('这个区间还没有用量', style: theme.textTheme.bodySmall),
        ),
      );
    }

    final spots = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      spots.add(FlSpot(i.toDouble(), points[i].totalTokens.toDouble()));
    }
    var maxY = spots.map((s) => s.y).reduce(math.max);
    if (maxY <= 0) maxY = 1000;
    maxY = maxY * 1.18;

    // 让刻度正好落在首尾之间：4 等分，末位刻度贴住右边界，避免出现
    // 「20:00 22:00」这类挤在一起的重叠标签。
    final interval = points.length > 1 ? (points.length - 1) / 4 : 1.0;
    final yInterval = _niceInterval(maxY / 3);

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (points.length - 1).toDouble(),
          minY: 0,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: yInterval,
            getDrawingHorizontalLine: (v) => FlLine(color: colors.grid, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 42,
                interval: yInterval,
                getTitlesWidget: (value, meta) {
                  if (value <= 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      Fmt.tokens(value),
                      style: TextStyle(
                        fontSize: 9.5,
                        color: theme.textTheme.bodySmall?.color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      textAlign: TextAlign.right,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: interval,
                getTitlesWidget: (value, meta) {
                  final i = value.round();
                  if (i < 0 || i >= points.length) return const SizedBox.shrink();
                  final t = points[i].time;
                  final label = t == null
                      ? points[i].t
                      : (points.length > 26
                          ? '${t.month}/${t.day}'
                          : '${t.hour.toString().padLeft(2, '0')}:00');
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(label,
                        style: TextStyle(fontSize: 9.5, color: theme.textTheme.bodySmall?.color)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            enabled: true,
            handleBuiltInTouches: true,
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => const Color(0xFF111826),
              tooltipRoundedRadius: 10,
              tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              getTooltipItems: (touched) => touched.map((spot) {
                final p = points[spot.x.round().clamp(0, points.length - 1)];
                return LineTooltipItem(
                  '${Fmt.tokens(p.totalTokens)} tokens\n${Fmt.count(p.requests)} 次请求',
                  const TextStyle(fontSize: 11, color: Colors.white, height: 1.4, fontWeight: FontWeight.w600),
                );
              }).toList(),
            ),
            getTouchedSpotIndicator: (bar, indexes) => indexes
                .map((_) => TouchedSpotIndicatorData(
                      FlLine(
                          color: theme.colorScheme.primary.withOpacity(0.6),
                          strokeWidth: 1,
                          dashArray: [3, 3]),
                      FlDotData(
                        getDotPainter: (spot, pct, bar, i) => FlDotCirclePainter(
                          radius: 4,
                          color: Colors.white,
                          strokeWidth: 2.5,
                          strokeColor: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ))
                .toList(),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.28,
              preventCurveOverShooting: true,
              barWidth: 2.2,
              isStrokeCapRound: true,
              color: theme.colorScheme.primary,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.colorScheme.primary.withOpacity(0.28),
                    theme.colorScheme.primary.withOpacity(0.02),
                  ],
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  static double _niceInterval(double raw) {
    if (raw <= 0) return 1;
    final exp = (math.log(raw) / math.ln10).floor();
    final base = math.pow(10, exp).toDouble();
    final n = raw / base;
    final step = n <= 1 ? 1.0 : n <= 2 ? 2.0 : n <= 5 ? 5.0 : 10.0;
    return step * base;
  }
}

/// 卡片里的小型趋势线（无坐标轴）
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.height = 40,
    this.color,
  });

  final List<double> values;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(values, c)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = values.reduce(math.max);
    final minV = values.reduce(math.min);
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    final path = Path();
    final fill = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - ((values[i] - minV) / span) * size.height * 0.82 - 2;
      if (i == 0) {
        path.moveTo(x, y);
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height);
    fill.close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.22), color.withOpacity(0.0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.values != values || old.color != color;
}

/// 账号健康分布条
class HealthBar extends StatelessWidget {
  const HealthBar({super.key, required this.healthy, required this.cooling, required this.disabled, required this.paused});

  final int healthy;
  final int cooling;
  final int disabled;
  final int paused;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final total = math.max(1, healthy + cooling + disabled + paused);
    final segments = <Widget>[
      _seg(healthy, colors.success, total),
      _seg(cooling, colors.warning, total),
      _seg(paused, colors.info, total),
      _seg(disabled, colors.danger, total),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(children: segments),
      ),
    );
  }

  Widget _seg(int value, Color color, int total) {
    if (value <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: value,
      child: Container(color: color),
    );
  }
}
