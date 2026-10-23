import 'package:flutter/material.dart';

/// Playback animation, not phoneme lip-sync. Honors reduced-motion settings.
class GabayCompanion extends StatefulWidget {
  const GabayCompanion({super.key, required this.speaking});
  final bool speaking;
  @override
  State<GabayCompanion> createState() => _GabayCompanionState();
}

class _GabayCompanionState extends State<GabayCompanion>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  void sync() {
    if (widget.speaking && !MediaQuery.disableAnimationsOf(context)) {
      if (!controller.isAnimating) controller.repeat(reverse: true);
    } else {
      controller.stop();
      controller.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(covariant GabayCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.speaking ? 'Gabay is speaking' : 'Gabay is ready',
    image: true,
    child: AnimatedBuilder(
      animation: controller,
      builder: (_, _) => Transform.translate(
        offset: Offset(0, -controller.value * 3),
        child: CustomPaint(
          size: const Size(66, 74),
          painter: _CompanionPainter(controller.value, widget.speaking),
        ),
      ),
    ),
  );
}

class _CompanionPainter extends CustomPainter {
  _CompanionPainter(this.open, this.speaking);
  final double open;
  final bool speaking;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 5, 60, 60),
        const Radius.circular(24),
      ),
      p..color = const Color(0xFFFFD454),
    );
    canvas.drawOval(
      const Rect.fromLTWH(13, 19, 40, 35),
      p..color = const Color(0xFFFFF1D8),
    );
    p.color = const Color(0xFF194D37);
    canvas.drawCircle(const Offset(25, 32), 2.4, p);
    canvas.drawCircle(const Offset(42, 32), 2.4, p);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(33, 43),
        width: speaking ? 10 : 12,
        height: speaking ? 3 + open * 10 : 3,
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10, 59, 46, 11),
        const Radius.circular(5),
      ),
      p..color = Colors.white,
    );
    canvas.drawLine(
      const Offset(33, 60),
      const Offset(33, 69),
      p
        ..color = const Color(0xFF194D37)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CompanionPainter old) =>
      old.open != open || old.speaking != speaking;
}
