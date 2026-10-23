import 'package:flutter/material.dart';
import '../../core/characters.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../home/home.dart';
import 'rizal_view.dart';

class CharacterSelectionScreen extends StatefulWidget {
  const CharacterSelectionScreen({
    super.key,
    required this.store,
    this.fromHome = false,
  });
  final StudentStore store;
  final bool fromHome;
  @override
  State<CharacterSelectionScreen> createState() =>
      _CharacterSelectionScreenState();
}

class _CharacterSelectionScreenState extends State<CharacterSelectionScreen> {
  late int index = LearningCharacter.all
      .indexWhere((c) => c.id == widget.store.characterId)
      .clamp(0, 3);
  bool saving = false;
  String? error;
  Future<void> choose() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.store.chooseCharacter(LearningCharacter.all[index].id);
      if (!mounted) return;
      if (widget.fromHome) {
        Navigator.pop(context);
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => HomeScreen(store: widget.store)),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not save your choice. Please try again.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final character = LearningCharacter.all[index];
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final characterHeight = (constraints.maxWidth * .78).clamp(
              220.0,
              330.0,
            );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      SizedBox(height: constraints.maxHeight * .18),
                      const Text(
                        'Choose your Character',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: forest,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: characterHeight,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              left: 36,
                              top: 24,
                              bottom: 24,
                              right: 36,
                              child: CompanionView(character: character),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: characterArrow(previous: true),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: characterArrow(previous: false),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Container(
                          height: 16,
                          color: const Color(0xFF1C1C1C),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          character.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 38),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 52),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: saving ? null : choose,
                        child: Text(saving ? 'Saving…' : "Let’s Go!"),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          ),
                        ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget characterArrow({required bool previous}) => Semantics(
    label: previous ? 'Previous character' : 'Next character',
    enabled: !saving,
    onTap: saving
        ? null
        : () => setState(() => index = (index + (previous ? 3 : 1)) % 4),
    button: true,
    child: ExcludeSemantics(
      child: IconButton(
        onPressed: saving
            ? null
            : () => setState(() => index = (index + (previous ? 3 : 1)) % 4),
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x22000000),
                offset: Offset(0, 3),
                blurRadius: 4,
              ),
            ],
          ),
          child: Icon(
            previous ? Icons.arrow_back : Icons.arrow_forward,
            size: 18,
            color: forest,
          ),
        ),
      ),
    ),
  );
}
