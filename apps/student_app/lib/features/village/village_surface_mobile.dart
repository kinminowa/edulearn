import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'game_bridge.dart';
import 'game_asset_paths.dart';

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
            !isVillageAssetPath(path)) {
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
      await c.setBackgroundColor(const Color(0xFFB5D6AF));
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
              setState(
                () => error = 'The village could not load. Please reopen it.',
              );
            }
          },
        ),
      );
      widget.bridge.sender = (data) =>
          c.runJavaScript('window.eduVillage?.receive(${jsonEncode(data)});');
      if (!mounted) return;
      await c.loadRequest(Uri.parse('$origin/assets/village/index.html'));
      if (mounted) setState(() => controller = c);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Unable to start the 3D village on this device.',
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

  @override
  Widget build(BuildContext context) => error != null
      ? Center(child: Text(error!))
      : controller == null
      ? const Center(child: CircularProgressIndicator())
      // The village redraws WebGL continuously. Hybrid composition shows the
      // WebView natively instead of copying every frame through a texture.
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
