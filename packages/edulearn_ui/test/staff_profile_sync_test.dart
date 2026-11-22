import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The URL the avatar is showing (null = initials only).
String? shownUrl(WidgetTester tester) => tester.widget<InitialsAvatar>(find.byType(InitialsAvatar)).imageUrl;

void main() {
  testWidgets('StaffAvatar shows the photo and switches as soon as the profile path changes', (tester) async {
    final resolved = <String?>[];
    Future<String?> resolve(String? path) async {
      resolved.add(path);
      return path == null ? null : 'https://example.invalid/$path';
    }

    Widget host(String? path) => MaterialApp(
          home: Scaffold(body: StaffAvatar(initials: 'RD', photoPath: path, resolve: resolve)),
        );
    await tester.pumpWidget(host(null));
    await tester.pump();
    expect(shownUrl(tester), isNull, reason: 'initials without a photo');

    await tester.pumpWidget(host('u1/photo-1.jpg'));
    await tester.pump();
    tester.takeException(); // the test environment cannot download images
    expect(shownUrl(tester), 'https://example.invalid/u1/photo-1.jpg');

    await tester.pumpWidget(host('u1/photo-2.png'));
    await tester.pump();
    tester.takeException();
    expect(shownUrl(tester), 'https://example.invalid/u1/photo-2.png', reason: 'a new photo replaces the old one');

    await tester.pumpWidget(host(null));
    await tester.pump();
    expect(shownUrl(tester), isNull, reason: 'removing the photo falls back to initials');
    expect(resolved, ['u1/photo-1.jpg', 'u1/photo-2.png']);
  });

  testWidgets('StaffProfileCard tells the app when the profile was saved', (tester) async {
    var changes = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StaffProfileCard(
            displayName: 'Rosa Dizon',
            load: () async => (bio: 'Grade 5', photoPath: null),
            saveBio: (bio) async => bio.trim(),
            uploadPhoto: (bytes, name) async => 'u1/photo-1.jpg',
            removePhoto: () async {},
            photoUrl: (path) async => null,
            pickImage: () async => null,
            localProblem: (name, size) => null,
            onChanged: () => changes++,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bio-field')), 'Grade 5 Science teacher');
    await tester.tap(find.byKey(const Key('bio-save')));
    await tester.pumpAndSettle();
    expect(changes, 1);
  });
}
