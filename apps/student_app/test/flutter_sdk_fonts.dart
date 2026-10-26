import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// Package configuration identifies the SDK on both local and hosted runners.
Future<Uint8List> flutterSdkFont(String name) async {
  var directory = Directory.current;
  while (true) {
    final config = File.fromUri(
      directory.uri.resolve('.dart_tool/package_config.json'),
    );
    if (config.existsSync()) {
      final packages =
          (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
      final flutter = packages.cast<Map>().firstWhere(
        (p) => p['name'] == 'flutter',
      );
      final packageRoot = Directory.fromUri(
        config.uri.resolve(flutter['rootUri'] as String),
      ).uri;
      return File.fromUri(
        packageRoot.resolve('../../bin/cache/artifacts/material_fonts/$name'),
      ).readAsBytes();
    }
    if (directory.parent.path == directory.path)
      throw StateError('Cannot find Flutter package configuration');
    directory = directory.parent;
  }
}
