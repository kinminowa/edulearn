import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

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

/// #2 for the signed-in teacher.
Widget teacherProfileCard(String displayName, {VoidCallback? onChanged}) => StaffProfileCard(
  displayName: displayName,
  onChanged: onChanged,
  load: EdulearnMedia.myProfile,
  saveBio: EdulearnMedia.saveMyBio,
  uploadPhoto: EdulearnMedia.setStaffPhoto,
  removePhoto: EdulearnMedia.removeStaffPhoto,
  photoUrl: (path) => EdulearnMedia.viewUrl('staff-media', path),
  pickImage: pickImageFile,
  localProblem: EdulearnMedia.localProblem,
);

/// #3 for the selected class.
Widget teacherCoverCard(Map<String, dynamic> classData) => ClassCoverCard(
  key: ValueKey('cover-${classData['id']}'),
  classId: '${classData['id']}',
  coverPath: classData['cover_path'] as String?,
  coverUrl: (path) => EdulearnMedia.viewUrl('class-media', path),
  pickImage: pickImageFile,
  localProblem: EdulearnMedia.localProblem,
  upload: EdulearnMedia.setClassCover,
  remove: EdulearnMedia.removeClassCover,
);
