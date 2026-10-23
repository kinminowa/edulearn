import 'package:flutter/widgets.dart';
import '../../core/firebase_backend.dart';

class StudentSession extends InheritedWidget {
  const StudentSession({
    super.key,
    required this.enrollment,
    required this.signOut,
    required super.child,
  });
  final StudentEnrollment enrollment;
  final Future<void> Function() signOut;
  static StudentSession? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StudentSession>();
  @override
  bool updateShouldNotify(StudentSession oldWidget) =>
      enrollment != oldWidget.enrollment;
}
