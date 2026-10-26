import 'package:flutter/material.dart';
import '../../core/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class CompanionView extends StatelessWidget {
  const CompanionView({
    super.key,
    required this.character,
    this.celebrating = false,
    this.showPlatform = false,
    this.homePresentation = false,
    this.onTap,
  });
  final bool celebrating;
  final bool showPlatform;
  final bool homePresentation;
  final VoidCallback? onTap;
  final LearningCharacter character;
  static const _homeTapJs = """

          const companion = document.querySelector('model-viewer');

          let down;

          companion.addEventListener('pointerdown', e => down = [e.clientX, e.clientY]);

          companion.addEventListener('pointerup', e => {

            if (down && Math.hypot(e.clientX - down[0], e.clientY - down[1]) < 8) {

              window.CompanionTap?.postMessage('hello');

            }

            down = null;

          });

        """;
  @override
  Widget build(BuildContext context) => ModelViewer(
    key: ValueKey('${character.id}-$celebrating-$showPlatform'),
    src: kIsWeb
        ? 'assets/${showPlatform ? character.homeModelAsset : character.modelAsset}'
        : (showPlatform ? character.homeModelAsset : character.modelAsset),
    alt: '${character.name}, 3D learning companion. Drag to rotate.',
    ar: false,
    cameraControls: true,
    disableZoom: true,
    disablePan: homePresentation ? true : null,
    minCameraOrbit: homePresentation ? '-45deg 72deg 105%' : null,
    maxCameraOrbit: homePresentation ? '45deg 72deg 105%' : null,
    autoPlay: !MediaQuery.of(context).disableAnimations,
    animationName: celebrating ? 'Greeting' : 'Idle',
    interactionPrompt: InteractionPrompt.none,
    cameraOrbit: homePresentation
        ? '0deg 72deg 105%'
        : showPlatform
        ? '0deg 72deg 85%'
        : '0deg 80deg 105%',
    fieldOfView: '32deg',
    shadowIntensity: 1,
    backgroundColor: Colors.transparent,
    loading: Loading.eager,
    exposure: 1,
    javascriptChannels: onTap == null
        ? null
        : {
            JavascriptChannel(
              'CompanionTap',
              onMessageReceived: (_) => onTap?.call(),
            ),
          },
    relatedJs:
        "document.querySelector('model-viewer').setAttribute('tone-mapping', 'neutral');${homePresentation ? _homeTapJs : ''}",
    relatedCss: 'model-viewer { --progress-bar-height: 0px; }',
  );
}

/// All four companions share one renderer and a staggered joint-animation clip.
class DashboardLineupView extends StatelessWidget {
  const DashboardLineupView({super.key});
  @override
  Widget build(BuildContext context) => ModelViewer(
    src: kIsWeb
        ? 'assets/assets/models/dashboard_updated_lineup_v1.glb'
        : 'assets/models/dashboard_updated_lineup_v1.glb',
    alt:
        'Jose Rizal, Gabriela Silang, Andres Bonifacio and Melchora Aquino running and waving together.',
    ar: false,
    cameraControls: false,
    disableZoom: true,
    autoPlay: !MediaQuery.of(context).disableAnimations,
    animationName: 'PlayfulRun',
    interactionPrompt: InteractionPrompt.none,
    // A level, front-facing camera keeps every companion on the same row.
    cameraOrbit: '0deg 90deg 110%',
    cameraTarget: '0m 0.45m 0m',
    fieldOfView: '30deg',
    shadowIntensity: 1,
    backgroundColor: Colors.transparent,
    loading: Loading.eager,
    relatedCss: 'model-viewer { --progress-bar-height: 0px; }',
  );
}
