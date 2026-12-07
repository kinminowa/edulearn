import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsRole;
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;

import '../../core/school_time.dart';
import 'ai_quiz_dialog.dart';
import 'answer_review_dialog.dart';
import 'class_insights_panel.dart';
import 'lesson_draft_dialog.dart';
import 'portal_live_pages.dart';
import 'portal_pages.dart';
import 'portal_widgets.dart';

/// What a teacher should do when the server refuses a lesson file, or null
/// for failures that are not about the file itself.
String? lessonUploadMessage(Object? details) {
  final body = details is Map ? details : const {};
  return switch ((body['error'], body['reason'])) {
    ('unsafe_file', 'encrypted_pdf') =>
      'This PDF is password-protected or restricted. Save an unprotected copy and upload that.',
    ('unsafe_file', 'control_characters') =>
      'This text file contains hidden control characters. Save it as plain UTF-8 text and try again.',
    ('unsafe_file', 'too_complex') =>
      'This PDF is too complex to check. Export a simpler copy (for example, Print to PDF) and upload that.',
    ('unsafe_file', _) =>
      'This PDF contains scripts, attachments or interactive forms, which lessons can’t include. '
          'Export a plain copy (for example, Print to PDF) and upload that.',
    ('invalid_pdf', _) =>
      'This PDF couldn’t be read. Re-save it as a standard PDF and try again.',
    ('invalid_text', _) =>
      'Text lessons must be UTF-8. Re-save the file as UTF-8 text and try again.',
    ('invalid_file', _) => 'Choose a PDF or UTF-8 TXT file up to 10 MB.',
    ('upload_failed', _) =>
      'The manuscript could not be stored. Check your connection and try again.',
    _ => null,
  };
}

String _gameProgressStatus(Map? summary) {
  if (summary == null || summary.isEmpty) return 'Not started';
  final day = '${summary['currentDayId'] ?? ''}';
  final quarter = summary['quarter'];
  return '${quarter == null ? '' : 'Quarter $quarter · '}${day.isEmpty ? 'Day unknown' : day}\n'
      '${summary['discoveries'] ?? 0} discoveries · ${summary['explorationClues'] ?? 0} clues';
}

String _gameProgressDetails(Map? summary) {
  if (summary == null || summary.isEmpty) return 'Game not started';
  final quarters = (summary['quarterProgress'] as List? ?? const [])
      .whereType<Map>()
      .map(
        (q) => 'Q${q['quarter']}: ${q['completedDays']}/${q['totalDays']} days',
      )
      .join(' · ');
  return [
    _gameProgressStatus(summary),
    '${summary['completedDays'] ?? 0}/${summary['totalDays'] ?? 0} days',
    '${summary['xp'] ?? 0} XP · ${summary['coins'] ?? 0} coins · ${summary['collectibles'] ?? 0} collectibles',
    '${summary['explorerLessons'] ?? 0} explorer lessons',
    if (quarters.isNotEmpty) quarters,
    if (summary['characterId'] != null) 'Character: ${summary['characterId']}',
    if (summary['yearComplete'] == true) 'Year complete',
  ].join('\n');
}

/// Connected classroom workspace. The original Firebase portal remains available
/// separately until the rest of its feature migrations pass their acceptance gates.
class ConnectedTeacherPortal extends StatelessWidget {
  /// [launchUri] is the address the page was opened with. Capture it in
  /// `main()` before start-up: Flutter rewrites the URL (dropping a reset
  /// link's `#error_code=…` fragment) before this widget's state runs.
  const ConnectedTeacherPortal({super.key, this.launchUri});
  final Uri? launchUri;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'EduLearn Teacher',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    builder: TextSize.apply,
    home: _Workspace(launchUri: launchUri),
  );
}

class _Workspace extends StatefulWidget {
  const _Workspace({this.launchUri});
  final Uri? launchUri;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final email = TextEditingController(), password = TextEditingController();
  Map<String, dynamic>? data;
  String? classId, error, notice, busyLabel;
  int page = 0, generation = 0;
  bool loading = true, busy = false, refreshing = false, recovery = false;
  Timer? poll;
  bool refreshPending = false;
  StreamSubscription<dynamic>? auth;
  StreamSubscription<void>? updates, resumed;
  // Same order as the design canvas sidebar. Indexes are used below.
  static const pages = [
    'Dashboard', // 0
    'Classes', // 1
    'Stream', // 2
    'Classwork', // 3
    'Calendar', // 4
    'Submissions', // 5
    'Gradebook', // 6
    'Students', // 7
    'Analytics', // 8
    'Attendance', // 9
    'Rewards', // 10
    'Reminders', // 11
    'Reports', // 12
    'Settings', // 13
  ];
  static const icons = [
    Icons.home_outlined,
    Icons.class_outlined,
    Icons.dynamic_feed_outlined,
    Icons.assignment_outlined,
    Icons.calendar_month_outlined,
    Icons.inbox_outlined,
    Icons.grid_on_rounded,
    Icons.people_outline,
    Icons.trending_up_rounded,
    Icons.fact_check_outlined,
    Icons.star_outline_rounded,
    Icons.notifications_none_rounded,
    Icons.bar_chart_rounded,
    Icons.tune_rounded,
  ];

  /// Pages that work without a selected class.
  static const _classFree = {1, 13};
  @override
  void initState() {
    super.initState();
    auth = EdulearnBackend.client.auth.onAuthStateChange.listen((change) {
      final next = passwordRecoveryAfter(recovery, change.event);
      if (next != recovery && mounted) setState(() => recovery = next);
      if (change.event != AuthChangeEvent.passwordRecovery) refresh();
    });
    refresh();
    openRecoveryLink();
    // Safety-net poll for missed realtime events; paused while the tab is hidden, with an
    // immediate catch-up refresh when it becomes visible again.
    poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (EdulearnBackend.account != null && !busy && !refreshing && EdulearnBackend.appVisible) refresh();
    });
    resumed = EdulearnBackend.resumed.listen((_) => refresh());
  }

  @override
  void dispose() {
    poll?.cancel();
    resumed?.cancel();
    auth?.cancel();
    updates?.cancel();
    email.dispose();
    password.dispose();
    generation++;
    super.dispose();
  }

  String message(Object e) => e is BackendFailure
      ? e.message
      : e is PostgrestException && ['22023', '23514', '23505'].contains(e.code)
      ? e.message
      : e is AuthException
      ? 'Check your email and password, then try again.'
      : 'Could not complete the request. Please check your connection and try again.';
  Future<void> refresh() async {
    if (!mounted) return;
    if (refreshing) {
      refreshPending = true;
      return;
    }
    final user = EdulearnBackend.account;
    if (user == null) {
      updates?.cancel();
      updates = null;
      if (mounted) {
        setState(() {
          data = null;
          loading = false;
        });
      }
      return;
    }
    // Start listening before the snapshot: a quest completed during the read
    // must queue another read instead of waiting for the safety-net poll.
    updates ??= EdulearnBackend.changes([
      'classroom_events',
      'classes',
      'roster',
      'profiles',
      'enrollments',
    ]).listen((_) => refresh());
    final turn = ++generation;
    refreshing = true;
    try {
      final next = await EdulearnBackend.rpc('teacher_workspace');
      if (!mounted ||
          turn != generation ||
          EdulearnBackend.account?.uid != user.uid) {
        return;
      }
      setState(() {
        data = next;
        loading = false;
        error = null;
        final active = rows(
          'classes',
        ).where((c) => c['status'] == 'active').toList();
        if (!active.any((c) => c['id'] == classId)) {
          classId = active.isEmpty ? null : active.first['id'] as String;
        }
      });
    } on PostgrestException catch (e) {
      if (mounted && turn == generation) {
        setState(() {
          loading = false;
          error = e.code == '42501'
              ? 'This account is not an active teacher. Ask your administrator to check your access.'
              : message(e);
          if (e.code == '42501') data = null;
        });
      }
    } catch (e) {
      if (mounted && turn == generation) {
        setState(() {
          loading = false;
          error = message(e);
        });
      }
    } finally {
      refreshing = false;
      if (refreshPending && mounted) {
        refreshPending = false;
        unawaited(refresh());
      }
    }
  }

  List<Map<String, dynamic>> rows(String key) => ((data?[key] as List?) ?? [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();
  List<Map<String, dynamic>> selected(String key) =>
      rows(key).where((r) => r['class_id'] == classId).toList();
  Future<void> act(Future<void> Function() operation, {String? progress}) async {
    if (busy) return;
    setState(() {
      busy = true;
      busyLabel = progress;
      error = null;
    });
    try {
      await operation();
      await refresh();
    } catch (e) {
      if (mounted) {
        setState(() => error = message(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          busyLabel = null;
        });
      }
    }
  }

  Future<Map<String, String>?> fields(
    String title,
    List<String> labels, {
    Map<String, String> initial = const {},
    Set<String> multiline = const {},
  }) async {
    final controllers = {
      for (final label in labels)
        label: TextEditingController(text: initial[label]),
    };
    try {
      return await showDialog<Map<String, String>>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final label in labels)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextField(
                        controller: controllers[label],
                        minLines: multiline.contains(label) ? 5 : 1,
                        maxLines: multiline.contains(label) ? 12 : 1,
                        decoration: InputDecoration(
                          labelText: label,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, {
                for (final entry in controllers.entries)
                  entry.key: entry.value.text.trim(),
              }),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
    } finally {
      for (final c in controllers.values) {
        c.dispose();
      }
    }
  }

  Future<void> showCode(Map<String, dynamic> student) async {
    await act(() async {
      final result = await EdulearnBackend.rpc('issue_student_code', {
        'student_id': student['id'],
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Join code for ${student['name']}'),
          content: SelectableText(
            'Student number: ${result['studentNumber']}\nJoin code: ${result['code']}\n\nValid for 7 days. A new code replaces the previous code.\nJoining on another device disconnects the previous device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> textLesson([Map<String, dynamic>? lesson]) async {
    if (classId == null) return;
    final input = await fields(
      lesson == null ? 'Publish a lesson' : 'Edit lesson',
      ['Title', 'Lesson text'],
      initial: {
        'Title': '${lesson?['title'] ?? ''}',
        'Lesson text': '${lesson?['body'] ?? ''}',
      },
      multiline: {'Lesson text'},
    );
    if (input == null) return;
    await act(() async {
      await EdulearnBackend.rpc('publish_text_lesson', {
        'class_id': classId,
        'title': input['Title'],
        'body': input['Lesson text'],
        if (lesson != null) 'lesson_id': lesson['id'],
        'status': lesson?['status'] ?? 'published',
      });
    });
  }

  Future<void> uploadLesson() async {
    if (classId == null) return;
    final file = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'txt'],
      withData: true,
    );
    if (file == null || file.files.single.bytes == null) return;
    final picked = file.files.single;
    if (picked.size == 0 || picked.size > 10 * 1024 * 1024) {
      setState(() => error = 'Choose a PDF or UTF-8 TXT file up to 10 MB.');
      return;
    }
    final input = await fields(
      'Publish file lesson',
      ['Title'],
      initial: {'Title': picked.name},
    );
    if (input == null) return;
    await act(() async {
      try {
        await EdulearnBackend.client.functions.invoke(
          'lesson-api',
          body: {
            'action': 'upload',
            'classId': classId,
            'title': input['Title'],
            'contentType': picked.extension?.toLowerCase() == 'pdf'
                ? 'application/pdf'
                : 'text/plain',
            'base64': base64Encode(picked.bytes!),
          },
        ).timeout(const Duration(seconds: 75));
      } on TimeoutException {
        throw const BackendFailure(
          'upload_timeout',
          'The manuscript upload took too long. Check the manuscript list before trying again; a smaller PDF or a stronger connection may help.',
        );
      } on FunctionException catch (e) {
        final explained = lessonUploadMessage(e.details);
        if (explained != null) throw BackendFailure('upload', explained);
        rethrow;
      }
    }, progress: 'Uploading manuscript. This may take up to 75 seconds.');
  }

  Future<void> editWork(String type, [Map<String, dynamic>? work]) async {
    if (classId == null) return;
    List<Map<String, dynamic>> questions = [];
    if (work != null) {
      try {
        final result = await EdulearnBackend.rpc('get_classwork_questions', {
          'work_id': work['id'],
        });
        questions = (result['questions'] as List)
            .map((q) => Map<String, dynamic>.from(q as Map))
            .toList();
      } catch (e) {
        if (mounted) setState(() => error = message(e));
        return;
      }
    }
    if (!mounted) return;
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => WorkEditor(
        type: type,
        work: work,
        questions: questions,
        students: selected('students'),
      ),
    );
    if (input == null) return;
    await act(() async {
      await EdulearnBackend.rpc('save_classwork', {
        'class_id': classId,
        ...input,
        if (work != null) 'work_id': work['id'],
      });
    });
  }

  /// AI drafts, teacher approves: nothing is published until the teacher
  /// presses Publish inside the review dialog.
  Future<void> aiQuiz() async {
    final id = classId;
    if (id == null) return;
    final changed = await showAiQuizDialog(context, classId: id);
    if (changed == true) await refresh();
  }

  /// One upload gives a reviewed lesson and, if asked, a quiz from the same text.
  Future<void> smartLesson() async {
    final id = classId;
    if (id == null) return;
    final result = await showLessonDraftDialog(context, classId: id);
    if (result == null || !mounted) return;
    if (result.changed) await refresh();
    final draft = result.quizFromDraftId;
    if (draft != null && mounted) {
      final quiz = await showAiQuizDialog(context, classId: id, lessonDraftId: draft, lessonTitle: result.lessonTitle);
      if (quiz == true) await refresh();
    }
  }

  /// "Generate remedial quiz on weak topics": the usual AI draft → review →
  /// publish flow, pre-filled with the class's weak topics and missed items.
  Future<void> remedialQuiz(String text, String title) async {
    final id = classId;
    if (id == null) return;
    final changed = await showAiQuizDialog(context, classId: id, presetText: text, presetTitle: title);
    if (changed == true) await refresh();
  }

  Future<void> answerReviews() async {
    final id = classId;
    if (id == null) return;
    final names = {for (final s in selected('students')) '${s['id']}': '${s['name']}'};
    final changed = await showAnswerReviewDialog(context, classId: id, studentNames: names);
    if (changed == true) await refresh();
  }

  Future<void> reopen(Map<String, dynamic> work) async {
    final roster = rows(
      'students',
    ).where((s) => s['class_id'] == work['class_id']).toList();
    final student = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Reopen ${work['title']}'),
        children: [
          for (final s in roster)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, s),
              child: Text('${s['name']} · ${s['student_number']}'),
            ),
        ],
      ),
    );
    if (student == null) return;
    await act(() async {
      await EdulearnBackend.rpc('reopen_student_attempt', {
        'work_id': work['id'],
        'student_id': student['id'],
      });
    });
  }

  Future<void> review(Map<String, dynamic> submission) async {
    final input = await fields(
      'Review ${submission['student_name']}',
      ['Score (max ${submission['max_score']})', 'Feedback'],
      initial: {
        'Score (max ${submission['max_score']})':
            '${submission['score'] ?? ''}',
        'Feedback': '${submission['feedback'] ?? ''}',
      },
      multiline: {'Feedback'},
    );
    if (input == null) return;
    final score = int.tryParse(
      input['Score (max ${submission['max_score']})'] ?? '',
    );
    if (score == null ||
        score < 0 ||
        score > (submission['max_score'] as num)) {
      setState(
        () => error = 'Enter a score between 0 and ${submission['max_score']}.',
      );
      return;
    }
    await act(() async {
      await EdulearnBackend.rpc('return_submission', {
        'submission_id': submission['id'],
        'score': score,
        'feedback': input['Feedback'],
      });
    });
  }

  Future<void> announcement() async {
    if (classId == null) return;
    final input = await fields(
      'Post an announcement',
      ['Title', 'Message'],
      multiline: {'Message'},
    );
    if (input == null) return;
    await act(() async {
      await EdulearnBackend.rpc('publish_announcement', {
        'class_id': classId,
        'title': input['Title'],
        'body': input['Message'],
      });
    });
  }

  Future<void> requestClass() async {
    final input = await fields(
      'Request a class',
      ['Grade (4, 5 or 6)', 'Section', 'Subject'],
      initial: {'Grade (4, 5 or 6)': '4', 'Subject': 'Araling Panlipunan'},
    );
    if (input == null) return;
    await act(() async {
      await EdulearnBackend.rpc('request_class', {
        'grade_level': int.tryParse(input['Grade (4, 5 or 6)'] ?? ''),
        'section': input['Section'],
        'subject': input['Subject'],
      });
    });
  }

  Widget login() => Scaffold(
    body: Semantics(container: true, role: SemanticsRole.main, child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 420,
          child: DecoratedBox(
            decoration: AppDecorations.card,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: TextSizeButton(),
                  ),
                  const Center(child: _Brand(onDark: false)),
                  const SizedBox(height: 24),
                  Text(
                    recovery ? 'Set your password' : 'EduLearn Teacher',
                    style: AppText.greeting.copyWith(fontSize: 22),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    recovery
                        ? 'Choose a password with at least 8 characters.'
                        : 'Sign in with your school-approved teacher account.',
                    style: AppText.meta.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  if (!recovery)
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => signIn(),
                    decoration: InputDecoration(
                      labelText: recovery ? 'New password' : 'Password',
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        error!,
                        style: const TextStyle(color: AppColors.red),
                      ),
                    ),
                  if (notice != null && !recovery)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        notice!,
                        key: const Key('reset-notice'),
                        style: AppText.meta.copyWith(fontSize: 13),
                      ),
                    ),
                  FilledButton(
                    onPressed: busy ? null : signIn,
                    child: Text(
                      busy
                          ? 'Please wait…'
                          : recovery
                          ? 'Save password'
                          : 'Sign in',
                    ),
                  ),
                  if (!recovery)
                    TextButton(
                      onPressed: busy ? null : forgotPassword,
                      child: const Text('Forgot password?'),
                    ),
                  if (EdulearnBackend.account != null)
                    TextButton(
                      onPressed: () => EdulearnBackend.client.auth.signOut(),
                      child: const Text('Use another account'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    )),
  );
  /// Completes a reset link this page was opened from, on any device.
  Future<void> openRecoveryLink() async {
    final result = await EdulearnBackend.completeRecoveryLink(
      widget.launchUri ?? Uri.base,
    );
    if (result == null || !mounted) return;
    if (!result) setState(() => error = recoveryLinkFailedMessage);
    // Drop the one-time token from the address bar and history.
    SystemNavigator.routeInformationUpdated(uri: Uri(path: '/'), replace: true);
  }

  /// Sends a reset link back to this portal. The wording is the same whether
  /// or not the address has an account, so it reveals nothing.
  Future<void> forgotPassword() async {
    final address = email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() {
        notice = null;
        error = 'Enter your email first, then tap “Forgot password?”.';
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await EdulearnBackend.requestPasswordReset(address, '/teacher/');
      if (mounted) {
        setState(
          () => notice =
              'If $address has a teacher account, a reset link is on its way. '
              'Open the newest email on any device to choose a new password.',
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => error = e.statusCode == '429'
              ? 'Too many reset requests. Wait a few minutes, then try again.'
              : 'Could not send the reset link. Please check your connection and try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not send the reset link. Please check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signIn() async {
    if (recovery) {
      if (password.text.length < 8) {
        setState(() => error = 'Use at least 8 characters.');
        return;
      }
      await act(() async {
        await EdulearnBackend.updatePassword(password.text);
        if (mounted) setState(() => recovery = false);
        password.clear();
      });
    } else {
      await act(() async {
        await EdulearnBackend.signIn(
          email.text,
          password.text,
          role: 'teacher',
        );
        password.clear();
      });
    }
  }

  Widget empty(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Text(text, style: AppText.meta.copyWith(fontSize: 13)),
  );

  /// Rows separated by thin dividers, as in the design's card lists.
  Widget listOf(List<Widget> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const Divider(),
        items[i],
      ],
    ],
  );

  Widget dashboard() {
    final pending = selected(
      'submissions',
    ).where((s) => s['status'] == 'pending').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          children: [
            StatCard(
              icon: Icons.groups_rounded,
              tone: Tone.green,
              label: 'Students',
              value: AsyncValue.data('${selected('students').length}'),
              caption: 'Enrolled in this class',
              watermark: Icons.groups_outlined,
              onTap: () => setState(() => page = 7),
            ),
            StatCard(
              icon: Icons.menu_book_rounded,
              tone: Tone.blue,
              label: 'Lessons',
              value: AsyncValue.data(
                '${selected('lessons').where((l) => l['status'] == 'published').length}',
              ),
              caption: 'Published to students',
              watermark: Icons.menu_book_outlined,
              onTap: () => setState(() => page = 3),
            ),
            StatCard(
              icon: Icons.assignment_turned_in_rounded,
              tone: Tone.purple,
              label: 'Published work',
              value: AsyncValue.data(
                '${selected('classwork').where((w) => w['status'] == 'published').length}',
              ),
              caption: 'Quizzes and activities',
              watermark: Icons.assignment_outlined,
              onTap: () => setState(() => page = 3),
            ),
            StatCard(
              icon: Icons.description_outlined,
              tone: Tone.amber,
              label: 'To review',
              value: AsyncValue.data('$pending'),
              caption: 'Student submissions',
              watermark: Icons.description_outlined,
              onTap: () => setState(() => page = 5),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Class Communication',
          icon: Icons.campaign_outlined,
          trailing: FilledButton.icon(
            onPressed: busy || classId == null ? null : announcement,
            icon: const Icon(Icons.campaign_outlined, size: 18),
            label: const Text('Post announcement'),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'Lessons, assignments, returned grades and chapter settings use the same class as the student mobile app.',
              style: AppText.meta.copyWith(fontSize: 13),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: 'Learning Progress',
          icon: Icons.insights_rounded,
          trailing: LinkButton(
            label: 'View all students',
            onTap: () => setState(() => page = 7),
          ),
          child: studentTable(),
        ),
      ],
    );
  }

  Widget students() => SectionCard(
    title: 'Class Roster',
    icon: Icons.people_outline,
    child: studentTable(),
  );

  Widget studentTable() {
    final students = selected('students');
    if (students.isEmpty) {
      return empty(
        'Students appear after your administrator adds them to this class.',
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 44,
        dataRowMinHeight: 56,
        dataRowMaxHeight: 90,
        horizontalMargin: 0,
        columnSpacing: 32,
        dividerThickness: 1,
        headingTextStyle: AppText.meta.copyWith(fontWeight: FontWeight.w600),
        dataTextStyle: AppText.body,
        columns: const [
          DataColumn(label: Text('Student')),
          DataColumn(label: Text('Number')),
          DataColumn(label: Text('Game progress')),
          DataColumn(label: Text('Current game status')),
          DataColumn(label: Text('XP')),
          DataColumn(label: Text('Rewards')),
          DataColumn(label: Text('Lessons read')),
          DataColumn(label: Text('Access')),
        ],
        rows: [
          for (final s in students)
            DataRow(
              cells: [
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InitialsAvatar(
                        initials: initialsOf('${s['name']}'),
                        tone: toneForName('${s['name']}'),
                        size: 34,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${s['name']}',
                        style: AppText.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                DataCell(Text('${s['student_number']}')),
                DataCell(GameProgress(s['summary'] as Map?)),
                DataCell(Tooltip(
                  message: _gameProgressDetails(s['summary'] as Map?),
                  child: Text(_gameProgressStatus(s['summary'] as Map?)),
                )),
                DataCell(Text('${(s['summary'] as Map?)?['xp'] ?? 0}')),
                DataCell(Text('${(s['summary'] as Map?)?['coins'] ?? 0} coins · '
                    '${(s['summary'] as Map?)?['collectibles'] ?? 0} collectibles')),
                DataCell(Text('${s['lessonReads'] ?? 0}')),
                DataCell(
                  TextButton(
                    onPressed: busy ? null : () => showCode(s),
                    child: Text(
                      s['auth_user_id'] == null
                          ? 'Issue join code'
                          : 'Recover access',
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Lesson manuscripts card, shown on the Classwork page.
  Widget lessons() => SectionCard(
    title: 'Lesson manuscripts',
    icon: Icons.menu_book_outlined,
    child: selected('lessons').isEmpty
        ? empty(
            'Publish lesson text or a PDF/TXT manuscript for your students.',
          )
        : listOf([
            for (final l in selected('lessons'))
              ItemRow(
                icon: l['content_type'] == 'application/pdf'
                    ? Icons.picture_as_pdf_outlined
                    : Icons.menu_book_outlined,
                tone: l['content_type'] == 'application/pdf'
                    ? Tone.red
                    : Tone.green,
                title: '${l['title']}',
                subtitle: '${l['content_type']}',
                status: '${l['status']}',
                actions: [
                  if (l['storage_path'] == null)
                    TextButton(
                      onPressed: busy ? null : () => textLesson(l),
                      child: const Text('Edit'),
                    ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => act(() async {
                            await EdulearnBackend.rpc('set_lesson_status', {
                              'lesson_id': l['id'],
                              'status': l['status'] == 'published'
                                  ? 'draft'
                                  : 'published',
                            });
                          }),
                    child: Text(
                      l['status'] == 'published' ? 'Unpublish' : 'Publish',
                    ),
                  ),
                ],
              ),
          ]),
  );

  /// Lessons and assessments together, as in the design's Classwork page.
  Widget classwork() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.icon(
            onPressed: busy || classId == null ? null : () => editWork('quiz'),
            icon: const Icon(Icons.quiz_outlined, size: 18),
            label: const Text('Create quiz'),
          ),
          FilledButton.tonalIcon(
            onPressed: busy || classId == null ? null : aiQuiz,
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('Generate quiz with AI'),
          ),
          OutlinedButton(
            onPressed: busy || classId == null
                ? null
                : () => editWork('activity'),
            child: const Text('Create text activity'),
          ),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : () => textLesson(),
            icon: const Icon(Icons.edit_note, size: 18),
            label: const Text('Write lesson'),
          ),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : uploadLesson,
            icon: const Icon(Icons.upload_file, size: 18),
            label: const Text('Upload PDF / TXT'),
          ),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : smartLesson,
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('Smart lesson upload'),
          ),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : answerReviews,
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('AI-checked answers'),
          ),
        ],
      ),
      const SizedBox(height: 20),
      SectionCard(
        title: 'Assessments',
        icon: Icons.assignment_outlined,
        child: selected('classwork').isEmpty
            ? empty(
                'Create an assessment. Published work appears in the mobile Classroom.',
              )
            : listOf([
                for (final w in selected('classwork'))
                  ItemRow(
                    icon: w['type'] == 'quiz'
                        ? Icons.quiz_outlined
                        : Icons.edit_note,
                    tone: w['type'] == 'quiz' ? Tone.blue : Tone.purple,
                    title: '${w['title']}',
                    subtitle: '${w['type']} · ${w['points']} points',
                    status: '${w['status']}',
                    actions: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => editWork('${w['type']}', w),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => reopen(w),
                        child: const Text('Reopen attempt'),
                      ),
                    ],
                  ),
              ]),
      ),
      const SizedBox(height: 20),
      lessons(),
    ],
  );
  Widget submissions() => SectionCard(
    title: 'Submissions',
    icon: Icons.grading_outlined,
    child: selected('submissions').isEmpty
        ? empty('Student submissions appear here automatically.')
        : listOf([
            for (final s in selected('submissions'))
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ItemRow(
                    leading: InitialsAvatar(
                      initials: initialsOf('${s['student_name']}'),
                      tone: toneForName('${s['student_name']}'),
                      size: 40,
                    ),
                    title: '${s['student_name']} · ${s['title']}',
                    subtitle:
                        '${s['score'] ?? 'Ungraded'}/${s['max_score']} · ${s['attempt_count']} attempt(s)',
                    status: '${s['status']}',
                    actions: [
                      FilledButton(
                        onPressed: busy ? null : () => review(s),
                        child: const Text('Review / return'),
                      ),
                    ],
                  ),
                  if ((s['text_response'] as String?)?.isNotEmpty == true)
                    Container(
                      margin: const EdgeInsets.fromLTRB(54, 0, 0, 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.chip,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        '${s['text_response']}',
                        style: AppText.body,
                      ),
                    ),
                  if ((s['feedback'] as String?)?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(54, 0, 0, 12),
                      child: Text(
                        'Feedback: ${s['feedback']}',
                        style: AppText.meta.copyWith(fontSize: 13),
                      ),
                    ),
                ],
              ),
          ]),
  );
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null || recovery) return login();
    final name = '${data!['profile']['display_name']}';
    final active = rows('classes').where((c) => c['status'] == 'active');
    final classNames = {
      for (final c in active)
        c['id'] as String: 'Grade ${c['grade_level']} – ${c['section']}',
    };
    final controls = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (classNames.isNotEmpty)
          Tooltip(
            message: 'Changes every page to the selected class',
            child: FilterDropdown<String?>(
              value: classNames.containsKey(classId) ? classId : null,
              options: [
                if (!classNames.containsKey(classId)) null,
                ...classNames.keys,
              ],
              icon: Icons.groups_outlined,
              minWidth: 220,
              labelOf: (id) => classNames[id] ?? 'Choose a class',
              onChanged: (id) {
                if (id != null) setState(() => classId = id);
              },
            ),
          ),
        const TextSizeButton(),
        OutlinedButton.icon(
          onPressed: busy ? null : refresh,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Refresh'),
        ),
        TextButton(
          onPressed: busy ? null : requestClass,
          child: const Text('Request a class'),
        ),
      ],
    );
    return DashboardShell(
      workspace: 'EduLearn Teacher',
      section: pages[page],
      initiallyExpanded: true,
      preferenceKey:
          'edulearn.supabase.teacher.${EdulearnBackend.account?.uid}.navigation',
      navigationBuilder: (context, close) => _Sidebar(
        pages: pages,
        icons: icons,
        current: page,
        teacherName: name,
        photoPath: data!['profile']['photo_path'] as String?,
        badges: {
          5: selected(
            'submissions',
          ).where((s) => s['status'] == 'pending').length,
        },
        onSelect: (i) {
          setState(() => page = i);
          close();
        },
        onSignOut: () => EdulearnBackend.client.auth.signOut(),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final pad = box.maxWidth < 600 ? 16.0 : 32.0;
          // Enlarged text (up to 200%, WCAG 1.4.4) needs proportionally more room before the
          // header and its controls can share one row.
          final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
          final sideBySide = box.maxWidth >= 900 * textScale;
          final header = _PageHeader(
            title: page == 0
                ? '${_greeting(DateTime.now())}, $name'
                : pages[page],
            subtitle: _subtitles[page],
            greeting: page == 0,
          );
          return ListView(
            padding: EdgeInsets.fromLTRB(pad, 24, pad, 40),
            children: [
              if (!sideBySide) ...[
                header,
                const SizedBox(height: 16),
                controls,
              ] else
                Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 16),
                    controls,
                  ],
                ),
              const SizedBox(height: 20),
              if (busy) ...[
                const LinearProgressIndicator(),
                if (busyLabel != null) ...[
                  const SizedBox(height: 8),
                  Text(busyLabel!, style: AppText.meta),
                ],
                const SizedBox(height: 12),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    error!,
                    style: const TextStyle(color: AppColors.red),
                  ),
                ),
              if (classId == null && !_classFree.contains(page))
                DecoratedBox(
                  decoration: AppDecorations.card,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: empty(
                      'No active class has been assigned. Request one or ask your administrator.',
                    ),
                  ),
                )
              else
                currentPage(name),
            ],
          );
        },
      ),
    );
  }

  Widget currentPage(String name) {
    final current = rows(
      'classes',
    ).firstWhere((c) => c['id'] == classId, orElse: () => <String, dynamic>{});
    final className = current.isEmpty ? '' : classNameOf(current);
    return switch (page) {
      0 => dashboard(),
      1 => ClassesPage(
        classes: rows('classes'),
        students: rows('students'),
        lessons: rows('lessons'),
        classwork: rows('classwork'),
        selectedId: classId,
        busy: busy,
        onRequest: requestClass,
        onOpen: (id) => setState(() {
          classId = id;
          page = 0;
        }),
      ),
      2 => StreamPage(
        classData: current,
        classwork: selected('classwork'),
        revision: data,
        busy: busy,
        onPost: announcement,
      ),
      3 => classwork(),
      4 => CalendarPage(classwork: selected('classwork')),
      5 => submissions(),
      6 => GradebookPage(
        className: className,
        students: selected('students'),
        classwork: selected('classwork'),
        submissions: selected('submissions'),
      ),
      7 => students(),
      8 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (classId != null)
            ClassInsightsPanel(
              key: ValueKey('insights-$classId'),
              classId: classId!,
              onRemedialQuiz: (text, title) => remedialQuiz(text, title),
            ),
          const SizedBox(height: 20),
          AnalyticsPage(
            students: selected('students'),
            classwork: selected('classwork'),
            submissions: selected('submissions'),
            onNavigate: (i) => setState(() => page = i),
          ),
        ],
      ),
      9 => AttendancePage(
        key: ValueKey('attendance-$classId'),
        className: className,
        errorText: message,
        loadSheet: (day) => EdulearnBackend.rpc('attendance_sheet', {
          'target_class': classId,
          'target_day': day,
        }),
        saveSheet: (day, records) => EdulearnBackend.rpc('save_attendance', {
          'target_class': classId,
          'target_day': day,
          'records': records,
        }),
        confirmAll: (day) async => ((await EdulearnBackend.rpc('confirm_attendance', {
          'target_class': classId,
          'target_day': day,
        }))['confirmed'] as num).toInt(),
        revision: data,
      ),
      10 => RewardsPage(students: selected('students')),
      11 => RemindersPage(
        key: ValueKey('reminders-$classId'),
        students: selected('students'),
        classwork: selected('classwork'),
        submissions: selected('submissions'),
        revision: data,
        errorText: message,
        loadHistory: () async => [
          for (final r
              in await EdulearnBackend.client
                  .from('reminders')
                  .select('id,student_id,work_id,message,created_at')
                  .eq('class_id', classId!)
                  .order('created_at', ascending: false)
                  .limit(100))
            Map<String, dynamic>.from(r),
        ],
        send: (ids, text, work) async {
          final result = await EdulearnBackend.rpc('send_reminder', {
            'target_class': classId,
            'students': ids,
            'message': text,
            'work': work,
          });
          await refresh();
          return (result['sent'] as num).toInt();
        },
      ),
      12 => ReportsPage(
        className: className,
        students: selected('students'),
        lessons: selected('lessons'),
        classwork: selected('classwork'),
        submissions: selected('submissions'),
      ),
      _ => SettingsPage(
        displayName: name,
        email: EdulearnBackend.account?.email,
        busy: busy,
        onProfileChanged: refresh,
        onSignOut: () => EdulearnBackend.client.auth.signOut(),
        onChangePassword: (password) async {
          var ok = false;
          await act(() async {
            await EdulearnBackend.updatePassword(password);
            ok = true;
          });
          return ok;
        },
      ),
    };
  }

  static const _subtitles = [
    "Here's what's happening in your class today.",
    'Your Araling Panlipunan sections for this school year.',
    'Announcements your students see in the app.',
    'Lesson manuscripts, quizzes and activities.',
    'Due dates for quizzes and activities.',
    'Review work, then return grades and feedback.',
    'Scores per assessment with DepEd descriptors.',
    'Track game progress and manage student access.',
    'How your class is learning in the game and on assessments.',
    'Pre-filled from students’ app activity. Review, adjust and save.',
    'XP, coins and collectibles students earned in the app.',
    'One-way reminders students see pinned in their app Classroom.',
    'Class progress reports to share with school heads and parents.',
    'Your account and password.',
  ];
}

String _greeting(DateTime now) => now.hour < 12
    ? 'Good morning'
    : now.hour < 18
    ? 'Good afternoon'
    : 'Good evening';

/// EduLearn logo: gold cap with the wordmark beneath it.
class _Brand extends StatelessWidget {
  const _Brand({this.onDark = true});
  final bool onDark;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (onDark)
        const Icon(Icons.school_rounded, color: AppColors.gold, size: 56)
      else
        Container(
          width: 76,
          height: 76,
          decoration: const BoxDecoration(
            color: AppColors.sidebar,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.school_rounded,
            color: AppColors.gold,
            size: 44,
          ),
        ),
      const SizedBox(height: 6),
      // A logo word: shrink to fit the sidebar rather than break mid-word at large text sizes.
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'EDULEARN',
          maxLines: 1,
          style: AppTheme.font(
            size: 21,
            weight: FontWeight.w700,
            color: onDark ? AppColors.gold : AppColors.sidebar,
          ).copyWith(letterSpacing: 0.5, height: 1.1),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        'TEACHER DASHBOARD',
        style: AppTheme.font(
          size: 10,
          weight: FontWeight.w600,
          color: onDark ? AppColors.gold : AppColors.amber,
        ).copyWith(letterSpacing: 1),
      ),
    ],
  );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.pages,
    required this.icons,
    required this.current,
    required this.teacherName,
    required this.onSelect,
    required this.onSignOut,
    this.photoPath,
    this.badges = const {},
  });

  /// Profile photo path from the live workspace data; the avatar re-resolves it
  /// whenever it changes, so a new photo appears without reloading.
  final String? photoPath;
  final List<String> pages;
  final List<IconData> icons;
  final int current;
  final String teacherName;
  final ValueChanged<int> onSelect;
  final VoidCallback onSignOut;

  /// Counts shown beside a page, e.g. submissions waiting for review.
  final Map<int, int> badges;

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.sidebar,
    padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Brand(),
        const SizedBox(height: 22),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (var i = 0; i < pages.length; i++)
                _NavItem(
                  icon: icons[i],
                  label: pages[i],
                  selected: i == current,
                  badge: badges[i] ?? 0,
                  onTap: () => onSelect(i),
                ),
            ],
          ),
        ),
        const Divider(color: Color(0x29FFFFFF), height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Row(
            children: [
              StaffAvatar(
                initials: initialsOf(teacherName),
                photoPath: photoPath,
                resolve: (path) => EdulearnMedia.viewUrl('staff-media', path),
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      teacherName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Text(
                      'Teacher',
                      style: TextStyle(
                        color: AppColors.sidebarMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        _NavItem(
          icon: Icons.logout_rounded,
          label: 'Sign out',
          selected: false,
          onTap: onSignOut,
        ),
      ],
    ),
  );
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : AppColors.sidebarText;
    // Its own semantics node: without `container`, the button and selected flags would
    // attach to the surrounding "Main navigation" region instead of this item.
    return Semantics(
      container: true,
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Material(
          color: selected ? AppColors.sidebarActive : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            hoverColor: Colors.white.withValues(alpha: 0.06),
            focusColor: AppColors.gold.withValues(alpha: .35),
            // At least 40 px, growing with enlarged text so a wrapped label is never clipped.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (badge > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badge',
                          semanticsLabel: '$badge waiting',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.subtitle,
    this.greeting = false,
  });
  final String title, subtitle;
  final bool greeting;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (greeting) ...[
        Icon(
          DateTime.now().hour < 18
              ? Icons.wb_sunny_rounded
              : Icons.nights_stay_rounded,
          color: AppColors.gold,
          size: 44,
        ),
        const SizedBox(width: 14),
      ],
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: AppText.greeting),
            const SizedBox(height: 2),
            Text(subtitle, style: AppText.meta.copyWith(fontSize: 13)),
          ],
        ),
      ),
    ],
  );
}

class _Question {
  _Question([Map<String, dynamic>? q])
    : id = '${q?['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      type = '${q?['type'] ?? 'multipleChoice'}',
      text = TextEditingController(text: q?['text'] as String?),
      answer = TextEditingController(text: q?['answer'] as String?),
      points = TextEditingController(text: '${q?['points'] ?? 1}'),
      correct = q?['correctIndex'] as int? ?? 0,
      choices = List.generate(
        4,
        (i) => TextEditingController(
          text: (q?['choices'] as List?)?.elementAtOrNull(i)?.toString() ?? '',
        ),
      );
  final String id;
  String type;
  final TextEditingController text, answer, points;
  int correct;
  final List<TextEditingController> choices;
  Map<String, dynamic> json() => {
    'id': id,
    'text': text.text.trim(),
    'type': type,
    'points': int.tryParse(points.text) ?? 0,
    'choices': type == 'shortAnswer'
        ? []
        : type == 'trueFalse'
        ? ['Tama', 'Mali']
        : choices.map((c) => c.text.trim()).toList(),
    'correctIndex': correct,
    'answer': answer.text.trim(),
  };
  void dispose() {
    text.dispose();
    answer.dispose();
    points.dispose();
    for (final c in choices) {
      c.dispose();
    }
  }
}

class WorkEditor extends StatefulWidget {
  const WorkEditor({
    super.key,
    required this.type,
    this.work,
    required this.questions,
    required this.students,
  });
  final List<Map<String, dynamic>> students;
  final String type;
  final Map<String, dynamic>? work;
  final List<Map<String, dynamic>> questions;
  @override
  State<WorkEditor> createState() => _WorkEditorState();
}

class _WorkEditorState extends State<WorkEditor> {
  late final title = TextEditingController(
    text: widget.work?['title'] as String?,
  );
  late final instructions = TextEditingController(
    text: (widget.work?['config'] as Map?)?['instructions'] as String?,
  );
  /// The deadline as a UTC instant, chosen with date and time pickers in
  /// school time (Philippines). Null means no due date.
  late DateTime? dueUtc = widget.work == null
      ? () {
          final day = SchoolTime.today().add(const Duration(days: 7));
          return SchoolTime.toUtc(day.year, day.month, day.day, 23, 59);
        }()
      : widget.work!['due_at'] == null
      ? null
      : DateTime.tryParse(widget.work!['due_at'] as String)?.toUtc();

  Future<void> pickDueDate() async {
    final today = SchoolTime.today();
    final current = SchoolTime.wallClock(dueUtc ?? SchoolTime.toUtc(today.year, today.month, today.day, 23, 59));
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 2, 12, 31),
      helpText: 'Due date (${SchoolTime.label})',
    );
    if (picked == null) return;
    setState(() => dueUtc = SchoolTime.toUtc(picked.year, picked.month, picked.day, current.hour, current.minute));
  }

  Future<void> pickDueTime() async {
    final today = SchoolTime.today();
    final current = SchoolTime.wallClock(dueUtc ?? SchoolTime.toUtc(today.year, today.month, today.day, 23, 59));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
      helpText: 'Due time (${SchoolTime.label})',
    );
    if (picked == null) return;
    setState(() => dueUtc = SchoolTime.toUtc(current.year, current.month, current.day, picked.hour, picked.minute));
  }
  late final minutes = TextEditingController(
    text: '${(widget.work?['config'] as Map?)?['timeLimitMinutes'] ?? ''}',
  );
  late final attempts = TextEditingController(
    text: '${(widget.work?['config'] as Map?)?['attempts'] ?? 1}',
  );
  late List<_Question> questions =
      widget.questions.isEmpty && widget.type != 'activity'
      ? [_Question()]
      : widget.questions.map(_Question.new).toList();
  late String status = widget.work?['status'] as String? ?? 'published';
  late final Set<String> originalAudience = {
    for (final id
        in ((widget.work?['config'] as Map?)?['assignedStudentIds'] as List? ??
            []))
      id.toString(),
  };
  late final Set<String> assignedStudentIds = originalAudience.intersection({
    for (final student in widget.students) '${student['id']}',
  });
  late bool selectedOnly = originalAudience.isNotEmpty;
  late bool allowLate = (widget.work?['config'] as Map?)?['allowLate'] == true;
  late bool immediate =
      (widget.work?['config'] as Map?)?['showScoreImmediately'] != false;
  late bool shuffleQ =
      (widget.work?['config'] as Map?)?['shuffleQuestions'] == true;
  late bool shuffleC =
      (widget.work?['config'] as Map?)?['shuffleChoices'] == true;
  String? error;
  @override
  void dispose() {
    for (final c in [title, instructions, minutes, attempts]) {
      c.dispose();
    }
    for (final q in questions) {
      q.dispose();
    }
    super.dispose();
  }

  void save() {
    if (title.text.trim().isEmpty) {
      setState(() => error = 'Enter a title.');
      return;
    }
    if (selectedOnly && assignedStudentIds.isEmpty) {
      setState(() => error = 'Select at least one student.');
      return;
    }
    Navigator.pop(context, {
      'title': title.text.trim(),
      'type': widget.type,
      'status': status,
      'due_at': dueUtc?.toIso8601String(),
      'config': {
        ...(widget.work?['config'] as Map? ?? {}),
        'instructions': instructions.text.trim(),
        'description': instructions.text.trim(),
        'attempts': int.tryParse(attempts.text) ?? 1,
        'timeLimitMinutes': int.tryParse(minutes.text),
        'allowLate': allowLate,
        'autoGrade': widget.type != 'activity',
        'showScoreImmediately': immediate,
        'shuffleQuestions': shuffleQ,
        'shuffleChoices': shuffleC,
        'assignedStudentIds': selectedOnly
            ? assignedStudentIds.toList()
            : <String>[],
      },
      'questions': questions.map((q) => q.json()).toList(),
    });
  }

  Widget field(
    TextEditingController controller,
    String label, {
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: controller,
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 850,
        maxHeight: MediaQuery.sizeOf(context).height - 48,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${widget.work == null ? 'Create' : 'Edit'} ${widget.type}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field(title, 'Title'),
                  SwitchListTile(
                    title: const Text('Assign to selected students'),
                    value: selectedOnly,
                    onChanged: (value) => setState(() => selectedOnly = value),
                  ),
                  if (originalAudience
                      .difference(assignedStudentIds)
                      .isNotEmpty)
                    const Text(
                      'Some previously assigned students are no longer selected. Review the recipients before saving.',
                    ),
                  if (selectedOnly)
                    for (final student in widget.students)
                      CheckboxListTile(
                        title: Text(
                          '${student['name']} · ${student['student_number']}',
                        ),
                        value: assignedStudentIds.contains('${student['id']}'),
                        onChanged: (checked) => setState(() {
                          if (checked == true) {
                            assignedStudentIds.add('${student['id']}');
                          } else {
                            assignedStudentIds.remove('${student['id']}');
                          }
                        }),
                      ),
                  field(instructions, 'Instructions', lines: 3),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Due (${SchoolTime.label})',
                        border: OutlineInputBorder(),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('due-date'),
                            onPressed: pickDueDate,
                            icon: const Icon(Icons.calendar_today_outlined, size: 18),
                            label: Text(dueUtc == null ? 'Choose a date' : SchoolTime.formatDate(dueUtc!)),
                          ),
                          if (dueUtc != null)
                            OutlinedButton.icon(
                              key: const Key('due-time'),
                              onPressed: pickDueTime,
                              icon: const Icon(Icons.schedule_outlined, size: 18),
                              label: Text(SchoolTime.formatTime(dueUtc!)),
                            ),
                          if (dueUtc != null)
                            TextButton(
                              onPressed: () => setState(() => dueUtc = null),
                              child: const Text('No due date'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    items: [
                      for (final s in ['draft', 'published', 'closed'])
                        DropdownMenuItem(value: s, child: Text(s)),
                    ],
                    onChanged: (s) => setState(() => status = s!),
                    decoration: const InputDecoration(labelText: 'Status'),
                  ),
                  SwitchListTile(
                    value: allowLate,
                    onChanged: (v) => setState(() => allowLate = v),
                    title: const Text('Allow late submissions'),
                  ),
                  if (widget.type != 'activity') ...[
                    Row(
                      children: [
                        Expanded(
                          child: field(attempts, 'Allowed attempts (1–20)'),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: field(
                            minutes,
                            'Time limit in minutes (optional)',
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      value: immediate,
                      onChanged: (v) => setState(() => immediate = v),
                      title: const Text('Show score immediately'),
                    ),
                    SwitchListTile(
                      value: shuffleQ,
                      onChanged: (v) => setState(() => shuffleQ = v),
                      title: const Text('Shuffle question order'),
                    ),
                    SwitchListTile(
                      value: shuffleC,
                      onChanged: (v) => setState(() => shuffleC = v),
                      title: const Text('Shuffle answer choices'),
                    ),
                    for (var i = 0; i < questions.length; i++)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Text('Question ${i + 1}'),
                                  const Spacer(),
                                  IconButton(
                                    onPressed: questions.length < 2
                                        ? null
                                        : () {
                                            final q = questions[i];
                                            setState(
                                              () => questions.removeAt(i),
                                            );
                                            q.dispose();
                                          },
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                              field(questions[i].text, 'Question'),
                              DropdownButtonFormField<String>(
                                key: ValueKey(
                                  '${questions[i].id}.${questions[i].type}',
                                ),
                                initialValue: questions[i].type,
                                items: const [
                                  DropdownMenuItem(
                                    value: 'multipleChoice',
                                    child: Text('Multiple choice'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'trueFalse',
                                    child: Text('True / false'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'shortAnswer',
                                    child: Text('Short answer'),
                                  ),
                                ],
                                onChanged: (v) => setState(() {
                                  questions[i].type = v!;
                                  questions[i].correct = 0;
                                }),
                                decoration: const InputDecoration(
                                  labelText: 'Question type',
                                ),
                              ),
                              const SizedBox(height: 14),
                              field(questions[i].points, 'Points'),
                              if (questions[i].type == 'shortAnswer')
                                field(questions[i].answer, 'Accepted answer')
                              else
                                RadioGroup<int>(
                                  groupValue: questions[i].correct,
                                  onChanged: (v) =>
                                      setState(() => questions[i].correct = v!),
                                  child: Column(
                                    children: [
                                      for (
                                        var n = 0;
                                        n <
                                            (questions[i].type == 'trueFalse'
                                                ? 2
                                                : 4);
                                        n++
                                      )
                                        Row(
                                          children: [
                                            Radio<int>(value: n),
                                            Expanded(
                                              child:
                                                  questions[i].type ==
                                                      'trueFalse'
                                                  ? Text(
                                                      n == 0 ? 'Tama' : 'Mali',
                                                    )
                                                  : field(
                                                      questions[i].choices[n],
                                                      'Choice ${n + 1}',
                                                    ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: questions.length >= 100
                          ? null
                          : () => setState(() => questions.add(_Question())),
                      icon: const Icon(Icons.add),
                      label: const Text('Add question'),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Changing questions invalidates started attempts. Use Reopen attempt to let a student start again.',
                      ),
                    ),
                  ],
                  if (error != null)
                    Text(error!, style: const TextStyle(color: AppColors.red)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                FilledButton(onPressed: save, child: const Text('Save work')),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
