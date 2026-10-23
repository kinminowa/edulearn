import 'dart:async';
import 'dart:convert';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Connected classroom workspace. The original Firebase portal remains available
/// separately until the rest of its feature migrations pass their acceptance gates.
class ConnectedTeacherPortal extends StatelessWidget {
  const ConnectedTeacherPortal({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'EduLearn Teacher',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: const _Workspace(),
  );
}

class _Workspace extends StatefulWidget {
  const _Workspace();
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final email = TextEditingController(), password = TextEditingController();
  Map<String, dynamic>? data;
  String? classId, error;
  int page = 0, generation = 0;
  bool loading = true, busy = false, refreshing = false, recovery = false;
  Timer? poll;
  StreamSubscription<dynamic>? auth;
  StreamSubscription<void>? updates;
  static const pages = [
    'Dashboard',
    'Lessons',
    'Classwork',
    'Students',
    'Submissions',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.menu_book_outlined,
    Icons.assignment_outlined,
    Icons.people_outline,
    Icons.grading_outlined,
  ];
  @override
  void initState() {
    super.initState();
    auth = EdulearnBackend.client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.passwordRecovery) {
        if (mounted) setState(() => recovery = true);
      } else {
        refresh();
      }
    });
    refresh();
    poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (EdulearnBackend.account != null && !busy && !refreshing) refresh();
    });
  }

  @override
  void dispose() {
    poll?.cancel();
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
    if (refreshing) return;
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
      updates ??= EdulearnBackend.changes([
        'classroom_events',
        'classes',
        'roster',
        'profiles',
        'enrollments',
      ]).listen((_) => refresh());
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
    }
  }

  List<Map<String, dynamic>> rows(String key) => ((data?[key] as List?) ?? [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();
  List<Map<String, dynamic>> selected(String key) =>
      rows(key).where((r) => r['class_id'] == classId).toList();
  Future<void> act(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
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
      );
    });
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
      builder: (_) => _WorkEditor(type: type, work: work, questions: questions),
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
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 420,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.school, size: 52, color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    recovery ? 'Set your password' : 'EduLearn Teacher',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    recovery
                        ? 'Choose a password with at least 8 characters.'
                        : 'Sign in with your school-approved teacher account.',
                  ),
                  const SizedBox(height: 24),
                  if (!recovery)
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => signIn(),
                    decoration: InputDecoration(
                      labelText: recovery ? 'New password' : 'Password',
                      border: const OutlineInputBorder(),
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
    ),
  );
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

  Widget empty(String text) =>
      Padding(padding: const EdgeInsets.all(28), child: Text(text));
  Widget dashboard() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          _Metric('Students', selected('students').length),
          _Metric(
            'Lessons',
            selected('lessons').where((l) => l['status'] == 'published').length,
          ),
          _Metric(
            'Published work',
            selected(
              'classwork',
            ).where((w) => w['status'] == 'published').length,
          ),
          _Metric(
            'To review',
            selected(
              'submissions',
            ).where((s) => s['status'] == 'pending').length,
          ),
        ],
      ),
      const SizedBox(height: 24),
      Row(
        children: [
          Text(
            'Class communication',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Spacer(),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : announcement,
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Post announcement'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Text(
        'Lessons, assignments, returned grades and chapter settings use the same class as the student mobile app.',
      ),
      const SizedBox(height: 24),
      Text('Learning progress', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      students(),
    ],
  );
  Widget students() {
    final students = selected('students');
    if (students.isEmpty) {
      return empty(
        'Students appear after your administrator adds them to this class.',
      );
    }
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Student')),
            DataColumn(label: Text('Number')),
            DataColumn(label: Text('Game progress')),
            DataColumn(label: Text('XP')),
            DataColumn(label: Text('Lessons read')),
            DataColumn(label: Text('Access')),
          ],
          rows: [
            for (final s in students)
              DataRow(
                cells: [
                  DataCell(Text('${s['name']}')),
                  DataCell(Text('${s['student_number']}')),
                  DataCell(
                    Text(
                      (s['summary'] as Map?)?.isNotEmpty == true
                          ? '${s['summary']['completedDays']}/${s['summary']['totalDays']} days'
                          : 'Not started',
                    ),
                  ),
                  DataCell(Text('${(s['summary'] as Map?)?['xp'] ?? 0}')),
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
      ),
    );
  }

  Widget lessons() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.icon(
            onPressed: busy || classId == null ? null : () => textLesson(),
            icon: const Icon(Icons.edit_note),
            label: const Text('Write lesson'),
          ),
          OutlinedButton.icon(
            onPressed: busy || classId == null ? null : uploadLesson,
            icon: const Icon(Icons.upload_file),
            label: const Text('Upload PDF / TXT'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (selected('lessons').isEmpty)
        empty('Publish lesson text or a PDF/TXT manuscript for your students.'),
      for (final l in selected('lessons'))
        Card(
          child: ListTile(
            leading: Icon(
              l['content_type'] == 'application/pdf'
                  ? Icons.picture_as_pdf_outlined
                  : Icons.menu_book_outlined,
            ),
            title: Text('${l['title']}'),
            subtitle: Text('${l['status']} · ${l['content_type']}'),
            trailing: Wrap(
              spacing: 8,
              children: [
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
          ),
        ),
    ],
  );
  Widget classwork() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton.icon(
            onPressed: busy || classId == null ? null : () => editWork('quiz'),
            icon: const Icon(Icons.quiz_outlined),
            label: const Text('Create quiz'),
          ),
          OutlinedButton(
            onPressed: busy || classId == null
                ? null
                : () => editWork('activity'),
            child: const Text('Create text activity'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (selected('classwork').isEmpty)
        empty(
          'Create an assessment. Published work appears in the mobile Classroom.',
        ),
      for (final w in selected('classwork'))
        Card(
          child: ListTile(
            title: Text('${w['title']}'),
            subtitle: Text(
              '${w['status']} · ${w['type']} · ${w['points']} points',
            ),
            trailing: Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: busy ? null : () => editWork('${w['type']}', w),
                  child: const Text('Edit'),
                ),
                TextButton(
                  onPressed: busy ? null : () => reopen(w),
                  child: const Text('Reopen attempt'),
                ),
              ],
            ),
          ),
        ),
    ],
  );
  Widget submissions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (selected('submissions').isEmpty)
        empty('Student submissions appear here automatically.'),
      for (final s in selected('submissions'))
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${s['student_name']} · ${s['title']}'),
                  subtitle: Text(
                    '${s['status']} · ${s['score'] ?? 'Ungraded'}/${s['max_score']} · ${s['attempt_count']} attempt(s)',
                  ),
                  trailing: FilledButton(
                    onPressed: busy ? null : () => review(s),
                    child: const Text('Review / return'),
                  ),
                ),
                if ((s['text_response'] as String?)?.isNotEmpty == true)
                  SelectableText('${s['text_response']}'),
                if ((s['feedback'] as String?)?.isNotEmpty == true)
                  Text('Feedback: ${s['feedback']}'),
              ],
            ),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null || recovery) return login();
    return DashboardShell(
      workspace: 'EduLearn Teacher',
      section: pages[page],
      preferenceKey:
          'edulearn.supabase.teacher.${EdulearnBackend.account?.uid}.navigation',
      navigationBuilder: (context, close) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'EduLearn',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (var i = 0; i < pages.length; i++)
            ListTile(
              selected: page == i,
              selectedTileColor: Colors.white.withValues(alpha: .14),
              leading: Icon(icons[i], color: Colors.white),
              title: Text(
                pages[i],
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                setState(() => page = i);
                close();
              },
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '${data!['profile']['display_name']}',
              style: const TextStyle(color: Colors.white),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.white),
            title: const Text(
              'Sign out',
              style: TextStyle(color: Colors.white),
            ),
            onTap: () => EdulearnBackend.client.auth.signOut(),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: DropdownButtonFormField<String>(
                  key: ValueKey(classId),
                  initialValue: classId,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in rows(
                      'classes',
                    ).where((c) => c['status'] == 'active'))
                      DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text(
                          'Grade ${c['grade_level']} – ${c['section']}',
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() => classId = id),
                ),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
              TextButton(
                onPressed: busy ? null : requestClass,
                child: const Text('Request a class'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(error!, style: const TextStyle(color: AppColors.red)),
            ),
          if (classId == null)
            empty(
              'No active class has been assigned. Request one or ask your administrator.',
            )
          else
            switch (page) {
              0 => dashboard(),
              1 => lessons(),
              2 => classwork(),
              3 => students(),
              _ => submissions(),
            },
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(label),
          ],
        ),
      ),
    ),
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

class _WorkEditor extends StatefulWidget {
  const _WorkEditor({required this.type, this.work, required this.questions});
  final String type;
  final Map<String, dynamic>? work;
  final List<Map<String, dynamic>> questions;
  @override
  State<_WorkEditor> createState() => _WorkEditorState();
}

class _WorkEditorState extends State<_WorkEditor> {
  late final title = TextEditingController(
    text: widget.work?['title'] as String?,
  );
  late final instructions = TextEditingController(
    text: (widget.work?['config'] as Map?)?['instructions'] as String?,
  );
  late final due = TextEditingController(
    text: widget.work?['due_at'] == null
        ? DateTime.now()
              .add(const Duration(days: 7))
              .toIso8601String()
              .substring(0, 16)
        : DateTime.parse(
            widget.work!['due_at'] as String,
          ).toLocal().toIso8601String().substring(0, 16),
  );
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
    for (final c in [title, instructions, due, minutes, attempts]) {
      c.dispose();
    }
    for (final q in questions) {
      q.dispose();
    }
    super.dispose();
  }

  void save() {
    final dueAt = due.text.trim().isEmpty
        ? null
        : DateTime.tryParse(due.text.trim());
    if (title.text.trim().isEmpty ||
        (due.text.trim().isNotEmpty && dueAt == null)) {
      setState(() => error = 'Enter a title and a valid due date/time.');
      return;
    }
    Navigator.pop(context, {
      'title': title.text.trim(),
      'type': widget.type,
      'status': status,
      'due_at': dueAt?.toUtc().toIso8601String(),
      'config': {
        'instructions': instructions.text.trim(),
        'description': instructions.text.trim(),
        'attempts': int.tryParse(attempts.text) ?? 1,
        'timeLimitMinutes': int.tryParse(minutes.text),
        'allowLate': allowLate,
        'autoGrade': widget.type != 'activity',
        'showScoreImmediately': immediate,
        'shuffleQuestions': shuffleQ,
        'shuffleChoices': shuffleC,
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
                  field(instructions, 'Instructions', lines: 3),
                  field(
                    due,
                    'Due date/time (your local time, YYYY-MM-DDTHH:MM)',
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
