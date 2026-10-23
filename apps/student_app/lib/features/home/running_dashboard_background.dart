import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Plays the authored Blender camera as a single, silent looping scene.
class RunningDashboardBackground extends StatefulWidget {
  const RunningDashboardBackground({super.key});
  @override
  State<RunningDashboardBackground> createState() =>
      _RunningDashboardBackgroundState();
}

class _RunningDashboardBackgroundState extends State<RunningDashboardBackground>
    with WidgetsBindingObserver {
  VideoPlayerController? controller;
  bool initialized = false,
      active = true,
      currentRoute = true,
      reducedMotion = false;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initialize();
  }

  Future<void> initialize() async {
    final video = VideoPlayerController.asset(
      'assets/videos/dashboard_running.mp4',
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    controller = video;
    video.addListener(checkError);
    try {
      await video.initialize();
      if (!mounted) return;
      await video.setVolume(0);
      await video.setLooping(true);
      if (!mounted) return;
      setState(() => initialized = true);
      syncPlayback();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void checkError() {
    if (mounted && controller!.value.hasError && !failed) {
      setState(() => failed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    currentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    syncPlayback();
  }

  Future<void> syncPlayback() async {
    if (!initialized || failed) return;
    try {
      if (active && currentRoute && !reducedMotion) {
        await controller!.play();
      } else {
        await controller!.pause();
      }
    } catch (_) {
      if (mounted && !failed) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller?.removeListener(checkError);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/images/dashboard_running_poster.png',
          fit: BoxFit.cover,
        ),
        if (initialized && !failed && !reducedMotion)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: controller!.value.size.width,
                height: controller!.value.size.height,
                child: VideoPlayer(controller!),
              ),
            ),
          ),
      ],
    ),
  );
}
