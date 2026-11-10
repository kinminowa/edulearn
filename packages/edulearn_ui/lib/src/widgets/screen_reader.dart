import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';

/// Screen-reader support for the web portals.
///
/// Flutter web normally builds its accessibility tree only after a user finds
/// and activates a hidden "Enable accessibility" button. Teachers and
/// administrators who use NVDA, JAWS, VoiceOver or TalkBack should not need to
/// know that, so the portals turn the tree on at start-up (WCAG 4.1.2).
abstract final class ScreenReaderSupport {
  static SemanticsHandle? _handle;

  /// Call once after `WidgetsFlutterBinding.ensureInitialized()`.
  /// The handle is kept for the life of the app.
  static void enable() {
    if (kIsWeb) _handle ??= SemanticsBinding.instance.ensureSemantics();
  }

  @visibleForTesting
  static bool get enabled => _handle != null;
}
