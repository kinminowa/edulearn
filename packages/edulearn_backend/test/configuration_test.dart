import 'dart:convert';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const url='https://example.supabase.co';
  const publishable='sb_publishable_synthetic_testing_only';
  String jwt(String role)=>'header.${base64Url.encode(utf8.encode(jsonEncode({'role':role})))}.signature';
  test('accepts publishable and legacy anon keys',(){
    validateClientConfiguration(url,publishable);
    validateClientConfiguration(url,jwt('anon'));
  });
  test('rejects both server-key formats and malformed keys',(){
    for(final key in ['sb_secret_synthetic_testing_only',jwt('service_role'),'invalid','']) {
      expect(()=>validateClientConfiguration(url,key),throwsA(isA<BackendFailure>()));
    }
  });
  test('allows local development but rejects insecure remote URLs and embedded credentials',(){
    validateClientConfiguration('http://127.0.0.1:54321',publishable);
    for(final bad in ['http://remote.example','https://user:password@example.supabase.co','not a URL','']) {
      expect(()=>validateClientConfiguration(bad,publishable),throwsA(isA<BackendFailure>()));
    }
  });
}
