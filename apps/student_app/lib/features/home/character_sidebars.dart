import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/student_store.dart';
import 'characters.dart';
import 'home_focus_scene.dart';

const _green = Color(0xFF1E6B2E);
const _ink = Color(0xFF173D22);
const _mint = Color(0xFFBFE3B4);
const _paper = Color(0xFFE9F5E5);

/// The portrait rail previews locked characters without changing the saved choice.
class CharacterPickerSidebar extends StatefulWidget {
  const CharacterPickerSidebar({
    super.key,
    required this.selected,
    required this.store,
    required this.saving,
    required this.onUse,
    required this.onClose,
    required this.onLearnMore,
  });
  final HomeCharacter selected;
  final StudentStore store;
  final bool saving;
  final ValueChanged<HomeCharacter> onUse, onLearnMore;
  final VoidCallback onClose;
  @override
  State<CharacterPickerSidebar> createState() => _CharacterPickerSidebarState();
}

class _CharacterPickerSidebarState extends State<CharacterPickerSidebar> {
  late HomeCharacter preview = widget.selected;
  final _scroll = ScrollController();
  @override
  void didUpdateWidget(covariant CharacterPickerSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected.id != oldWidget.selected.id) preview = widget.selected;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Drawer(
    width: (MediaQuery.sizeOf(context).width * .96).clamp(0, 420),
    backgroundColor: _paper,
    child: SafeArea(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final unlocked = preview.isUnlocked(widget.store);
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Choose your companion',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onClose,
                      tooltip: 'Close character sidebar',
                      icon: const Icon(Icons.close, color: _green),
                    ),
                  ],
                ),
                const Text(
                  'Tap a portrait to explore',
                  style: TextStyle(fontSize: 11, color: _green),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: HomeFocusScene(
                                character: preview,
                                onBackdropTap: () {},
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              preview.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              preview.introduction.role,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _green,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: unlocked ? _mint : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    unlocked
                                        ? Icons.lock_open_rounded
                                        : Icons.lock_rounded,
                                    color: _green,
                                    size: 17,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      unlocked
                                          ? 'Available'
                                          : preview.requirement,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              onPressed: unlocked && !widget.saving
                                  ? () => widget.onUse(preview)
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: _green,
                                minimumSize: const Size.fromHeight(48),
                              ),
                              child: Text(widget.saving ? 'Saving…' : 'Use'),
                            ),
                            TextButton.icon(
                              onPressed: () => widget.onLearnMore(preview),
                              style: TextButton.styleFrom(
                                foregroundColor: _green,
                              ),
                              icon: const Icon(
                                Icons.auto_stories_outlined,
                                size: 17,
                              ),
                              label: const Text(
                                'Meet this character',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 82,
                        child: Column(
                          children: [
                            const Icon(
                              Icons.keyboard_arrow_up_rounded,
                              color: _green,
                              size: 18,
                            ),
                            Expanded(
                              child: Scrollbar(
                                controller: _scroll,
                                thumbVisibility: true,
                                child: ListView.separated(
                                  key: const ValueKey(
                                    'character-portrait-rail',
                                  ),
                                  controller: _scroll,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  itemCount: HomeCharacter.all.length,
                                  separatorBuilder: (_, index) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final character = HomeCharacter.all[index];
                                    final available = character.isUnlocked(
                                      widget.store,
                                    );
                                    final active = preview.id == character.id;
                                    return Semantics(
                                      button: true,
                                      selected: active,
                                      label:
                                          'Preview ${character.name}. ${available ? 'Available' : character.requirement}',
                                      child: Tooltip(
                                        message: character.name,
                                        child: InkWell(
                                          key: ValueKey(
                                            'portrait-${character.id}',
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            36,
                                          ),
                                          onTap: () => setState(
                                            () => preview = character,
                                          ),
                                          child: Stack(
                                            children: [
                                              AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 180,
                                                ),
                                                height: 70,
                                                width: 70,
                                                padding: const EdgeInsets.all(
                                                  5,
                                                ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: active
                                                      ? _mint
                                                      : Colors.white,
                                                  border: Border.all(
                                                    color: active
                                                        ? _green
                                                        : _green.withValues(
                                                            alpha: .65,
                                                          ),
                                                    width: active ? 3.5 : 2,
                                                  ),
                                                  boxShadow: const [
                                                    BoxShadow(
                                                      color: Color(0x24173D22),
                                                      blurRadius: 4,
                                                      offset: Offset(0, 2),
                                                    ),
                                                  ],
                                                ),
                                                child: Container(
                                                  padding: const EdgeInsets.all(
                                                    2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: Colors.white,
                                                      width: 2,
                                                    ),
                                                  ),
                                                  child: ClipOval(
                                                    child: Opacity(
                                                      opacity: available
                                                          ? 1
                                                          : .65,
                                                      child: Image.asset(
                                                        character.portraitPath,
                                                        fit: BoxFit.cover,
                                                        excludeFromSemantics:
                                                            true,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (!available)
                                                Positioned(
                                                  right: 0,
                                                  bottom: 0,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    decoration:
                                                        const BoxDecoration(
                                                          color: _green,
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                    child: const Icon(
                                                      Icons.lock_rounded,
                                                      size: 12,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: _green,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Educational content is available for every character, including locked ones.
class CharacterIntroductionSidebar extends StatelessWidget {
  const CharacterIntroductionSidebar({
    super.key,
    required this.character,
    required this.onClose,
    required this.onBrowse,
  });
  final HomeCharacter character;
  final VoidCallback onClose, onBrowse;

  Future<void> _openSource(BuildContext context) async {
    try {
      if (await launchUrl(
        Uri.parse(character.introduction.sourceUrl),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      /* Keep the introduction open when the source is unavailable. */
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the source. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final story = character.introduction;
    return Drawer(
      width: (MediaQuery.sizeOf(context).width * .92).clamp(0, 360),
      backgroundColor: _paper,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Kilalanin ang kasama',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    tooltip: 'Close character introduction',
                    icon: const Icon(Icons.close, color: _green),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('character-introduction-content'),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 58,
                        backgroundColor: _mint,
                        child: ClipOval(
                          child: Image.asset(
                            character.portraitPath,
                            width: 110,
                            height: 110,
                            fit: BoxFit.cover,
                            semanticLabel: character.name,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      character.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      story.role,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _green,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      story.years,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: _green),
                    ),
                    const SizedBox(height: 24),
                    _section('Sino siya?', story.summary),
                    const SizedBox(height: 20),
                    const Text(
                      'Mga naiambag',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final contribution in story.contributions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 3),
                              child: Icon(
                                Icons.eco_outlined,
                                color: _green,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                contribution,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.5,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: _section('Pag-isipan natin', story.reflection),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      story.sourceTitle,
                      style: const TextStyle(fontSize: 11, color: _green),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _openSource(context),
                        style: TextButton.styleFrom(foregroundColor: _green),
                        icon: const Icon(Icons.open_in_new, size: 14),
                        label: const Text(
                          'Basahin ang sanggunian',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onBrowse,
                  icon: const Icon(Icons.people_outline),
                  label: const Text('Browse characters'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _green,
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, String body) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        body,
        style: const TextStyle(fontSize: 14, height: 1.55, color: _ink),
      ),
    ],
  );
}
