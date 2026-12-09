import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/teacher_portal.dart';

void main() {
  test('refused lesson files tell the teacher what to do', () {
    expect(lessonUploadMessage({'error': 'unsafe_file', 'reason': 'active_content'}),
        contains('scripts, attachments or interactive forms'));
    expect(lessonUploadMessage({'error': 'unsafe_file', 'reason': 'encrypted_pdf'}),
        contains('password-protected'));
    expect(lessonUploadMessage({'error': 'unsafe_file', 'reason': 'control_characters'}),
        contains('control characters'));
    expect(lessonUploadMessage({'error': 'unsafe_file', 'reason': 'too_complex'}),
        contains('too complex'));
    expect(lessonUploadMessage({'error': 'invalid_pdf'}), contains('couldn’t be read'));
    expect(lessonUploadMessage({'error': 'invalid_text'}), contains('UTF-8'));
    expect(lessonUploadMessage({'error': 'invalid_file'}), contains('10 MB'));
  });

  test('other failures fall back to the general connection message', () {
    expect(lessonUploadMessage({'error': 'permission_denied'}), isNull);
    expect(lessonUploadMessage({'error': 'upload_failed'}), contains('could not be stored'));
    expect(lessonUploadMessage('not a map'), isNull);
    expect(lessonUploadMessage(null), isNull);
  });
}
