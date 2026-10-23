import 'dart:js_interop';

@JS('window.sessionStorage.getItem')
external JSString? _read(JSString key);
@JS('window.sessionStorage.removeItem')
external void _remove(JSString key);

/// Reapply local routing on each startup rather than trusting a stale debug hint.
/// Never removes credentials, user progress, or a different emulator origin.
void prepareLocalAuthEmulator() {
  try {
    final key = '[DEFAULT]-firebaseEmulatorOrigin'.toJS;
    if (_read(key)?.toDart == 'http://127.0.0.1:9099') _remove(key);
  } catch (_) {
    /* Storage can be unavailable in private browser contexts. */
  }
}
