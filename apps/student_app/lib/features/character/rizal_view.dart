import 'package:flutter/material.dart';
import '../../core/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:webview_flutter/webview_flutter.dart' show WebViewController;

/// model-viewer redraws at the display rate (90 Hz on many phones) for as long
/// as an animation plays, which kept Home near two busy CPU cores while idle.
/// Its renderer asks for every frame through window.requestAnimationFrame, so
/// hold those callbacks to ~30 fps. Callbacks for the same display frame share
/// a timestamp and run together; cancelAnimationFrame still works on deferred
/// requests. Mobile only: on web, relatedJs runs in the Flutter page itself.
const frameCapJs = '''
(() => {
  const raf = window.requestAnimationFrame.bind(window);
  const caf = window.cancelAnimationFrame.bind(window);
  const pending = new Map();
  let last = -Infinity, nextId = 1;
  window.requestAnimationFrame = callback => {
    const id = nextId++;
    const tick = time => {
      if (!pending.has(id)) return;
      if (time !== last && time - last < 1000 / 30 - 4) {
        pending.set(id, raf(tick));
        return;
      }
      pending.delete(id);
      last = time;
      callback(time);
    };
    pending.set(id, raf(tick));
    return id;
  };
  window.cancelAnimationFrame = id => {
    if (pending.has(id)) caf(pending.get(id));
    pending.delete(id);
  };
})();
''';

class CompanionView extends StatelessWidget {
  const CompanionView({
    super.key,
    required this.character,
    this.celebrating = false,
    this.showPlatform = false,
    this.homePresentation = false,
    this.onTap,
    this.reuseRenderer = false,
    this.onWebViewCreated,
  });
  /// #1: keep one renderer (WebView) while the character changes. The model
  /// is then swapped in place by [SwappableCompanionView] instead of building
  /// a new WebView and reloading model-viewer on every change.
  final bool reuseRenderer;
  final void Function(WebViewController controller)? onWebViewCreated;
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
  /// Logs when a model has finished loading (visible in logcat as a WebView
  /// console line); used to measure how fast characters appear.
  static const _loadMarkJs =
      " document.querySelector('model-viewer').addEventListener('load', () => console.info('edulearn-model-load ' + Math.round(performance.now())));";
  @override
  Widget build(BuildContext context) => ModelViewer(
    key: reuseRenderer && !kIsWeb
        ? ValueKey('companion-$celebrating-$showPlatform')
        : ValueKey('${character.id}-$celebrating-$showPlatform'),
    onWebViewCreated: onWebViewCreated,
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
        "${kIsWeb ? '' : frameCapJs} document.querySelector('model-viewer').setAttribute('tone-mapping', 'neutral');$_loadMarkJs${homePresentation ? _homeTapJs : ''}",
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
    relatedJs: kIsWeb ? null : frameCapJs,
    relatedCss: 'model-viewer { --progress-bar-height: 0px; }',
  );
}

/// #1: the character picker's companion. On Android/iOS one WebView stays
/// open and only the model file is swapped; the package's local server reads
/// the current model on every request, so `/model?c=<id>` loads the new one.
/// On the web the element is rebuilt as before.
class SwappableCompanionView extends StatefulWidget {
  const SwappableCompanionView({super.key, required this.character});
  final LearningCharacter character;
  @override
  State<SwappableCompanionView> createState() => _SwappableCompanionViewState();
}

class _SwappableCompanionViewState extends State<SwappableCompanionView> {
  WebViewController? controller;
  late String loadedId = widget.character.id;

  @override
  void didUpdateWidget(SwappableCompanionView old) {
    super.didUpdateWidget(old);
    final id = widget.character.id;
    if (kIsWeb || id == loadedId || controller == null) return;
    loadedId = id;
    // The query string only makes the URL differ; the server ignores it.
    controller!.runJavaScript(
      "(() => { const m = document.querySelector('model-viewer'); if (m) m.src = '/model?c=$id'; })();",
    ).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) => CompanionView(
    character: widget.character,
    reuseRenderer: true,
    onWebViewCreated: (c) {
      controller = c;
      loadedId = widget.character.id;
    },
  );
}
