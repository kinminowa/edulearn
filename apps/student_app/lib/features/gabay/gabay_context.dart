import '../../core/student_store.dart';
import '../journey/curriculum.dart';

/// The same pinned evidence used by encounters, never a second topic lookup.
class GabayContext {
  GabayContext(this.store, this.day);
  final StudentStore store;
  final LearningDay day;
  Map<String, dynamic> get data =>
      Map<String, dynamic>.from(day.data['gabay'] as Map? ?? {});
  String get reading {
    final base = day.data['lesson']?['reading'] as String?;
    final texts = day.interactions
        .map((i) => i.data['context'] as String? ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    return texts
        .asMap()
        .entries
        .map(
          (e) => e.key > 0 && base != null && e.value.startsWith(base)
              ? e.value.substring(base.length).trim()
              : e.value,
        )
        .join('\n\n');
  }

  bool get original =>
      day.data['lesson']?['reading'] == day.interactions.first.data['context'];
  String get english => original
      ? day.data['lesson']['english'] as String
      : 'Read the evidence supplied for this lesson. Explain your reasoning using its details.';
  String get hint => original
      ? day.data['lesson']['hint'] as String
      : 'Balikan ang tala ng iyong guro. Hanapin ang detalyeng kaugnay ng tanong bago magpasiya.';
  String get nextStep {
    final j = store.journey!;
    if (j.completed.contains(day.id)) {
      return 'Natapos mo na ang araling ito. Maaari mong balikan ang tala at mga natuklasan.';
    }
    if (day.id != j.currentDayId) {
      return 'Araling binabalikan: hindi nito binabago ang kasalukuyan mong misiyon.';
    }
    if (j.pending != null) {
      return 'Nasagip na ang pagtatapos mo. Ituloy ang paglalakbay patungo sa susunod na antas.';
    }
    final remaining = day.interactions
        .where((i) => !j.claims.contains(i.id))
        .toList();
    if (remaining.isEmpty) {
      return 'Kumpleto na ang pagtuklas. Pumunta sa palatandaan ng pagtatapos upang mai-save ang antas.';
    }
    return 'Susunod: ${remaining.first.data['label']}. Lumapit sa palatandaan at gamitin ang Interact upang buksan ang gawain.';
  }

  int get foundClues => (day.data['adventure']?['clues'] as List? ?? [])
      .where((c) => store.explorationClues.contains(c['id']))
      .length;
  List<Map<String, dynamic>> get sources => [
    for (final r in (data['sources'] as List? ?? []))
      Map<String, dynamic>.from(r as Map),
  ];
}
