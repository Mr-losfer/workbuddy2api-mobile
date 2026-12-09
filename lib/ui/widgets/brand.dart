import 'package:flutter/material.dart';

/// 应用标志：渐变圆角方块 + 三根上升的柱与一个数据点，表达「面板 / 统计」。
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6FA8FF), Color(0xFF2DD4BF)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F8CFF).withOpacity(0.35),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;
    final barW = w * 0.085;
    final baseY = h * 0.74;
    final heights = [0.20, 0.32, 0.44];

    for (var i = 0; i < 3; i++) {
      final left = w * (0.24 + i * 0.17);
      final rect = RRect.fromLTRBR(
        left,
        baseY - h * heights[i],
        left + barW,
        baseY,
        Radius.circular(barW),
      );
      canvas.drawRRect(rect, paint);
    }

    // 数据点
    canvas.drawCircle(Offset(w * 0.70, h * 0.30), w * 0.055, paint..color = Colors.white.withOpacity(0.92));
    // 上升折线
    final line = Path()
      ..moveTo(w * 0.30, h * 0.44)
      ..quadraticBezierTo(w * 0.48, h * 0.36, w * 0.70, h * 0.24);
    canvas.drawPath(
      line,
      Paint()
        ..color = Colors.white.withOpacity(0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
