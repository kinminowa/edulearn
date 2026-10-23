import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../character/rizal_view.dart';

const questTitles = [
  'Mga simbolo',
  'Kalikasan',
  'Komunidad',
  'Paglalakbay',
  'Kasaysayan',
];
const _pairs = [
  [
    ('Watawat', Icons.flag_outlined, 'Sagisag ng bansa'),
    ('Aklat', Icons.menu_book_rounded, 'Binabasa upang matuto'),
    ('Paaralan', Icons.school_outlined, 'Lugar ng pag-aaral'),
  ],
  [
    ('Bundok', Icons.terrain, 'Mataas na anyong lupa'),
    ('Dagat', Icons.waves, 'Malawak na anyong tubig'),
    ('Puno', Icons.park_outlined, 'Halamang may kahoy na katawan'),
  ],
  [
    ('Ospital', Icons.local_hospital_outlined, 'Lugar ng panggagamot'),
    ('Aklatan', Icons.local_library_outlined, 'Lugar ng mga aklat'),
    ('Pamilihan', Icons.storefront_outlined, 'Lugar ng bilihan'),
  ],
  [
    ('Mapa', Icons.map_outlined, 'Larawan ng mga lugar'),
    ('Kompas', Icons.explore_outlined, 'Tumutulong malaman ang direksiyon'),
    ('Sasakyan', Icons.directions_bus_outlined, 'Gamit sa paglalakbay'),
  ],
  [
    (
      'Museo',
      Icons.account_balance_outlined,
      'Tahanan ng mga makasaysayang bagay',
    ),
    ('Manuskrito', Icons.description_outlined, 'Dokumentong isinulat'),
    ('Panulat', Icons.edit_outlined, 'Gamit sa pagsusulat'),
  ],
];

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.store, required this.level});
  final StudentStore store;
  final int level;
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  final matched = <int>{};
  int? selected;
  String feedback = 'Tap a word, then its meaning. You can also drag it.';
  bool saving = false;
  bool done = false;
  void match(int source, int target) {
    if (done || matched.contains(source) || matched.contains(target)) return;
    if (source == target) {
      HapticFeedback.lightImpact();
      setState(() {
        matched.add(source);
        selected = null;
        feedback = 'Tama! Magaling!';
      });
    } else {
      HapticFeedback.selectionClick();
      setState(() => feedback = 'Subukan muli. Look for the matching meaning.');
    }
  }

  Future<void> complete() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await widget.store.finish(widget.level);
      if (mounted) setState(() => done = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => feedback =
              'Could not save progress. Tap the button to try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairs = _pairs[widget.level - 1];
    return Scaffold(
      appBar: AppBar(
        title: Text('Quest ${widget.level} · ${questTitles[widget.level - 1]}'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (done) ...[
              const Icon(Icons.workspace_premium, size: 64, color: gold),
              Text(
                'Ang galing mo!',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const Text(
                'Quest complete · 100 XP per unique quest',
                textAlign: TextAlign.center,
              ),
              SizedBox(
                height: 250,
                child: CompanionView(
                  character: widget.store.character,
                  celebrating: true,
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to the adventure'),
              ),
            ] else ...[
              const Text(
                'MATCH & DISCOVER',
                style: TextStyle(
                  color: forest,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hanapin ang kapareha',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text('Connect each word to its meaning.'),
              const SizedBox(height: 20),
              LinearProgressIndicator(
                value: matched.length / 3,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 12),
              Text('${matched.length} of 3 discovered'),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        for (int i = 0; i < 3; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Draggable<int>(
                              data: i,
                              maxSimultaneousDrags: matched.contains(i) ? 0 : 1,
                              feedback: Material(
                                elevation: 8,
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(pairs[i].$1),
                                ),
                              ),
                              childWhenDragging: Opacity(
                                opacity: .4,
                                child: word(pairs[i].$1, pairs[i].$2, i),
                              ),
                              child: word(pairs[i].$1, pairs[i].$2, i),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        for (final i in [2, 0, 1])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: DragTarget<int>(
                              onWillAcceptWithDetails: (d) =>
                                  !matched.contains(i),
                              onAcceptWithDetails: (d) => match(d.data, i),
                              builder: (context, candidates, rejected) => SizedBox(
                                height: 108,
                                width: double.infinity,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: matched.contains(i)
                                        ? mint
                                        : candidates.isNotEmpty
                                        ? const Color(0xFFDFEECF)
                                        : Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                  ),
                                  onPressed: matched.contains(i)
                                      ? null
                                      : () => selected == null
                                            ? setState(
                                                () => feedback =
                                                    'Choose a word on the left first.',
                                              )
                                            : match(selected!, i),
                                  child: Text(
                                    matched.contains(i)
                                        ? '✓  ${pairs[i].$3}'
                                        : pairs[i].$3,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  feedback,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: forest,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: matched.length == 3 && !saving ? complete : null,
                child: Text(saving ? 'Saving…' : 'Complete quest  →'),
              ),
              const SizedBox(height: 18),
              const Text(
                'Sample activity • For interaction testing\nFinal curriculum and difficulty to be supplied.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget word(String label, IconData icon, int i) => SizedBox(
    height: 108,
    width: double.infinity,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: matched.contains(i)
            ? mint
            : selected == i
            ? const Color(0xFFD4EAC6)
            : Colors.white,
        side: BorderSide(
          color: selected == i ? forest : const Color(0xFFCEE0C9),
          width: selected == i ? 2 : 1,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: matched.contains(i)
          ? null
          : () => setState(() => selected = i),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            matched.contains(i) ? Icons.check_circle : icon,
            color: forest,
            size: 28,
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: ink,
              fontSize: 13,
            ),
          ),
        ],
      ),
    ),
  );
}
