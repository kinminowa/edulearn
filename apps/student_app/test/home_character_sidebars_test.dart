import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/characters.dart';
import 'package:edulearn/features/home/character_sidebars.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  StudentStore store() {
    final data = jsonDecode(
      File('assets/village/grade_quests.json').readAsStringSync(),
    );
    return StudentStore(
      MemoryRepository(),
      curriculum: Curriculum.fromJson(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
      ),
    );
  }

  testWidgets(
    'portrait rail previews locked characters and scrolls through all 18',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = store();
      String? used, introduced;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CharacterPickerSidebar(
              selected: HomeCharacter.all.first,
              store: progress,
              saving: false,
              onUse: (c) => used = c.id,
              onLearnMore: (c) => introduced = c.id,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      await tester.tap(find.byKey(const ValueKey('portrait-emilio_jacinto')));
      await tester.pumpAndSettle();
      expect(find.text('Emilio Jacinto'), findsOneWidget);
      expect(find.text('Reach Level 5'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Meet this character'));
      expect(introduced, 'emilio_jacinto');
      expect(used, isNull);
      expect(progress.characterId, isNull);

      final scrollable = find.descendant(
        of: find.byKey(const ValueKey('character-portrait-rail')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('portrait-melchora')),
        220,
        scrollable: scrollable,
      );
      await tester.tap(find.byKey(const ValueKey('portrait-melchora')));
      await tester.pumpAndSettle();
      expect(find.text('Melchora Aquino'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Use is available for Andres and compact preview fits without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? used;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CharacterPickerSidebar(
              selected: HomeCharacter.all.first,
              store: store(),
              saving: false,
              onUse: (c) => used = c.id,
              onLearnMore: (_) {},
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Available'), findsOneWidget);
      await tester.tap(find.text('Use'));
      expect(used, 'andres');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'left introduction shows locked character history and scrolls to sources',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final character = HomeCharacter.find('emilio_aguinaldo');
      expect(character.isUnlocked(store()), isFalse);
      var browsed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CharacterIntroductionSidebar(
              character: character,
              onClose: () {},
              onBrowse: () => browsed = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(character.name), findsOneWidget);
      expect(find.text('Sino siya?'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('character-introduction-content')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mga naiambag'), findsOneWidget);
      expect(find.text('Pag-isipan natin'), findsOneWidget);
      expect(find.text('Basahin ang sanggunian'), findsOneWidget);
      await tester.tap(find.text('Browse characters'));
      expect(browsed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
