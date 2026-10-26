import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MemoryPkceStorage extends GotrueAsyncStorage {
  const MemoryPkceStorage();
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> setItem({required String key, required String value}) async {}
  @override
  Future<void> removeItem({required String key}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'refreshes again when replication becomes ready after channel join',
    () async {
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final joined = Completer<void>();
      final refreshed = Completer<void>();
      final tableReady = Completer<void>();
      WebSocket? socket;
      String? topic;
      String? joinRef;
      var invalidations = 0;
      var shuttingDown = false;
      final requests = server.listen((request) async {
        socket = await WebSocketTransformer.upgrade(request);
        socket!.listen((raw) {
          final decoded = jsonDecode(raw as String) as List;
          final message = {
            'join_ref': decoded[0],
            'ref': decoded[1],
            'topic': decoded[2],
            'event': decoded[3],
            'payload': decoded[4],
          };
          final event = message['event'];
          final response = <String, dynamic>{};
          if (event == 'phx_join') {
            topic = message['topic'] as String;
            joinRef = message['join_ref'] as String?;
            final config = message['payload']['config'];
            expect(config['broadcast']['replication_ready'], true);
            response['postgres_changes'] = [
              for (final binding in config['postgres_changes'])
                {...binding as Map, 'id': 42},
            ];
          }
          if (socket!.readyState == WebSocket.open) {
            try {
              socket!.add(
                jsonEncode([
                  message['join_ref'],
                  message['ref'],
                  message['topic'],
                  'phx_reply',
                  {'status': 'ok', 'response': response},
                ]),
              );
            } on StateError {
              if (!shuttingDown) rethrow;
            }
          }
        });
      });
      StreamSubscription<void>? subscription;
      try {
        await Supabase.initialize(
          url: 'http://127.0.0.1:${server.port}',
          publishableKey: 'synthetic-local-test',
          authOptions: const FlutterAuthClientOptions(
            localStorage: EmptyLocalStorage(),
            autoRefreshToken: false,
            pkceAsyncStorage: MemoryPkceStorage(),
            detectSessionInUri: false,
          ),
        );
        subscription = EdulearnBackend.changes(['classroom_events']).listen((
          _,
        ) {
          invalidations++;
          if (invalidations == 1) joined.complete();
          if (invalidations == 2) refreshed.complete();
          if (invalidations == 3) tableReady.complete();
        });
        await joined.future.timeout(const Duration(seconds: 5));
        // A teacher write in this interval may be absent from the change stream.
        // Readiness must trigger a fresh authorized fetch to recover that write.
        socket!.add(
          jsonEncode([
            joinRef,
            null,
            topic,
            'system',
            {
              'extension': 'system',
              'status': 'ok',
              'message': 'Postgres replication connection is ready',
            },
          ]),
        );
        await refreshed.future.timeout(const Duration(seconds: 5));
        expect(invalidations, 2);
        // The existing subscription must also refresh when table registration
        // finishes after the replication connection.
        socket!.add(
          jsonEncode([
            joinRef,
            null,
            topic,
            'system',
            {
              'extension': 'postgres_changes',
              'status': 'ok',
              'message': 'Subscribed to PostgreSQL',
            },
          ]),
        );
        await tableReady.future.timeout(const Duration(seconds: 5));
        expect(invalidations, 3);
      } finally {
        shuttingDown = true;
        await subscription?.cancel();
        await Supabase.instance.dispose();
        await socket?.close();
        await requests.cancel();
        await server.close(force: true);
        HttpOverrides.global = overrides;
      }
    },
  );
}
