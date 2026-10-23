import 'dart:async';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/firebase_backend.dart';
import '../../core/cloud_progress_repository.dart';
import '../../core/student_store.dart';
import '../character/character_selection.dart';
import '../home/home.dart';
import '../journey/curriculum.dart';
import '../village/reward_catalog.dart';
import 'welcome.dart';
import 'student_session.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({
    super.key,
    required this.catalog,
    required this.curriculum,
  });
  final RewardCatalog catalog;
  final Curriculum curriculum;
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  final service = EnrollmentService();
  StudentStore? store;
  GlobalKey<NavigatorState> studentNavigator = GlobalKey<NavigatorState>();
  StudentEnrollment? enrollment;
  StreamSubscription<dynamic>? access;
  bool loading = true;
  bool connected = false;
  String? error;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (!connected) {
        await FirebaseBackend.initialize();
        connected = true;
        // The connected review release shows enrollment once after replacing
        // the offline preview. Later launches restore the student's session.
        if (FirebaseBackend.emulator &&
            const bool.fromEnvironment('LOGIN_ON_FIRST_RUN')) {
          final preferences = await SharedPreferences.getInstance();
          const key = 'connected_review_login_v1';
          if (preferences.getBool(key) != true) {
            await FirebaseBackend.signOut();
            await preferences.setBool(key, true);
          }
        }
      }
      final enrollment = await service.restore();
      if (enrollment != null) await open(enrollment);
    } catch (e) {
      if (mounted) {
        setState(() => error = connected ? backendMessage(e) : e.toString());
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> open(StudentEnrollment enrollment) async {
    final track = await FirebaseBackend.call('getStudentQuestTrack', {});
    final next = StudentStore(
      CloudProgressRepository(enrollment),
      catalog: widget.catalog,
      curriculum: Curriculum.fromJson(
        Map<String, dynamic>.from(track['curriculum'] as Map),
      ),
    );
    await next.restore();
    if (!mounted) {
      next.dispose();
      return;
    }
    await access?.cancel();
    if (!mounted) {
      next.dispose();
      return;
    }
    setState(() {
      store = next;
      studentNavigator = GlobalKey<NavigatorState>();
      this.enrollment = enrollment;
      error = null;
    });
    if (EdulearnBackend.enabled) {
      access =
          EdulearnBackend.watch(
            'classes',
            column: 'id',
            equals: enrollment.classId,
          ).listen(
            (rows) {
              if (rows.isEmpty) revoke();
            },
            onError: (Object error) {
              if (error is PostgrestException &&
                  ['42501', 'PGRST301'].contains(error.code)) {
                revoke();
              }
            },
          );
      return;
    }
    access = FirebaseBackend.db
        .doc('enrollments/${FirebaseBackend.auth.currentUser!.uid}')
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            // A callable-created enrollment is not necessarily in the native
            // Firestore cache yet. Only the server can revoke that enrollment.
            if (!snapshot.metadata.isFromCache &&
                snapshot.data()?['active'] != true) {
              revoke();
            }
          },
          onError: (Object error) {
            if (error is FirebaseException &&
                ['permission-denied', 'unauthenticated'].contains(error.code)) {
              revoke();
            }
          },
        );
  }

  void revoke() {
    if (!mounted || store == null) return;
    setState(() {
      store = null;
      error =
          'Class access has changed. Please ask your teacher for a new code.';
    });
  }

  Future<void> signOut() async {
    await access?.cancel();
    await FirebaseBackend.signOut();
    if (mounted) {
      setState(() {
        store = null;
        enrollment = null;
        error = null;
      });
    }
  }

  Future<void> join(String name, String number, String code) async {
    final enrollment = await service.join(
      name: name,
      studentNumber: number,
      code: code,
    );
    await open(enrollment);
  }

  @override
  void dispose() {
    access?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!connected || (error != null && store == null)) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Connect to your learning class',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(error ?? 'Firebase setup is required.'),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: start,
                    child: const Text('Try again'),
                  ),
                  if (connected)
                    TextButton(
                      onPressed: () => setState(() => error = null),
                      child: const Text('Enter a new join code'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final student = store;
    if (student == null) {
      return LoginScreen(onJoin: join, onSwitchAccount: signOut);
    }
    return StudentSession(
      enrollment: enrollment!,
      signOut: signOut,
      child: NavigatorPopHandler<Object?>(
        onPopWithResult: (result) => studentNavigator.currentState?.pop(result),
        child: Navigator(
          key: studentNavigator,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => student.characterId == null
                ? CharacterSelectionScreen(store: student)
                : HomeScreen(store: student),
          ),
        ),
      ),
    );
  }
}
