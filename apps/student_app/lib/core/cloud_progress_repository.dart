import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'firebase_backend.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'student_store.dart';

class CloudProgressRepository implements AuthoritativeProgressRepository {
  CloudProgressRepository(this.enrollment);
  final StudentEnrollment enrollment;
  final _random = Random.secure();
  @override
  Future<Map<String, dynamic>?> load() async {
    if (EdulearnBackend.enabled) {
      final row = await EdulearnBackend.client
          .from('student_progress')
          .select('state')
          .eq('student_id', enrollment.studentId)
          .maybeSingle();
      return row == null
          ? null
          : Map<String, dynamic>.from(row['state'] as Map);
    }
    return (await FirebaseBackend.db
            .doc('${enrollment.studentPath}/progress/state')
            .get(const GetOptions(source: Source.server)))
        .data();
  }

  @override
  Future<void> save(Map<String, dynamic> data) => Future.error(
    StateError('Cloud progress must be updated through a validated action.'),
  );

  @override
  Future<Map<String, dynamic>> applyAction(
    String action,
    Map<String, dynamic> payload,
  ) async {
    final actionId = List.generate(
      24,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final request = {
      'actionId': actionId,
      'action': action,
      'payload': payload,
    };
    // A transport retry uses the same ID, so a lost response cannot grant rewards twice.
    try {
      return await FirebaseBackend.call('studentAction', request);
    } on BackendFailure catch (e) {
      if (e.code != 'unavailable') rethrow;
      return FirebaseBackend.call('studentAction', request);
    } on FirebaseFunctionsException catch (e) {
      if (!['unavailable', 'internal', 'deadline-exceeded'].contains(e.code)) {
        rethrow;
      }
      return FirebaseBackend.call('studentAction', request);
    }
  }
}
