import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edulearn/core/characters.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/characters.dart';
import 'package:edulearn/features/home/home.dart';
import 'package:edulearn/features/home/character_sidebars.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/village/game_asset_paths.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  StudentStore store(MemoryRepository repo) {
    final data = jsonDecode(
      File('assets/village/grade_quests.json').readAsStringSync(),
    );
    return StudentStore(
      repo,
      curriculum: Curriculum.fromJson(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
      ),
    )..name = 'QA';
  }

  for (final home in HomeCharacter.all) {
    test(
      '${home.id} survives selection, progress save and restore with its matching gameplay asset',
      () async {
        final repo = MemoryRepository(), progress = store(repo);
        await progress.chooseCharacter(home.id);
        await progress.enter('QA');
        final restored = store(repo);
        await restored.restore();
        expect(restored.characterId, home.id);
        expect(restored.character.name, home.name);
        expect(restored.character.gameplayModelUrl, contains('/${home.id}'));
        expect(
          restored.character.gameplayModelUrl,
          '../${restored.character.modelAsset.substring(7)}',
        );
        expect(File(restored.character.modelAsset).existsSync(), isTrue);
        final bundled = await rootBundle.load(restored.character.modelAsset);
        expect(bundled.lengthInBytes, greaterThan(1000));
        expect(File(restored.character.markerAsset).existsSync(), isTrue);
        expect(
          Uri.parse(
            'http://127.0.0.1/assets/village/previews/index.html',
          ).resolve(restored.character.previewMarkerUrl).path,
          '/${restored.character.markerAsset}',
        );
        final androidPath = Uri.parse(
          'http://127.0.0.1/assets/village/index.html',
        ).resolve(restored.character.gameplayModelUrl).path;
        expect(isVillageAssetPath(androidPath), isTrue, reason: home.id);
        expect(HomeCharacter.find(restored.characterId).id, home.id);
      },
    );
  }
  test('Home and gameplay recognize exactly the same complete roster', () {
    expect(
      LearningCharacter.supported.map((c) => c.id).toSet(),
      HomeCharacter.all.map((c) => c.id).toSet(),
    );
    expect(StudentStore(MemoryRepository()).character.id, 'andres');
  });
  test('gameplay asset server rejects traversal and unrelated assets', () {
    for (final path in [
      '/assets/backgrounds/3d/../private.glb',
      '/assets/backgrounds/andres.png',
      '/private.json',
      '/assets/models/secrets.json',
    ]) {
      expect(isVillageAssetPath(path), isFalse, reason: path);
    }
  });
  testWidgets(
    'Home Use carries all 18 unlocked choices into persisted gameplay',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        SharedPreferences.setMockInitialValues({});
        final repo = MemoryRepository(), progress = store(repo);
        await progress.chooseCharacter('rizal');
        progress.journey!.completed.addAll(
          progress.curriculum!.days.map((d) => d.id),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              store: progress,
              companion: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('home-character-area')));
        await tester.pumpAndSettle();
        for (final character in HomeCharacter.all) {
          await tester.tap(find.text('Change character'));
          await tester.pumpAndSettle();
          final portrait = find.byKey(ValueKey('portrait-${character.id}'));
          await tester.scrollUntilVisible(
            portrait,
            200,
            scrollable: find
                .descendant(
                  of: find.byType(CharacterPickerSidebar),
                  matching: find.byType(Scrollable),
                )
                .last,
          );
          await Scrollable.ensureVisible(
            tester.element(portrait),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          await tester.tap(portrait);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Use'));
          await tester.pumpAndSettle();
          expect(progress.character.id, character.id);
          expect(find.text(character.name), findsOneWidget);
          final restored = store(repo);
          await restored.restore();
          expect(restored.character.id, character.id);
          expect(
            restored.character.gameplayModelUrl,
            contains('/${character.id}'),
          );
        }
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
  for (final fail in [false, true]) {
    testWidgets(
      'legacy Andres Home selection migrates to gameplay; save failure=$fail',
      (tester) async {
        SharedPreferences.setMockInitialValues({'home.character.QA': 'andres'});
        final repo = MemoryRepository(), progress = store(repo);
        await progress.chooseCharacter('rizal');
        repo.fail = fail;
        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              store: progress,
              companion: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(progress.character.id, fail ? 'rizal' : 'andres');
        expect(find.text(progress.character.name), findsOneWidget);
        final restored = store(repo);
        await restored.restore();
        expect(restored.characterId, progress.characterId);
        final preferences = await SharedPreferences.getInstance();
        expect(preferences.containsKey('home.character.QA'), fail);
        if (fail) {
          expect(find.textContaining('Could not restore'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
