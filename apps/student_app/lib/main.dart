import 'package:flutter/material.dart';
import 'core/student_store.dart';
import 'core/theme.dart';
import 'features/village/reward_catalog.dart';
import 'features/journey/curriculum.dart';
import 'features/onboarding/welcome.dart';
import 'features/onboarding/session_gate.dart';
import 'features/home/home.dart';
import 'features/onboarding/app_intro.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const tester = bool.fromEnvironment('TESTER_PREVIEW');
  const preview = tester || bool.fromEnvironment('LOCAL_PREVIEW');
  final catalog = await RewardCatalog.load();
  final curriculum = preview
      ? await Curriculum.loadGrade(
          const int.fromEnvironment('PREVIEW_GRADE', defaultValue: 4),
        )
      : await Curriculum.load();
  if (!preview) {
    runApp(
      MaterialApp(
        title: 'EduLearn',
        debugShowCheckedModeBanner: false,
        theme: eduTheme(),
        builder: (context, child) => Container(
          color: const Color(0xFFDFE8DC),
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: child,
          ),
        ),
        home: AppIntro(
          destination: (_) =>
              SessionGate(catalog: catalog, curriculum: curriculum),
        ),
      ),
    );
    return;
  }
  final store = StudentStore(
    LocalProgressRepository(trackId: curriculum.trackId),
    catalog: catalog,
    curriculum: curriculum,
  );
  String? restoreError;
  try {
    await store.restore();
  } catch (_) {
    restoreError =
        'Saved progress could not be loaded. Please try again later.';
  }
  if (tester && restoreError == null && store.name.trim().isEmpty) {
    await store.enter('Tester');
  }
  runApp(EduLearn(store: store, restoreError: restoreError, tester: tester));
}

class EduLearn extends StatelessWidget {
  const EduLearn({
    super.key,
    required this.store,
    this.restoreError,
    this.tester = false,
  });
  final StudentStore store;
  final String? restoreError;
  final bool tester;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'EduLearn',
    debugShowCheckedModeBanner: false,
    theme: eduTheme(),
    builder: (context, child) => Container(
      color: const Color(0xFFDFE8DC),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: child,
      ),
    ),
    home: AppIntro(
      destination: (_) => tester && restoreError == null
          ? HomeScreen(store: store)
          : LoginScreen(store: store, restoreError: restoreError),
    ),
  );
}
