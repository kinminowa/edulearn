import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../core/theme.dart';

class AppIntro extends StatefulWidget {
  const AppIntro({super.key, required this.destination});
  final WidgetBuilder destination;
  @override
  State<AppIntro> createState() => _AppIntroState();
}

class _AppIntroState extends State<AppIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController animation =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3800),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) finish();
      });
  Timer? deadline;
  bool reducedMotion = false;
  bool started = false;
  bool leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    // Asset loading or animation errors must never block access to the app.
    deadline = Timer(
      Duration(milliseconds: reducedMotion ? 650 : 6000),
      finish,
    );
    if (reducedMotion) animation.value = .4;
  }

  void finish() {
    if (!mounted || leaving) return;
    leaving = true;
    deadline?.cancel();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, _) => widget.destination(context),
        transitionDuration: Duration(milliseconds: reducedMotion ? 0 : 450),
        transitionsBuilder: (context, progress, _, child) =>
            FadeTransition(opacity: progress, child: child),
      ),
    );
  }

  @override
  void dispose() {
    deadline?.cancel();
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 36,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: 'Children enjoying learning together',
                        image: true,
                        child: SizedBox(
                          width: 340,
                          height: (box.maxHeight * .43).clamp(150.0, 320.0),
                          child: Lottie.asset(
                            'assets/animations/students-green.json',
                            controller: animation,
                            frameRate: const FrameRate(30),
                            fit: BoxFit.contain,
                            onLoaded: (_) {
                              if (!reducedMotion && mounted && !leaving) {
                                animation.forward();
                              }
                            },
                            errorBuilder: (context, error, stack) => const Icon(
                              Icons.school_rounded,
                              size: 120,
                              color: forest,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'EduLearn',
                        style: TextStyle(
                          fontFamily: 'Baloo',
                          fontSize: 52,
                          color: forest,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Learn. Play. Grow!',
                        style: TextStyle(
                          fontFamily: 'Montserrat',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Your adventure starts here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Montserrat',
                          fontSize: 12,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Image.asset(
                        'assets/images/pcc_logo.png',
                        width: 54,
                        height: 54,
                        semanticLabel: 'School logo',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: TextButton(
                onPressed: finish,
                child: const Text(
                  'Skip',
                  style: TextStyle(fontFamily: 'Montserrat', color: forest),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
