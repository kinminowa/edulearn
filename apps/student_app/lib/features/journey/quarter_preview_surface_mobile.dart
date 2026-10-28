import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'quarter_preview_bridge.dart';

class QuarterPreviewSurface extends StatefulWidget {
  const QuarterPreviewSurface({
    super.key,
    required this.bridge,
    required this.onMessage,
    this.entrypoint = 'index.html',
  });
  final QuarterPreviewBridge bridge;
  final String entrypoint;
  final QuarterPreviewMessage onMessage;
  @override
  State<QuarterPreviewSurface> createState() => _QuarterPreviewSurfaceState();
}

class _QuarterPreviewSurfaceState extends State<QuarterPreviewSurface> {
  HttpServer? server;
  WebViewController? controller;
  String? error;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      final host = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (!mounted) {
        await host.close(force: true);
        return;
      }
      server = host;
      host.listen((request) async {
        final path = request.uri.path;
        if ((request.method != 'GET' && request.method != 'HEAD') ||
            path.contains('..') ||
            !(path.startsWith('/assets/village/previews/') ||
                path.startsWith('/assets/village/vendor/') ||
                (path.startsWith('/assets/backgrounds/3d/') &&
                    path.endsWith('.glb')) ||
                (path.startsWith('/assets/images/') &&
                    path.endsWith('.png')))) {
          request.response.statusCode = 403;
          await request.response.close();
          return;
        }
        try {
          final data = await rootBundle.load(path.substring(1));
          final ext = path.split('.').last;
          request.response.headers.set('Content-Type', switch (ext) {
            'html' => 'text/html; charset=utf-8',
            'js' || 'mjs' => 'application/javascript',
            'json' => 'application/json',
            'css' => 'text/css',
            'glb' => 'model/gltf-binary',
            'png' => 'image/png',
            _ => 'application/octet-stream',
          });
          if (request.method == 'GET') {
            request.response.add(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
          }
        } catch (_) {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      final origin = 'http://127.0.0.1:${host.port}';
      final c = WebViewController();
      await c.setJavaScriptMode(JavaScriptMode.unrestricted);
      await c.setBackgroundColor(Colors.transparent);
      await c.addJavaScriptChannel(
        'EduBridge',
        onMessageReceived: (m) {
          try {
            final data = jsonDecode(m.message);
            if (data is Map<String, dynamic> && mounted) {
              widget.onMessage(data);
            }
          } catch (_) {}
        },
      );
      await c.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => r.url.startsWith('$origin/')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) {
              setState(() => error = 'The 3D preview could not load.');
            }
          },
        ),
      );
      widget.bridge.sender = (data) =>
          c.runJavaScript('window.eduPreview?.receive(${jsonEncode(data)});');
      if (!mounted) return;
      await c.loadRequest(
        Uri.parse('$origin/assets/village/previews/${widget.entrypoint}'),
      );
      if (mounted) setState(() => controller = c);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Unable to start the 3D preview on this device.',
        );
      }
    }
  }

  @override
  void dispose() {
    widget.bridge.sender = null;
    server?.close(force: true);
    super.dispose();
  }

  Widget _reportError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onMessage({'type': 'error'});
    });
    return const SizedBox.expand();
  }

  @override
  Widget build(BuildContext context) => error != null
      ? _reportError()
      : controller == null
      ? const Center(child: CircularProgressIndicator())
      // Hybrid composition shows the WebGL preview natively instead of
      // copying every frame through a texture.
      : WebViewWidget.fromPlatformCreationParams(
          params: Platform.isAndroid
              ? AndroidWebViewWidgetCreationParams(
                  controller: controller!.platform,
                  displayWithHybridComposition: true,
                )
              : PlatformWebViewWidgetCreationParams(
                  controller: controller!.platform,
                ),
        );
}
