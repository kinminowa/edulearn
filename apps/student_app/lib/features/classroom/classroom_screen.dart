import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../onboarding/student_session.dart';
import 'connected_classroom.dart';

class ClassroomScreen extends StatelessWidget {
  const ClassroomScreen({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => ConnectedClassroom(
    store: store,
    offline: StudentSession.maybeOf(context)?.enrollment == null,
  );
}
