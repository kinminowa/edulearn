import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// A picked image file: its bytes and its file name.
typedef PickedImage = ({List<int> bytes, String name});

/// #2: the signed-in staff member's optional photo and bio. Every action
/// works on the caller's own profile only; the server enforces the same rule.
class StaffProfileCard extends StatefulWidget {
  const StaffProfileCard({
    super.key,
    required this.displayName,
    required this.load,
    required this.saveBio,
    required this.uploadPhoto,
    required this.removePhoto,
    required this.photoUrl,
    required this.pickImage,
    required this.localProblem,
    this.onChanged,
  });
  final String displayName;

  /// Called after the photo or bio is saved, so the rest of the app (sidebar,
  /// header) can show the change immediately instead of waiting for a refresh.
  final VoidCallback? onChanged;
  final Future<({String bio, String? photoPath})> Function() load;
  final Future<String> Function(String bio) saveBio;
  final Future<String?> Function(List<int> bytes, String name) uploadPhoto;
  final Future<void> Function() removePhoto;
  final Future<String?> Function(String? path) photoUrl;
  final Future<PickedImage?> Function() pickImage;
  final String? Function(String name, int size) localProblem;
  @override
  State<StaffProfileCard> createState() => _StaffProfileCardState();
}

class _StaffProfileCardState extends State<StaffProfileCard> {
  final bio = TextEditingController();
  String? photoPath, photoUrl, problem;
  bool loading = true, busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    bio.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final p = await widget.load();
      final url = await widget.photoUrl(p.photoPath);
      if (!mounted) return;
      setState(() {
        bio.text = p.bio;
        photoPath = p.photoPath;
        photoUrl = url;
        loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          problem = 'Could not load your profile. Refresh to try again.';
        });
      }
    }
  }

  void say(String text) =>
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> run(Future<void> Function() action, String done) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await action();
      widget.onChanged?.call();
      if (mounted) say(done);
    } catch (e) {
      if (mounted) setState(() => problem = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choosePhoto() async {
    final picked = await widget.pickImage();
    if (picked == null) return;
    final local = widget.localProblem(picked.name, picked.bytes.length);
    if (local != null) {
      setState(() => problem = local);
      return;
    }
    await run(() async {
      final path = await widget.uploadPhoto(picked.bytes, picked.name);
      final url = await widget.photoUrl(path);
      if (mounted) {
        setState(() {
          photoPath = path;
          photoUrl = url;
        });
      }
    }, 'Profile photo updated');
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Profile photo and bio',
    icon: Icons.badge_outlined,
    child: loading
        ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      image: true,
                      label: photoUrl == null ? 'No profile photo' : 'Your profile photo',
                      child: CircleAvatar(
                        radius: 36,
                        backgroundColor: AppColors.primarySoft,
                        foregroundImage: photoUrl == null ? null : NetworkImage(photoUrl!),
                        child: Text(
                          widget.displayName.trim().isEmpty ? '?' : widget.displayName.trim()[0].toUpperCase(),
                          style: AppText.itemTitle.copyWith(fontSize: 24),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('photo-choose'),
                      onPressed: busy ? null : choosePhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: Text(photoPath == null ? 'Add photo' : 'Change photo'),
                    ),
                    if (photoPath != null)
                      TextButton(
                        key: const Key('photo-remove'),
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                await widget.removePhoto();
                                if (mounted) {
                                  setState(() {
                                    photoPath = null;
                                    photoUrl = null;
                                  });
                                }
                              }, 'Profile photo removed'),
                        child: const Text('Remove photo'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('JPG, PNG or WebP, up to 2 MB. Optional.', style: AppText.meta),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('bio-field'),
                  controller: bio,
                  enabled: !busy,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Short bio (optional)',
                    hintText: 'e.g. Grade 5 Science teacher',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (problem != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(problem!, style: AppText.meta.copyWith(color: AppColors.red)),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const Key('bio-save'),
                    onPressed: busy
                        ? null
                        : () => run(() async {
                            final saved = await widget.saveBio(bio.text);
                            if (mounted) bio.text = saved;
                          }, 'Bio saved'),
                    child: const Text('Save bio'),
                  ),
                ),
              ],
            ),
          ),
  );
}

String _message(Object e) {
  try {
    final m = (e as dynamic).message;
    if (m is String && m.isNotEmpty) return m;
  } catch (_) {}
  return 'Could not save. Check your connection and try again.';
}

/// #3: a class cover image, or the default cover when there is none or it
/// cannot be loaded.
class ClassCoverImage extends StatelessWidget {
  const ClassCoverImage({super.key, required this.url, this.height = 120, this.label = 'Class cover'});
  final String? url;
  final double height;
  final String label;
  static Widget fallback(double height) => Container(
    height: height,
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF116B50), Color(0xFF2E8B6A)]),
    ),
    alignment: Alignment.center,
    child: const Icon(Icons.school_outlined, color: Color(0xFFA6E5C5), size: 40),
  );
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: url == null ? '$label (default)' : label,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url == null
          ? fallback(height)
          : Image.network(
              url!,
              height: height,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback(height),
            ),
    ),
  );
}

/// #3: change or remove a class cover (class teacher and admins).
class ClassCoverCard extends StatefulWidget {
  const ClassCoverCard({
    super.key,
    required this.classId,
    required this.coverPath,
    required this.coverUrl,
    required this.pickImage,
    required this.localProblem,
    required this.upload,
    required this.remove,
    this.onChanged,
  });
  final String classId;
  final String? coverPath;
  final Future<String?> Function(String? path) coverUrl;
  final Future<PickedImage?> Function() pickImage;
  final String? Function(String name, int size) localProblem;
  final Future<String?> Function(String classId, List<int> bytes, String name) upload;
  final Future<void> Function(String classId) remove;
  final VoidCallback? onChanged;
  @override
  State<ClassCoverCard> createState() => _ClassCoverCardState();
}

class _ClassCoverCardState extends State<ClassCoverCard> {
  String? path, url, problem;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    show(widget.coverPath);
  }

  @override
  void didUpdateWidget(ClassCoverCard old) {
    super.didUpdateWidget(old);
    if (old.classId != widget.classId || old.coverPath != widget.coverPath) show(widget.coverPath);
  }

  Future<void> show(String? next) async {
    path = next;
    final link = await widget.coverUrl(next);
    if (mounted && path == next) setState(() => url = link);
  }

  Future<void> run(Future<void> Function() action, String done) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await action();
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(done)));
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) setState(() => problem = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose() async {
    final picked = await widget.pickImage();
    if (picked == null) return;
    final local = widget.localProblem(picked.name, picked.bytes.length);
    if (local != null) {
      setState(() => problem = local);
      return;
    }
    await run(() async => show(await widget.upload(widget.classId, picked.bytes, picked.name)), 'Class cover updated');
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Class cover',
    icon: Icons.image_outlined,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClassCoverImage(url: url),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('cover-choose'),
                onPressed: busy ? null : choose,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: Text(path == null ? 'Add cover' : 'Change cover'),
              ),
              if (path != null)
                TextButton(
                  key: const Key('cover-remove'),
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          await widget.remove(widget.classId);
                          await show(null);
                        }, 'Class cover removed. Students see the default cover.'),
                  child: const Text('Use default cover'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Students in this class see it in the app. JPG, PNG or WebP, up to 2 MB.', style: AppText.meta),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(problem!, style: AppText.meta.copyWith(color: AppColors.red)),
            ),
        ],
      ),
    ),
  );
}

/// The signed-in staff member's avatar: their profile photo when they have one,
/// otherwise their initials. [resolve] turns a stored photo path into a
/// (short-lived, signed) URL; it is looked up again whenever the path changes,
/// so a new photo appears as soon as the profile data updates.
class StaffAvatar extends StatefulWidget {
  const StaffAvatar({
    super.key,
    required this.initials,
    required this.photoPath,
    required this.resolve,
    this.tone = Tone.amber,
    this.size = 38,
  });
  final String initials;
  final String? photoPath;
  final Future<String?> Function(String? path) resolve;
  final Tone tone;
  final double size;
  @override
  State<StaffAvatar> createState() => _StaffAvatarState();
}

class _StaffAvatarState extends State<StaffAvatar> {
  String? url;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StaffAvatar old) {
    super.didUpdateWidget(old);
    if (old.photoPath != widget.photoPath) _load();
  }

  Future<void> _load() async {
    final turn = ++_request;
    final path = widget.photoPath;
    if (path == null || path.isEmpty) {
      if (url != null) setState(() => url = null);
      return;
    }
    String? next;
    try {
      next = await widget.resolve(path);
    } catch (_) {
      next = null;
    }
    if (mounted && turn == _request) setState(() => url = next);
  }

  @override
  Widget build(BuildContext context) =>
      InitialsAvatar(initials: widget.initials, tone: widget.tone, size: widget.size, imageUrl: url);
}
