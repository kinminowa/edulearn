import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import 'activity.dart';

// Bottom-to-top trail follows the supplied reference. Week two is reserved.
const trailPoints = [
  Offset(.46, .88),
  Offset(.84, .875),
  Offset(.71, .73),
  Offset(.43, .64),
  Offset(.30, .51),
  Offset(.58, .475),
  Offset(.84, .405),
  Offset(.74, .285),
  Offset(.43, .20),
  Offset(.33, .075),
];

class QuestMap extends StatelessWidget {
  const QuestMap({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      backgroundColor: const Color(0xFFA5CE96),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final height = viewport.maxHeight < 720
                ? 720.0
                : viewport.maxHeight;
            return SingleChildScrollView(
              child: SizedBox(
                height: height,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth;
                    final radius = width * .085;
                    final marker = store.completed.isEmpty
                        ? const Offset(.18, .89)
                        : trailPoints[(store.nextLevel - 1).clamp(0, 4)];
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Image.asset(
                            'assets/images/forest_map.png',
                            fit: BoxFit.fill,
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(painter: TrailPainter()),
                        ),
                        Positioned(
                          left: 12,
                          top: 10,
                          child: IconButton.filled(
                            tooltip: 'Back to Quest dashboard',
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFF438653),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back),
                          ),
                        ),
                        for (int i = 0; i < trailPoints.length; i++)
                          Positioned(
                            left: width * trailPoints[i].dx - radius,
                            top: height * trailPoints[i].dy - radius,
                            child: Semantics(
                              label:
                                  'Quest ${i + 1}, ${i >= 5
                                      ? "coming soon"
                                      : i + 1 > store.nextLevel
                                      ? "locked"
                                      : "available"}',
                              child: SizedBox(
                                width: radius * 2,
                                height: radius * 2,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x66514A20),
                                        offset: Offset(1, 4),
                                        blurRadius: 1,
                                      ),
                                    ],
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: i + 1 > store.nextLevel
                                          ? [
                                              const Color(0xFF758763),
                                              const Color(0xFF536B4D),
                                            ]
                                          : [
                                              const Color(0xFF9BCC68),
                                              const Color(0xFF5F9D45),
                                            ],
                                    ),
                                  ),
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      shape: const CircleBorder(),
                                      side: const BorderSide(
                                        color: Color(0xFFD7B653),
                                        width: 3,
                                      ),
                                    ),
                                    onPressed: () =>
                                        i >= 5 || i + 1 > store.nextLevel
                                        ? ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                i >= 5
                                                    ? 'More quests are coming soon.'
                                                    : 'Complete the previous quest to unlock this stage.',
                                              ),
                                            ),
                                          )
                                        : Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => ActivityScreen(
                                                store: store,
                                                level: i + 1,
                                              ),
                                            ),
                                          ),
                                    child: i + 1 > store.nextLevel
                                        ? const Icon(
                                            Icons.lock_outline_rounded,
                                            color: Color(0xFF233C24),
                                            size: 24,
                                          )
                                        : store.completed.contains(i + 1)
                                        ? const Icon(
                                            Icons.check_rounded,
                                            color: Colors.white,
                                          )
                                        : Text(
                                            [
                                              'MON',
                                              'TUE',
                                              'WED',
                                              'THURS',
                                              'FRIDAY',
                                            ][i % 5],
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          left: width * .30 - 22,
                          top: height * .51 - radius - 36,
                          child: const Icon(
                            Icons.workspace_premium,
                            size: 44,
                            color: Color(0xFFFFD835),
                          ),
                        ),
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 600),
                          left: width * marker.dx - 35,
                          top: height * marker.dy - 110,
                          child: IgnorePointer(
                            child: Image.asset(
                              store.character.markerAsset,
                              width: 70,
                              height: 108,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        Positioned(
                          left: width * .18 - 24,
                          top: height * .945,
                          child: const Text(
                            'START',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                              shadows: [Shadow(color: forest, blurRadius: 3)],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class TrailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(size.width * .18, size.height * .95);
    var previous = Offset(size.width * .18, size.height * .95);
    for (final p in trailPoints) {
      final target = Offset(p.dx * size.width, p.dy * size.height);
      final dy = (target.dy - previous.dy) * .5;
      path.cubicTo(
        previous.dx,
        previous.dy + dy,
        target.dx,
        target.dy - dy,
        target.dx,
        target.dy,
      );
      previous = target;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFD1A626)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFE56B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant TrailPainter oldDelegate) => false;
}
