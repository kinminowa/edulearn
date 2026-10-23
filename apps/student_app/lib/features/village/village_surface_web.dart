import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'game_bridge.dart';

class VillageSurface extends StatefulWidget {
  const VillageSurface({
    super.key,
    required this.bridge,
    required this.onMessage,
  });
  final GameBridge bridge;
  final GameMessage onMessage;
  @override
  State<VillageSurface> createState() => _VillageSurfaceState();
}

class _VillageSurfaceState extends State<VillageSurface> {
  static int counter = 0;
  late final String viewType = 'village-surface-${counter++}';
  late final web.HTMLIFrameElement frame;
  late final JSFunction handler;
  @override
  void initState() {
    super.initState();
    frame = web.HTMLIFrameElement()
      ..src = 'assets/assets/village/index.html'
      ..title = 'Explore the village';
    frame.style
      ..width = '100%'
      ..height = '100%'
      ..border = '0';
    handler = ((web.Event event) {
      final e = event as web.MessageEvent;
      if (e.origin != Uri.base.origin ||
          e.source != frame.contentWindow ||
          !e.data.isA<JSString>()) {
        return;
      }
      try {
        final data = jsonDecode((e.data as JSString).toDart);
        if (data is Map<String, dynamic> && mounted) widget.onMessage(data);
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', handler);
    widget.bridge.sender = (data) => frame.contentWindow?.postMessage(
      jsonEncode(data).toJS,
      Uri.base.origin.toJS,
    );
    ui_web.platformViewRegistry.registerViewFactory(viewType, (_) => frame);
  }

  @override
  void dispose() {
    widget.bridge.sender = null;
    web.window.removeEventListener('message', handler);
    frame.src = 'about:blank';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: viewType);
}
