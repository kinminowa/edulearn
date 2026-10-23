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
  });
  final bool celebrating;
  final bool showPlatform;
  final LearningCharacter character;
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
    autoPlay: !MediaQuery.of(context).disableAnimations,
    animationName: celebrating ? 'Greeting' : 'Idle',
    interactionPrompt: InteractionPrompt.none,
    cameraOrbit: showPlatform ? '0deg 72deg 85%' : '0deg 80deg 105%',
    fieldOfView: '32deg',
    shadowIntensity: 1,
    backgroundColor: Colors.transparent,
    loading: Loading.eager,
    exposure: 1,
    relatedJs:
        "document.querySelector('model-viewer').setAttribute('tone-mapping', 'neutral');",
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
