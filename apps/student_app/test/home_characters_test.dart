import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/characters.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  StudentStore createStore() {
    final data = jsonDecode(
      File('assets/village/grade_quests.json').readAsStringSync(),
    );
    final curriculum = Curriculum.fromJson(
      (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
    );
    return StudentStore(MemoryRepository(), curriculum: curriculum);
  }

  test(
    'Home roster has the requested order, unique assets and Andres as its sole default',
    () {
      expect(HomeCharacter.all.map((c) => c.name).toList(), [
        'Andres Bonifacio',
        'Emilio Jacinto',
        'Emilio Aguinaldo',
        'Apolinario Mabini',
        'Antonio Luna',
        'Gregorio del Pilar',
        'Manuel L. Quezon',
        'Sergio Osmeña',
        'Josefa Llanes Escoda',
        'José Abad Santos',
        'Manuel Roxas',
        'Elpidio Quirino',
        'Ramon Magsaysay',
        'Carlos P. Garcia',
        'Diosdado Macapagal',
        'Jose Rizal',
        'Gabriela Silang',
        'Melchora Aquino',
      ]);
      expect(HomeCharacter.all.map((c) => c.id).toSet().length, 18);
      final store = createStore();
      expect(
        HomeCharacter.all.where((c) => c.isUnlocked(store)).map((c) => c.id),
        ['andres'],
      );
      for (final c in HomeCharacter.all) {
        expect(File(c.imagePath).existsSync(), isTrue, reason: c.id);
        if (c.backgroundPath.isNotEmpty) {
          expect(File(c.backgroundPath).existsSync(), isTrue, reason: c.id);
        }
        expect(File(c.portraitPath).existsSync(), isTrue, reason: c.id);
        expect(c.introduction.summary, isNotEmpty);
        expect(c.introduction.contributions.length, greaterThanOrEqualTo(2));
        expect(Uri.parse(c.introduction.sourceUrl).scheme, 'https');
      }
      expect(HomeCharacter.find('missing').id, 'andres');
    },
  );
  test(
    'A used character stays selectable after switching, and survives restore',
    () async {
      final repo = MemoryRepository();
      final data = jsonDecode(
        File('assets/village/grade_quests.json').readAsStringSync(),
      );
      final curriculum = Curriculum.fromJson(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
      );
      final store = StudentStore(repo, curriculum: curriculum);
      final rizal = HomeCharacter.find('rizal');
      final andres = HomeCharacter.find('andres');
      expect(rizal.isUnlocked(store), isFalse, reason: 'Rizal needs level 3');
      // A student who picked Rizal before this build (or after reaching level 3).
      await store.chooseCharacter('rizal');
      await store.chooseCharacter('andres');
      expect(store.characterId, 'andres');
      expect(rizal.isUnlocked(store), isTrue, reason: 'switching away keeps it');
      expect(andres.isUnlocked(store), isTrue);
      final restored = StudentStore(repo, curriculum: curriculum);
      await restored.restore();
      expect(restored.ownedCharacters, containsAll(['andres', 'rizal']));
      expect(rizal.isUnlocked(restored), isTrue);
      await restored.chooseCharacter('rizal');
      expect(restored.characterId, 'rizal');
      expect(
        HomeCharacter.find('melchora').isUnlocked(restored),
        isFalse,
        reason: 'unused characters still follow their unlock rule',
      );
    },
  );
  test(
    'Every Home character has an isolated mobile stage with its matching hero',
    () {
      for (final character in HomeCharacter.all) {
        final bytes = File(character.sceneAsset).readAsBytesSync();
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(0, Endian.little), 0x46546c67);
        final jsonLength = header.getUint32(12, Endian.little);
        final gltf = jsonDecode(
          utf8.decode(bytes.sublist(20, 20 + jsonLength)),
        );
        final materials = (gltf['materials'] as List).map(
          (m) => m['name'] as String,
        );
        expect(
          materials.any((m) => m == 'ENV_${character.id}'),
          isTrue,
          reason: character.id,
        );
        expect(
          materials.any((m) => m.startsWith('HERO_')),
          isTrue,
          reason: character.id,
        );
        expect((gltf['skins'] as List).length, 1, reason: character.id);
        final greeting = (gltf['animations'] as List).where(
          (a) => a['name'] == 'Greeting',
        );
        expect(greeting.length, 1, reason: character.id);
        expect(
          (greeting.single['channels'] as List).isNotEmpty,
          isTrue,
          reason: character.id,
        );
        expect(
          (gltf['nodes'] as List).any((n) => n['name'] == 'HERO_Character'),
          isTrue,
        );
        expect((gltf['meshes'] as List).length, 3, reason: character.id);
        final triangles = (gltf['meshes'] as List)
            .expand((m) => m['primitives'] as List)
            .fold<int>(
              0,
              (n, p) =>
                  n + (gltf['accessors'][p['indices']]['count'] as int) ~/ 3,
            );
        expect(triangles, lessThanOrEqualTo(68000), reason: character.id);
        expect(bytes.length, lessThan(6 * 1024 * 1024), reason: character.id);
      }
    },
  );
  test(
    'Home locks use existing level and quarter evidence without changing progress',
    () {
      final store = createStore();
      final jacinto = HomeCharacter.find('emilio_jacinto');
      final aguinaldo = HomeCharacter.find('emilio_aguinaldo');
      for (final d in store.curriculum!.days.take(4)) {
        store.journey!.completed.add(d.id);
      }
      expect(jacinto.isUnlocked(store), isTrue);
      expect(aguinaldo.isUnlocked(store), isFalse);
      for (final v in store.curriculum!.quarterVenues(1)) {
        for (final d in v.days) {
          store.journey!.completed.add(d.id);
        }
      }
      final before = jsonEncode(store.journey!.toJson());
      expect(aguinaldo.isUnlocked(store), isTrue);
      for (final c in HomeCharacter.all) {
        c.isUnlocked(store);
      }
      expect(jsonEncode(store.journey!.toJson()), before);
      const reward = HomeCharacter(
        'test',
        'Test',
        CharacterUnlockType.reward,
        'reward-id',
      );
      expect(reward.isUnlocked(store), isFalse);
      store.journey!.claims.add('reward-id');
      expect(reward.isUnlocked(store), isTrue);
    },
  );
}
