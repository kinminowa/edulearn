import 'package:flutter/widgets.dart';

/// Builds [child] only while no full-screen page covers the enclosing route.
///
/// Use it to release heavy content (3D WebViews, video decoders) while another
/// page sits on top. Unlike `ModalRoute.isCurrent`, dialogs and bottom sheets
/// do not count: they leave this route visible behind their barrier. A page
/// pushed on top drives this route's secondary animation, so the child goes
/// away once that page has finished covering the screen and returns as soon
/// as it starts to leave.
class BuiltWhileUncovered extends StatefulWidget {
  const BuiltWhileUncovered({super.key, required this.child});

  final Widget child;

  @override
  State<BuiltWhileUncovered> createState() => _BuiltWhileUncoveredState();
}

class _BuiltWhileUncoveredState extends State<BuiltWhileUncovered> {
  Animation<double>? _secondary;
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final secondary = ModalRoute.of(context)?.secondaryAnimation;
    if (secondary == _secondary) return;
    _secondary?.removeStatusListener(_onStatus);
    _secondary = secondary?..addStatusListener(_onStatus);
    _covered = secondary?.status == AnimationStatus.completed;
  }

  void _onStatus(AnimationStatus status) {
    final covered = status == AnimationStatus.completed;
    if (covered != _covered) setState(() => _covered = covered);
  }

  @override
  void dispose() {
    _secondary?.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _covered ? const SizedBox.expand() : widget.child;
}
