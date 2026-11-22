import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/admin_providers.dart';

/// Opens the file chooser for a JPG, PNG or WebP image.
Future<PickedImage?> pickImageFile() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    withData: true,
  );
  final file = result?.files.single;
  if (file?.bytes == null) return null;
  return (bytes: file!.bytes!.toList(), name: file.name);
}

String? _signedInEmail() {
  try {
    return EdulearnBackend.account?.email;
  } catch (_) {
    return null; // backend not started (tests, previews)
  }
}

/// Signed URL for a staff photo; null when there is none or it cannot be read.
Future<String?> staffPhotoUrl(String? path) => EdulearnMedia.viewUrl('staff-media', path);

/// #2 for the signed-in administrator (their own profile only). Saving refreshes
/// the admin profile stream at once, so the header and sidebar show the change.
class AdminProfileCard extends ConsumerWidget {
  const AdminProfileCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => StaffProfileCard(
    displayName: ref.watch(currentAdminProvider)?.displayName ?? _signedInEmail() ?? 'Administrator',
    onChanged: () => ref.invalidate(adminsProvider),
    load: EdulearnMedia.myProfile,
    saveBio: EdulearnMedia.saveMyBio,
    uploadPhoto: EdulearnMedia.setStaffPhoto,
    removePhoto: EdulearnMedia.removeStaffPhoto,
    photoUrl: (path) => EdulearnMedia.viewUrl('staff-media', path),
    pickImage: pickImageFile,
    localProblem: EdulearnMedia.localProblem,
  );
}

/// #3: an administrator changes or removes any class's cover.
Future<void> showClassCoverDialog(BuildContext context, String classId, String className) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    title: Text('Cover for $className'),
    content: SizedBox(
      width: 460,
      child: FutureBuilder<String?>(
        future: () async {
          final row = await EdulearnBackend.client.from('classes').select('cover_path').eq('id', classId).maybeSingle();
          return row?['cover_path'] as String?;
        }(),
        builder: (_, snap) => snap.connectionState != ConnectionState.done
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            : ClassCoverCard(
                classId: classId,
                coverPath: snap.data,
                coverUrl: (path) => EdulearnMedia.viewUrl('class-media', path),
                pickImage: pickImageFile,
                localProblem: EdulearnMedia.localProblem,
                upload: EdulearnMedia.setClassCover,
                remove: EdulearnMedia.removeClassCover,
              ),
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Done'))],
  ),
);
