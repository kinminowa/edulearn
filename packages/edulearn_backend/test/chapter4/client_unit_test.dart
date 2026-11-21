// Section 4.4.1 Unit Testing (client side, shared by the teacher and admin portals).
// Run from packages/edulearn_backend: flutter test test/chapter4
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Module 1: Login and Access Control (password reset links)
  test('UT-52 recoveryLinkKind(): valid reset link from the email is recognised', () {
    final page = Uri.parse('https://edulearn.example/teacher/?token_hash=abc123&type=recovery');
    expect(recoveryLinkKind(page, hasSession: false), RecoveryLinkKind.tokenHash);
  });
  test('UT-53 recoveryLinkKind(): expired or already-used reset link is reported as failed', () {
    final page = Uri.parse('https://edulearn.example/teacher/#error=access_denied&error_code=otp_expired');
    expect(recoveryLinkKind(page, hasSession: false), RecoveryLinkKind.failed);
  });
  test('UT-54 passwordResetRedirect(): reset email returns the user to the same portal and site', () {
    final current = Uri.parse('https://edulearn.example/admin/#/login');
    expect(passwordResetRedirect(current, '/admin/'), 'https://edulearn.example/admin/');
  });

  // Module 3: Teacher Management (staff photo upload check before sending)
  test('UT-55 EdulearnMedia.localProblem(): JPG photo of exactly 2 MB (maximum) is accepted', () {
    expect(EdulearnMedia.localProblem('profile.jpg', 2 * 1024 * 1024), isNull);
  });
  test('UT-56 EdulearnMedia.localProblem(): photo 1 byte over 2 MB, or empty (0 bytes), is refused', () {
    expect(EdulearnMedia.localProblem('profile.jpg', 2 * 1024 * 1024 + 1), 'Choose an image up to 2 MB.');
    expect(EdulearnMedia.localProblem('profile.jpg', 0), 'Choose an image up to 2 MB.');
  });
  test('UT-57 EdulearnMedia.localProblem(): GIF file (not JPG, PNG or WebP) is refused', () {
    expect(EdulearnMedia.localProblem('profile.gif', 1000), 'Choose a JPG, PNG or WebP image.');
  });
}
