import 'dart:js_interop';

@JS('document')
external _Document get _document;
extension type _Document(JSObject _) implements JSObject {
  external void addEventListener(
    String type,
    JSFunction listener,
    bool capture,
  );
  external void removeEventListener(
    String type,
    JSFunction listener,
    bool capture,
  );
}
extension type _PointerEvent(JSObject _) implements JSObject {
  external double get clientX;
  external double get clientY;
  external JSObject? get target;
}
extension type _Element(JSObject _) implements JSObject {
  external JSObject? closest(String selector);
  external String? getAttribute(String name);
  external _Material? materialFromPoint(double x, double y);
}
extension type _Material(JSObject _) implements JSObject {
  external String get name;
}

/// HtmlElementView handles pointer events outside Flutter's gesture arena.
/// Observe short taps on Home's viewer while preserving its drag-to-rotate behavior.
void Function() registerHomeCharacterTap(
  void Function() onTap, {
  void Function()? onSceneBackdropTap,
}) {
  double? x, y;
  JSObject? viewer;
  final down = ((_PointerEvent event) {
    final target = event.target;
    if (target != null && _Element(target).closest('model-viewer') != null) {
      viewer = _Element(target).closest('model-viewer');
      x = event.clientX;
      y = event.clientY;
    } else {
      x = null;
      y = null;
      viewer = null;
    }
  }).toJS;
  final up = ((_PointerEvent event) {
    if (x != null && y != null) {
      final dx = event.clientX - x!, dy = event.clientY - y!;
      if (dx * dx + dy * dy < 64 && viewer != null) {
        final element = _Element(viewer!);
        if (element.getAttribute('alt')?.contains('3D focus setting') ??
            false) {
          final material = element.materialFromPoint(
            event.clientX,
            event.clientY,
          );
          if (!(material?.name.startsWith('HERO_') ?? false)) {
            onSceneBackdropTap?.call();
          }
        } else {
          onTap();
        }
      }
    }
    x = null;
    y = null;
  }).toJS;
  final cancel = ((_PointerEvent event) {
    x = null;
    y = null;
  }).toJS;
  _document.addEventListener('pointerdown', down, true);
  _document.addEventListener('pointerup', up, true);
  _document.addEventListener('pointercancel', cancel, true);
  return () {
    _document.removeEventListener('pointerdown', down, true);
    _document.removeEventListener('pointerup', up, true);
    _document.removeEventListener('pointercancel', cancel, true);
  };
}
