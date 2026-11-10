import 'package:cloud_functions/cloud_functions.dart';
import 'package:edulearn_backend/edulearn_backend.dart';

/// Wrappers for the admin Cloud Functions (firebase/functions/src/admin).
/// Each one checks on the server that the caller has the `admin` role.
class AdminFunctions {
  AdminFunctions(this._functions);
  AdminFunctions.supabase() : _functions = null;

  final FirebaseFunctions? _functions;

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    if (_functions == null) {
      final rpcName = switch (name) {
        'createClass' => 'create_class',
        'approveClassRequest' => 'approve_class_request',
        'declineClassRequest' => 'decline_class_request',
        'regenerateClassCode' => 'regenerate_class_code',
        _ => null,
      };
      if (rpcName != null) {
        final params = <String, dynamic>{
          for (final e in data.entries)
            e.key.replaceAllMapped(
              RegExp(r'[A-Z]'),
              (m) => '_${m[0]!.toLowerCase()}',
            ): e.value,
        };
        return EdulearnBackend.rpc(rpcName, params);
      }
      try {
        final response = await EdulearnBackend.client.functions.invoke(
          'staff-admin',
          body: {'action': name, ...data},
        );
        return Map<String, dynamic>.from(response.data as Map);
      } on FunctionException catch (e) {
        final details = e.details;
        throw AdminActionException(
          details is Map
              ? details['message']?.toString() ??
                    'Staff management failed. Please retry.'
              : 'Staff management failed. Please retry.',
        );
      }
    }
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(data);
      final value = result.data;
      return value is Map
          ? Map<String, dynamic>.from(value)
          : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw AdminActionException(
        e.message ?? 'Something went wrong (${e.code}).',
      );
    }
  }

  /// Returns the new class's official code, e.g. "RIZAL-4A".
  Future<String> createClass({
    required int gradeLevel,
    required String section,
    required String subject,
    required String teacherId,
  }) async {
    final r = await _call('createClass', {
      'gradeLevel': gradeLevel,
      'section': section.trim(),
      'subject': subject.trim(),
      'teacherId': teacherId,
    });
    return '${r['classCode'] ?? ''}';
  }

  Future<String> approveClassRequest(
    String requestId, {
    int? gradeLevel,
    String? section,
    String? subject,
    String? teacherId,
  }) async {
    final r = await _call('approveClassRequest', {
      'requestId': requestId,
      'gradeLevel': ?gradeLevel,
      if (section != null) 'section': section.trim(),
      if (subject != null) 'subject': subject.trim(),
      'teacherId': ?teacherId,
    });
    return '${r['classCode'] ?? ''}';
  }

  Future<void> declineClassRequest(String requestId, String note) => _call(
    'declineClassRequest',
    {'requestId': requestId, 'note': note.trim()},
  );

  Future<String> regenerateClassCode(String classId) async =>
      '${(await _call('regenerateClassCode', {'classId': classId}))['classCode'] ?? ''}';

  /// Creates the teacher's sign-in. The server emails the password-setup link
  /// straight to the teacher; it is never shown to the administrator.
  Future<TeacherInvite> createTeacherAccount({
    required String displayName,
    required String email,
  }) async {
    final r = await _call('createTeacherAccount', {
      'displayName': displayName.trim(),
      'email': email.trim(),
    });
    return TeacherInvite(emailed: r['emailed'] == true, message: r['message'] as String?);
  }

  /// Emails a new password-setup link to the teacher's own address.
  Future<void> emailTeacherPasswordLink(String uid) async {
    final r = await _call('emailTeacherPasswordLink', {'uid': uid});
    if (r['emailed'] != true) {
      throw AdminActionException('The password email could not be sent. Please retry.');
    }
  }

  Future<void> setTeacherStatus(String uid, {required bool disabled}) =>
      _call('setTeacherStatus', {'uid': uid, 'disabled': disabled});

  Future<void> setAdminRole(String email, {required bool admin}) =>
      _call('setAdminRole', {'email': email.trim(), 'admin': admin});
}

/// Result of creating a teacher account.
class TeacherInvite {
  const TeacherInvite({required this.emailed, this.message});

  /// True when the password-setup email was sent to the teacher.
  final bool emailed;
  final String? message;
}

/// A readable message from a failed admin action.
class AdminActionException implements Exception {
  AdminActionException(this.message);
  final String message;

  @override
  String toString() => message;
}
