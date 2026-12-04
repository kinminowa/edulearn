import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme.dart';

/// Opening screen shown before the login screen: Jose Rizal (rendered from
/// the EduLearn Blender model) rides a pencil under a "Welcome to EduLearn"
/// card. The student continues with Get Started (tap or slide) or Skip.
class AppIntro extends StatefulWidget {
  const AppIntro({super.key, required this.destination});
  final WidgetBuilder destination;
  @override
  State<AppIntro> createState() => _AppIntroState();
}

const _deep = Color(0xFF0A5E2A);
const _highlight = Color(0xFFFBE38A);
const _sun = Color(0xFFF7D44C);
const heroAsset = 'assets/images/onboarding_rizal_pencil.webp';

/// Entrance timeline length; every [_seg] below is in seconds on it.
const _introSeconds = 2.6;

class _AppIntroState extends State<AppIntro> with TickerProviderStateMixin {
  late final AnimationController intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  // Float, twinkle and button shimmer share one 3 s loop so they stay in sync.
  late final AnimationController loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  late final AnimationController ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  bool reducedMotion = false;
  bool started = false;
  bool leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (!started) {
      started = true;
      precacheImage(const AssetImage(heroAsset), context).catchError((_) {});
      play();
    }
  }

  void play() {
    if (reducedMotion) {
      intro.value = 1;
      loop.stop();
      ambient.stop();
      return;
    }
    intro.forward(from: 0);
    loop.repeat();
    ambient.repeat();
  }

  void finish() {
    if (!mounted || leaving) return;
    leaving = true;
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
    intro.dispose();
    loop.dispose();
    ambient.dispose();
    super.dispose();
  }

  /// Progress (0–1) of a step that runs from [start] to [end] seconds.
  double _seg(double start, double end, [Curve curve = Curves.linear]) {
    final t = ((intro.value * _introSeconds - start) / (end - start)).clamp(
      0.0,
      1.0,
    );
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFFC4EBAE),
      body: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: Listenable.merge([intro, loop, ambient]),
          builder: (context, _) => _scene(box.maxWidth, box.maxHeight, insets),
        ),
      ),
    );
  }

  Widget _scene(double w, double h, EdgeInsets insets) {
    final l = loop.value * 2 * math.pi;
    final a = ambient.value * 2 * math.pi;
    final wave = .5 - .5 * math.cos(l); // 0 → 1 → 0 over one loop

    // ---- layout (proportional, so it fits small and tall Android phones) ----
    const barH = 62.0;
    final barBottom = math.max(insets.bottom, 12.0) + 14;
    final barTop = h - barBottom - barH;
    final cardW = w * .80;
    final cardH = math.min(cardW * .46, h * .21);
    final cardTop = insets.top + h * .075;
    final heroTop = cardTop + cardH + h * .03;
    final heroH = math.max(
      0.0,
      math.min(barTop - h * .05 - heroTop, w * .98 / .826),
    );
    final heroW = heroH * .826;

    // ---- entrance progress ----
    final card = _seg(.2, 1.1, Curves.easeOutBack);
    final hero = _seg(.55, 1.65, const Cubic(.22, 1.25, .4, 1));
    final heroFade = _seg(.55, .95);
    final floatIn = _seg(1.4, 1.9);
    final bar = _seg(1.3, 2.0, Curves.easeOutBack);
    final speed = _seg(.7, 1.8);

    Widget doodle(double start, Widget child) {
      final t = _seg(start, start + .6, Curves.easeOutBack);
      return Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: -.35 * (1 - t),
          child: Transform.scale(scale: .4 + .6 * t, child: child),
        ),
      );
    }

    Widget star(double size, Color color, double start, double phase) {
      final twinkle = reducedMotion
          ? 1.0
          : .8 + .2 * math.cos(l + phase); // gentle pulse
      return doodle(
        start,
        Opacity(
          opacity: (.55 + .45 * twinkle).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: twinkle,
            child: CustomPaint(
              size: Size.square(size),
              painter: _StarPainter(color),
            ),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        // Background: EduLearn light-green wash with soft drifting shapes.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.4, -.6),
                radius: 1.25,
                colors: [
                  Color(0xFFE4F6D8),
                  Color(0xFFC4EBAE),
                  Color(0xFFA9DE8E),
                ],
                stops: [0, .55, 1],
              ),
            ),
          ),
        ),
        Positioned(
          right: -w * .22 - w * .03 * math.sin(a),
          top: h * .06 + h * .02 * math.sin(a),
          width: w * .7,
          height: h * .55,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0x5996D778),
              borderRadius: BorderRadius.all(Radius.elliptical(400, 460)),
            ),
          ),
        ),
        Positioned(
          left: -w * .18 + w * .03 * math.cos(a),
          top: h * .26,
          width: w * .5,
          height: h * .3,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0x38FFFFFF),
              borderRadius: BorderRadius.all(Radius.elliptical(300, 300)),
            ),
          ),
        ),

        // Educational doodles around the hero.
        Positioned(
          left: w * .01,
          top: heroTop + heroH * .06,
          width: w * .26,
          height: w * .26,
          child: doodle(
            1.5,
            CustomPaint(painter: _SunPainter(ambient.value * 2 * math.pi)),
          ),
        ),
        Positioned(
          right: w * .04,
          top: heroTop - h * .005,
          width: w * .22,
          height: w * .22,
          child: doodle(
            1.65,
            CustomPaint(painter: _BulbPainter(reducedMotion ? 1 : wave)),
          ),
        ),
        Positioned(
          right: w * .01,
          top: heroTop + heroH * .2,
          width: w * .28,
          height: w * .21,
          child: doodle(
            1.8,
            Transform.rotate(
              angle: reducedMotion ? 0 : .07 * math.sin(l),
              child: CustomPaint(painter: _BookPainter()),
            ),
          ),
        ),
        Positioned(
          left: w * .03,
          top: heroTop + heroH * .38,
          width: w * .26,
          height: w * .16,
          child: doodle(1.9, CustomPaint(painter: _SwooshPainter())),
        ),
        Positioned(
          right: w * .2,
          top: heroTop + heroH * .5,
          child: star(w * .055, Colors.white, 2.0, 0),
        ),
        Positioned(
          right: w * .06,
          top: heroTop + heroH * .78,
          child: star(w * .055, Colors.white, 2.1, 2),
        ),
        Positioned(
          left: w * .13,
          top: heroTop + heroH * .02,
          child: star(w * .04, _sun, 2.2, 4),
        ),

        // Title card.
        Positioned(
          left: w * .1,
          top: cardTop,
          width: cardW,
          height: cardH,
          child: Opacity(
            opacity: _seg(.2, .65),
            child: Transform.translate(
              offset: Offset(0, -h * .06 * (1 - card)),
              child: Transform.rotate(
                angle: (-16 + 9 * card) * math.pi / 180,
                child: Transform.scale(
                  scale: .6 + .4 * card,
                  child: _titleCard(cardW, cardH),
                ),
              ),
            ),
          ),
        ),

        // Hero: flies in along the pencil's direction, then floats.
        Positioned(
          left: (w - w * .5) / 2,
          width: w * .5,
          top: heroTop + heroH + h * .004 - h * .015,
          height: h * .03,
          child: Opacity(
            opacity: _seg(1.2, 1.8) * (1 - .35 * wave * floatIn),
            child: Transform.scale(
              scaleX: 1 - .2 * wave * floatIn,
              child: CustomPaint(painter: _ShadowPainter()),
            ),
          ),
        ),
        Positioned(
          left: (w - heroW) / 2,
          top: heroTop,
          width: heroW,
          height: heroH,
          child: Opacity(
            opacity: heroFade,
            child: Transform.translate(
              offset: Offset(
                -w * .7 * (1 - hero),
                heroH * .5 * (1 - hero) - h * .016 * wave * floatIn,
              ),
              child: Transform.rotate(
                angle:
                    (-14 * (1 - hero) - 2.2 * wave * floatIn) * math.pi / 180,
                child: Transform.scale(
                  scale: .7 + .3 * hero,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: -heroW * .02 - w * .06 * speed,
                        top: heroH * .66,
                        width: w * .24,
                        height: heroH * .2,
                        child: Opacity(
                          opacity: math.sin(speed * math.pi).clamp(0.0, 1.0),
                          child: CustomPaint(painter: _SpeedPainter()),
                        ),
                      ),
                      Positioned.fill(
                        child: Semantics(
                          image: true,
                          label: 'Jose Rizal riding a giant pencil',
                          child: Image.asset(
                            heroAsset,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (context, error, stack) => const Icon(
                              Icons.school_rounded,
                              size: 120,
                              color: forest,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Clouds along the bottom.
        Positioned(
          left: -w * .14 + w * .03 * math.sin(a),
          bottom: -h * .06 - h * .06 * (1 - _seg(.1, 1.1, Curves.easeOut)),
          width: w * .6,
          height: h * .18,
          child: CustomPaint(painter: _CloudPainter()),
        ),
        Positioned(
          right: -w * .16 - w * .03 * math.sin(a),
          bottom: -h * .08 - h * .06 * (1 - _seg(.25, 1.25, Curves.easeOut)),
          width: w * .6,
          height: h * .18,
          child: CustomPaint(painter: _CloudPainter()),
        ),

        // Skip (top right).
        Positioned(
          top: insets.top + 8,
          right: 12,
          child: Opacity(
            opacity: _seg(1.0, 1.4),
            child: _Pressable(
              onTap: finish,
              semantics: 'Skip intro',
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'Skip',
                  style: TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: forest,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Bottom navigation: replay (back) + Get Started slider.
        Positioned(
          left: 20,
          right: 20,
          top: barTop,
          height: barH,
          child: Opacity(
            opacity: bar.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, (barH + barBottom) * (1 - bar)),
              child: Row(
                children: [
                  _Pressable(
                    onTap: play,
                    semantics: 'Replay intro',
                    child: Container(
                      width: barH,
                      height: barH,
                      decoration: BoxDecoration(
                        color: _deep,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33193C29),
                            blurRadius: 12,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GetStartedBar(
                      height: barH,
                      shimmer: reducedMotion ? null : loop.value,
                      onStart: finish,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _titleCard(double cw, double ch) {
    final dot = cw * .058;
    final wipe = _seg(1.05, 1.55, Curves.easeInOut);
    Widget corner(double x, double y, double start) {
      final t = _seg(start, start + .35, Curves.easeOutBack);
      return Positioned(
        left: x - dot / 2,
        top: y - dot / 2,
        width: dot,
        height: dot,
        child: Transform.scale(
          scale: t,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 4)],
            ),
          ),
        ),
      );
    }

    Widget tick(double left, double top, double len, double deg, double start) {
      final t = _seg(start, start + .3, Curves.easeOutBack);
      return Positioned(
        left: left,
        top: top,
        width: cw * .03,
        height: len,
        child: Transform.rotate(
          angle: deg * math.pi / 180,
          alignment: Alignment.bottomCenter,
          child: Transform.scale(
            scaleY: t,
            alignment: Alignment.bottomCenter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _sun,
                borderRadius: BorderRadius.circular(cw),
              ),
            ),
          ),
        ),
      );
    }

    Widget rise(double start, Widget child) {
      final t = _seg(start, start + .5, Curves.easeOut);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, ch * .08 * (1 - t)),
          child: child,
        ),
      );
    }

    final small = cw * .15;
    final big = cw * .19;
    return Semantics(
      header: true,
      label: 'Welcome to EduLearn',
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          tick(-cw * .07, -ch * .3, ch * .2, -38, 1.15),
          tick(-cw * .015, -ch * .38, ch * .26, -10, 1.25),
          tick(cw * .04, -ch * .3, ch * .15, 20, 1.35),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .3),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .95),
                  width: 2.5,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x140A5E2A),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: cw * .05,
                vertical: ch * .08,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    rise(
                      .55,
                      Text(
                        'Welcome to',
                        style: TextStyle(
                          fontFamily: 'Baloo',
                          fontSize: small,
                          height: 1.05,
                          color: _deep,
                        ),
                      ),
                    ),
                    rise(
                      .75,
                      Stack(
                        children: [
                          Positioned.fill(
                            top: big * .16,
                            bottom: big * .06,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: wipe,
                                heightFactor: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: _highlight,
                                    borderRadius: BorderRadius.circular(
                                      big * .18,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: big * .22,
                            ),
                            child: Text(
                              'EduLearn',
                              style: TextStyle(
                                fontFamily: 'Baloo',
                                fontSize: big,
                                height: 1.12,
                                color: _deep,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          corner(0, 0, .7),
          corner(cw, 0, .8),
          corner(cw, ch, .9),
          corner(0, ch, 1.0),
        ],
      ),
    );
  }
}

/// Shrinks slightly while pressed, then springs back.
class _Pressable extends StatefulWidget {
  const _Pressable({
    required this.onTap,
    required this.child,
    required this.semantics,
  });
  final VoidCallback onTap;
  final Widget child;
  final String semantics;
  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.semantics,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => down = true),
      onTapCancel: () => setState(() => down = false),
      onTapUp: (_) => setState(() => down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: down ? .9 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutBack,
        child: widget.child,
      ),
    ),
  );
}

/// "Get Started" pill: tap it, or slide the book knob to the right.
class _GetStartedBar extends StatefulWidget {
  const _GetStartedBar({
    required this.height,
    required this.shimmer,
    required this.onStart,
  });
  final double height;
  final double? shimmer;
  final VoidCallback onStart;
  @override
  State<_GetStartedBar> createState() => _GetStartedBarState();
}

class _GetStartedBarState extends State<_GetStartedBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController knob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool pressed = false;
  bool done = false;

  Future<void> complete() async {
    if (done) return;
    done = true;
    await knob.animateTo(1, curve: Curves.easeOutCubic);
    widget.onStart();
  }

  @override
  void dispose() {
    knob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final pad = 6.0;
    final k = h - pad * 2;
    return LayoutBuilder(
      builder: (context, box) {
        final travel = math.max(1.0, box.maxWidth - k - pad * 2);
        return Semantics(
          button: true,
          label: 'Get Started',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => pressed = true),
            onTapCancel: () => setState(() => pressed = false),
            onTapUp: (_) => setState(() => pressed = false),
            onTap: complete,
            onHorizontalDragUpdate: done
                ? null
                : (d) => knob.value = (knob.value + d.delta.dx / travel).clamp(
                    0.0,
                    1.0,
                  ),
            onHorizontalDragEnd: done
                ? null
                : (_) => knob.value > .55
                      ? complete()
                      : knob.animateTo(0, curve: Curves.easeOutBack),
            child: AnimatedScale(
              scale: pressed ? .96 : 1,
              duration: const Duration(milliseconds: 120),
              child: AnimatedBuilder(
                animation: knob,
                builder: (context, _) => Container(
                  height: h,
                  decoration: BoxDecoration(
                    color: _deep,
                    borderRadius: BorderRadius.circular(h / 2),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33193C29),
                        blurRadius: 12,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // Filled trail behind the knob while sliding.
                      Positioned(
                        left: pad,
                        top: pad,
                        bottom: pad,
                        width: k + travel * knob.value,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: forest,
                            borderRadius: BorderRadius.circular(k / 2),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        left: k + pad * 2 + 4,
                        child: Row(
                          children: [
                            Expanded(
                              child: Opacity(
                                opacity: 1 - knob.value,
                                child: const Text(
                                  'Get Started',
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontFamily: 'Montserrat',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            for (var i = 0; i < 3; i++)
                              Opacity(
                                opacity: _chevron(i) * (1 - knob.value),
                                child: const Padding(
                                  padding: EdgeInsets.only(left: 0),
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 12),
                          ],
                        ),
                      ),
                      Positioned(
                        left: pad + travel * knob.value,
                        top: pad,
                        width: k,
                        height: k,
                        child: Container(
                          decoration: BoxDecoration(
                            color: mint,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: const Icon(
                            Icons.menu_book_rounded,
                            color: forest,
                            size: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Chevrons light up left-to-right like an arrow trail.
  double _chevron(int i) {
    final s = widget.shimmer;
    if (s == null) return .55 + .15 * i;
    final v = math.sin((s * 2 - i * .22) * 2 * math.pi);
    return (.3 + .7 * math.max(0.0, v)).clamp(0.0, 1.0);
  }
}

// ---------------------------------------------------------------- doodles --

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Path _starPath(double cx, double cy, double r) {
  // Same 5-point star as a 24-unit icon, centred on (cx, cy).
  const pts = [
    [12.0, 1.0],
    [15.2, 7.8],
    [22.5, 8.8],
    [17.2, 13.8],
    [18.5, 21.0],
    [12.0, 17.6],
    [5.5, 21.0],
    [6.8, 13.8],
    [1.5, 8.8],
    [8.8, 7.8],
  ];
  final s = r / 11;
  final p = Path();
  for (var i = 0; i < pts.length; i++) {
    final x = cx + (pts[i][0] - 12) * s, y = cy + (pts[i][1] - 11.5) * s;
    i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
  }
  return p..close();
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _starPath(size.width / 2, size.height / 2, size.width / 2),
    Paint()..color = color,
  );
  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

/// Philippine-flag style sun with three stars; rays turn slowly.
class _SunPainter extends CustomPainter {
  _SunPainter(this.turn);
  final double turn;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final fill = Paint()..color = _sun;
    canvas.save();
    canvas.translate(50, 50);
    canvas.rotate(turn);
    final ray = _stroke(_sun, 5);
    for (var i = 0; i < 8; i++) {
      canvas.drawLine(const Offset(0, -38), const Offset(0, -24), ray);
      canvas.rotate(math.pi / 4);
    }
    canvas.restore();
    canvas.drawCircle(const Offset(50, 50), 16, fill);
    for (final s in const [Offset(14, 12), Offset(88, 8), Offset(10, 88)]) {
      canvas.drawPath(_starPath(s.dx, s.dy, 8), fill);
    }
  }

  @override
  bool shouldRepaint(_SunPainter old) => old.turn != turn;
}

/// Idea lightbulb; [glow] pulses the yellow rays.
class _BulbPainter extends CustomPainter {
  _BulbPainter(this.glow);
  final double glow;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final line = _stroke(Colors.white, 3.2);
    final rays = _stroke(_sun.withValues(alpha: .35 + .65 * glow), 4);
    for (final r in const [
      [50.0, 2.0, 50.0, 12.0],
      [16.0, 16.0, 23.0, 23.0],
      [84.0, 16.0, 77.0, 23.0],
      [4.0, 45.0, 13.0, 45.0],
      [96.0, 45.0, 87.0, 45.0],
    ]) {
      canvas.drawLine(Offset(r[0], r[1]), Offset(r[2], r[3]), rays);
    }
    final bulb = Path()
      ..moveTo(50, 20)
      ..relativeCubicTo(-14, 0, -24, 10, -24, 23)
      ..relativeCubicTo(0, 9, 5, 14, 9, 19)
      ..relativeCubicTo(3, 3, 4, 7, 4, 11)
      ..relativeLineTo(22, 0)
      ..relativeCubicTo(0, -4, 1, -8, 4, -11)
      ..relativeCubicTo(4, -5, 9, -10, 9, -19)
      ..relativeCubicTo(0, -13, -10, -23, -24, -23)
      ..close();
    canvas.drawPath(bulb, line);
    canvas.drawPath(
      Path()
        ..moveTo(42, 62)
        ..relativeCubicTo(0, -8, 3, -14, 8, -18)
        ..relativeCubicTo(5, 4, 8, 10, 8, 18)
        ..moveTo(46, 44)
        ..relativeCubicTo(2, -3, 6, -3, 8, 0),
      line,
    );
    canvas.drawLine(const Offset(40, 79), const Offset(60, 79), line);
    canvas.drawLine(const Offset(42, 86), const Offset(58, 86), line);
    canvas.drawLine(const Offset(46, 93), const Offset(54, 93), line);
  }

  @override
  bool shouldRepaint(_BulbPainter old) => old.glow != glow;
}

/// Open book outline.
class _BookPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    final line = _stroke(Colors.white, 3.2);
    canvas.drawPath(
      Path()
        ..moveTo(60, 22)
        ..relativeCubicTo(-12, -8, -30, -10, -48, -7)
        ..relativeLineTo(0, 58)
        ..relativeCubicTo(18, -3, 36, -1, 48, 7)
        ..relativeCubicTo(12, -8, 30, -10, 48, -7)
        ..lineTo(108, 15)
        ..relativeCubicTo(-18, -3, -36, -1, -48, 7)
        ..close()
        ..moveTo(60, 22)
        ..lineTo(60, 80),
      line,
    );
    final pages = Path();
    for (final y in const [30.0, 42.0, 54.0]) {
      pages
        ..moveTo(22, y)
        ..relativeCubicTo(10, -1, 20, 0, 28, 4)
        ..moveTo(70, y + 4)
        ..relativeCubicTo(8, -4, 18, -5, 28, -4);
    }
    canvas.drawPath(pages, line);
  }

  @override
  bool shouldRepaint(_BookPainter old) => false;
}

class _SwooshPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final line = _stroke(Colors.white.withValues(alpha: .85), 3.2);
    canvas.drawPath(
      Path()
        ..moveTo(95, 6)
        ..cubicTo(55, 2, 12, 18, 6, 40)
        ..relativeCubicTo(-3, 12, 12, 18, 30, 14)
        ..moveTo(90, 20)
        ..cubicTo(60, 18, 30, 28, 26, 40),
      line,
    );
  }

  @override
  bool shouldRepaint(_SwooshPainter old) => false;
}

/// White motion lines trailing the pencil during the fly-in.
class _SpeedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = _stroke(Colors.white.withValues(alpha: .85), size.height * .09);
    for (final r in const [
      [.1, .3],
      [.45, 0.0],
      [.8, .45],
    ]) {
      final y = size.height * r[0];
      canvas.drawLine(Offset(size.width * r[1], y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_SpeedPainter old) => false;
}

/// Soft oval ground shadow under the floating pencil.
class _ShadowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawOval(
    Offset.zero & size,
    Paint()
      ..color = const Color(0x45286E32)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * .35),
  );

  @override
  bool shouldRepaint(_ShadowPainter old) => false;
}

class _CloudPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: .75);
    for (final c in const [
      [.0, .4, .45, .7],
      [.22, .05, .45, .9],
      [.5, .3, .45, .75],
    ]) {
      canvas.drawOval(
        Rect.fromLTWH(
          size.width * c[0],
          size.height * c[1],
          size.width * c[2],
          size.height * c[3],
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CloudPainter old) => false;
}
