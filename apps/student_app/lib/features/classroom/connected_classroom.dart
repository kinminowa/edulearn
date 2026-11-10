import 'dart:async';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';
import '../../core/firebase_backend.dart';
import '../../core/student_store.dart';
import '../profile/student_profile.dart';
import '../manuscript/manuscript_screen.dart';
import '../gabay/gabay_screen.dart';
import 'assigned_activities.dart';
import 'class_comments.dart';
import 'student_notifications.dart';

List<Map<String, dynamic>> classroomRows(Object? value) =>
    (value as List? ?? [])
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList();

/// Deadlines are shown in school time (Philippines, UTC+8, no daylight saving),
/// the same clock teachers choose them in, whatever the phone's own setting.
String classroomDate(Object? value) {
  if (value is! num) return 'No due date';
  final d = DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
      .add(const Duration(hours: 8));
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${months[d.month - 1]} ${d.day}, $hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

class ConnectedClassroom extends StatefulWidget {
  const ConnectedClassroom({
    super.key,
    required this.store,
    this.load,
    this.updateSignals,
    this.offline = false,
    this.postComment = postClassComment,
    this.loadNotifications = loadMyNotifications,
    this.markNotificationRead = markMyNotificationRead,
  });
  final StudentStore store;
  final bool offline;
  final PostComment postComment;
  final LoadNotifications loadNotifications;
  final MarkNotificationRead markNotificationRead;
  final Future<Map<String, dynamic>> Function()? load;
  final Stream<void>? updateSignals;
  @override
  State<ConnectedClassroom> createState() => _ConnectedClassroomState();
}

class _ConnectedClassroomState extends State<ConnectedClassroom>
    with WidgetsBindingObserver {
  Map<String, dynamic>? data;
  String? error;
  bool refreshing = false;
  bool refreshAgain = false;
  String search = '', filter = 'All';
  String? topic;
  Timer? timer;
  StreamSubscription<void>? updates;
  // #3: a short-lived link for this class's cover, refreshed when it changes.
  String? coverPath, coverUrl;
  Future<void> loadCover(String? path) async {
    if (path == coverPath) return;
    coverPath = path;
    final url = path == null || widget.offline || widget.load != null || !EdulearnBackend.enabled
        ? null
        : await EdulearnMedia.viewUrl('class-media', path);
    if (mounted && coverPath == path) setState(() => coverUrl = url);
  }
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    if (widget.updateSignals != null ||
        (EdulearnBackend.enabled && !widget.offline && widget.load == null)) {
      updates = (widget.updateSignals ?? EdulearnBackend.changes([
        'classroom_events',
        // Class metadata edits do not bump classroom_events. Listen on the
        // same channel, then re-read the RLS-scoped classroom DTO.
        'classes',
        'enrollments',
      ])).listen((_) => refresh());
    }
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    updates?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      refresh();
    }
  }

  Future<void> refresh() async {
    if (refreshing) {
      refreshAgain = true;
      return;
    }
    refreshing = true;
    try {
      final next =
          await (widget.load?.call() ??
              (widget.offline
                  ? Future.value(localClassroom())
                  : FirebaseBackend.call('getStudentClassroom', {})));
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
        unawaited(loadCover(next['coverPath'] as String?));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          // Do not keep showing a cached classroom after the server revokes it.
          if ((e is BackendFailure &&
                  ['42501', 'PGRST301'].contains(e.code)) ||
              (e is PostgrestException &&
                  ['42501', 'PGRST301'].contains(e.code))) {
            data = null;
          }
          error = backendMessage(e);
        });
      }
    } finally {
      refreshing = false;
      if (refreshAgain && mounted) {
        refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  Future<void> openWork(Map<String, dynamic> work) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ActivityDetail(item: work)),
    );
    if (mounted) await refresh();
  }

  /// The bell: lists alerts, and opens the tapped quiz, activity or game.
  Future<void> openNotifications() async {
    final workId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          load: widget.loadNotifications,
          markRead: widget.markNotificationRead,
        ),
      ),
    );
    if (!mounted) return;
    await refresh();
    if (!mounted || workId == null || workId.isEmpty) return;
    final match = classroomRows(data?['items']).where((w) => w['id'] == workId);
    if (match.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This item is no longer available. Ask your teacher if you need it.'),
        ),
      );
      return;
    }
    await openWork(match.first);
  }

  Future<void> openMaterial(Map<String, dynamic> lesson) async {
    if (widget.offline) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text('${lesson['title']}')),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Offline learning guide',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Text('${lesson['body']}'),
                const SizedBox(height: 20),
                TextButton.icon(
                  icon: const Icon(Icons.translate),
                  label: const Text('Learn with Gabay · English / Chinese'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => GabayScreen(
                        store: widget.store,
                        dayId: lesson['dayId'] as String,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            LessonReader(lessonId: lesson['id'] as String, lesson: lesson),
      ),
    );
    if (mounted) await refresh();
  }

  Widget page(List<Widget> children) => RefreshIndicator(
    onRefresh: refresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text('Classroom'),
        backgroundColor: Colors.white,
        actions: [
          if (!widget.offline && data != null)
            NotificationBell(
              unread: (data!['unreadNotifications'] as num?)?.toInt() ?? 0,
              onPressed: openNotifications,
            ),
          IconButton(
            tooltip: 'Refresh classroom',
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
          ),
          ProfileButton(store: widget.store),
        ],
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Stream'),
            Tab(text: 'Classwork'),
            Tab(text: 'People'),
          ],
        ),
      ),
      body: data == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(error!),
                        ),
                        FilledButton(
                          onPressed: refresh,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
            )
          : Column(
              children: [
                if (error != null)
                  MaterialBanner(
                    content: Text(error!),
                    actions: [
                      TextButton(
                        onPressed: refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                Expanded(
                  child: TabBarView(
                    children: [stream(), classwork(), people()],
                  ),
                ),
              ],
            ),
    ),
  );

  Widget banner() => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: const Color(0xFF116B50),
      borderRadius: BorderRadius.circular(20),
      // The teacher's cover, darkened so the class name stays readable.
      // Without one (or if it fails to load) the default green cover shows.
      image: coverUrl == null
          ? null
          : DecorationImage(
              image: NetworkImage(coverUrl!),
              fit: BoxFit.cover,
              colorFilter: const ColorFilter.mode(Color(0x99000000), BlendMode.darken),
              onError: (_, _) {
                if (mounted) setState(() => coverUrl = null);
              },
            ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.offline)
          const Text(
            'OFFLINE PREVIEW',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        const Icon(Icons.school_outlined, color: Color(0xFFA6E5C5), size: 34),
        const SizedBox(height: 20),
        Text(
          '${data!['className']}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${data!['subject']}',
          style: const TextStyle(color: Colors.white),
        ),
        const SizedBox(height: 16),
        Text(
          '${data!['teacherName']}',
          style: const TextStyle(color: Color(0xFFBCE4D2)),
        ),
      ],
    ),
  );

  Map<String, dynamic> localClassroom() => {
    'className':
        'Grade ${widget.store.curriculum!.gradeLevel ?? 6} · Araling Panlipunan',
    'subject': 'Araling Panlipunan',
    'teacherName': 'Teacher connection available in the signed-in app',
    'studentName': widget.store.name,
    'studentNumber': 'Offline learner',
    'items': <Map<String, dynamic>>[],
    'announcements': [
      {
        'id': 'offline-guide',
        'title': 'Your classroom learning guides',
        'body':
            'Browse Classwork for your lessons and Gabay language help. Teacher announcements and submissions sync when using a connected student account.',
        'postedAt': 1,
      },
    ],
    'topics': [
      for (final v in widget.store.curriculum!.venues)
        {'id': v.id, 'name': '${v.code} · ${v.title}'},
    ],
    'materials': [
      for (final v in widget.store.curriculum!.venues)
        {
          'id': v.id,
          'topicId': v.id,
          'title': '${v.code} · ${v.title}',
          'dayId': v.days.first.id,
          'body': v.days
              .map(
                (day) =>
                    '${day.title}\n${day.objective}\n\n${day.interactions.map((i) => i.data['context'] ?? '').join('\n\n')}',
              )
              .join('\n\n'),
          'postedAt': 1,
          'contentType': 'text/plain',
        },
    ],
  };

  Widget stream() {
    final items = classroomRows(data!['items']);
    final upcoming =
        items
            .where(
              (i) =>
                  i['submitted'] != true &&
                  i['dueAt'] is num &&
                  (i['dueAt'] as num) >=
                      ((data!['serverNow'] as num?) ??
                          DateTime.now().millisecondsSinceEpoch),
            )
            .toList()
          ..sort((a, b) => (a['dueAt'] as num).compareTo(b['dueAt'] as num));
    final feed =
        [
          ...classroomRows(
            data!['announcements'],
          ).map((p) => {...p, 'kind': 'announcement'}),
          ...classroomRows(
            data!['materials'],
          ).map((p) => {...p, 'kind': 'material'}),
          ...items.map((p) => {...p, 'kind': 'work'}),
        ]..sort((a, b) {
          final pin = (b['pinned'] == true ? 1 : 0).compareTo(
            a['pinned'] == true ? 1 : 0,
          );
          return pin != 0
              ? pin
              : ((b['postedAt'] as num?) ?? 0).compareTo(
                  (a['postedAt'] as num?) ?? 0,
                );
        });
    return page([
      banner(),
      const SizedBox(height: 20),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Coming up', style: Theme.of(context).textTheme.titleMedium),
              if (upcoming.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No upcoming deadlines. You’re all caught up.'),
                ),
              for (final item in upcoming.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item['title']}'),
                  subtitle: Text('Due ${classroomDate(item['dueAt'])}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openWork(item),
                ),
            ],
          ),
        ),
      ),
      if (!widget.offline) ...[
        const SizedBox(height: 16),
        ClassComments(
          comments: data!['comments'],
          onPosted: refresh,
          post: widget.postComment,
        ),
      ],
      const SizedBox(height: 24),
      Text('Class stream', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      if (feed.isEmpty)
        empty(
          'Your class starts here',
          'Announcements, materials and assignments from your teacher will appear here.',
        ),
      for (final post in feed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: post['kind'] == 'announcement'
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              child: Icon(Icons.campaign_outlined),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${data!['teacherName']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (post['pinned'] == true)
                              const Icon(Icons.push_pin_outlined, size: 18),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${post['title']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        SelectableText('${post['body']}'),
                        if (post['postedAt'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              classroomDate(post['postedAt']),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              : entry(post, material: post['kind'] == 'material'),
        ),
    ]);
  }

  Widget classwork() {
    final topics = classroomRows(data!['topics']);
    final selectedTopic = topics.any((t) => t['id'] == topic) ? topic : null;
    final all = [
      ...classroomRows(data!['items']).map((i) => {...i, 'kind': 'work'}),
      ...classroomRows(
        data!['materials'],
      ).map((i) => {...i, 'kind': 'material'}),
    ];
    all.sort(
      (a, b) => ((b['postedAt'] as num?) ?? 0).compareTo(
        (a['postedAt'] as num?) ?? 0,
      ),
    );
    final shown = all.where((i) {
      final matches =
          '${i['title']} ${i['description'] ?? ''} ${i['topic'] ?? ''}'
              .toLowerCase()
              .contains(search.toLowerCase());
      return matches &&
          (selectedTopic == null || i['topicId'] == selectedTopic) &&
          (filter == 'All' ||
              (filter == 'Materials'
                  ? i['kind'] == 'material'
                  : i['status'] == filter));
    }).toList();
    return page([
      Row(
        children: [
          Expanded(
            child: Text(
              'Your classwork',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Text(
            '${all.where((i) => i['submitted'] == true).length} turned in',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (topics.isNotEmpty) ...[
        DropdownButtonFormField<String>(
          key: ValueKey(selectedTopic),
          initialValue: selectedTopic,
          decoration: const InputDecoration(labelText: 'Topic'),
          items: [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('All topics'),
            ),
            for (final t in topics)
              DropdownMenuItem(
                value: t['id'] as String,
                child: Text('${t['name']}'),
              ),
          ],
          onChanged: (v) => setState(() => topic = v),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        decoration: const InputDecoration(
          hintText: 'Search classwork',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) => setState(() => search = v),
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final label in [
              'All',
              'Assigned',
              'Missing',
              'Turned in',
              'Returned',
              'Materials',
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: filter == label,
                  onSelected: (_) => setState(() => filter = label),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      if (shown.isEmpty)
        empty(
          'No classwork here yet',
          search.isNotEmpty
              ? 'Try another search or filter.'
              : 'Published work will appear here. Try All to see everything.',
        ),
      for (final item in shown)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: entry(item, material: item['kind'] == 'material'),
        ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        icon: const Icon(Icons.explore_outlined),
        label: const Text('Game learning guide'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => _LearningGuide(store: widget.store),
          ),
        ),
      ),
    ]);
  }

  Widget entry(Map<String, dynamic> item, {required bool material}) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      leading: CircleAvatar(
        backgroundColor: material
            ? const Color(0xFFE8F1FE)
            : const Color(0xFFE1F3EA),
        child: Icon(
          material
              ? Icons.menu_book_outlined
              : item['type'] == 'activity'
              ? Icons.assignment_outlined
              : Icons.quiz_outlined,
          color: material ? const Color(0xFF3267B1) : const Color(0xFF116B50),
        ),
      ),
      title: Text(
        '${item['title']}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          material
              ? 'Material · Tap to read'
              : '${item['status']} · ${item['dueAt'] == null ? 'No due date' : 'Due ${classroomDate(item['dueAt'])}'}${item['score'] == null ? '' : '\n${item['score']} / ${item['maxScore']} points'}',
          style: TextStyle(
            color: item['status'] == 'Missing' ? missingColor : null,
          ),
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => material ? openMaterial(item) : openWork(item),
    ),
  );

  Widget people() => page([
    Text('Teacher', style: Theme.of(context).textTheme.titleLarge),
    const SizedBox(height: 12),
    Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.school_outlined)),
        title: Text('${data!['teacherName']}'),
        subtitle: Text('${data!['subject']}'),
      ),
    ),
    const SizedBox(height: 28),
    Text('Your enrollment', style: Theme.of(context).textTheme.titleLarge),
    const SizedBox(height: 12),
    Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text('${data!['studentName']} (you)'),
        subtitle: Text('${data!['studentNumber']}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => StudentProfile(store: widget.store),
          ),
        ),
      ),
    ),
    const SizedBox(height: 16),
    const Text(
      'Classmates’ details are private. Your teacher manages the class roster.',
    ),
  ]);

  Widget empty(String title, String body) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        const Icon(Icons.inbox_outlined, size: 44, color: Colors.blueGrey),
        const SizedBox(height: 12),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(body, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _LearningGuide extends StatelessWidget {
  const _LearningGuide({required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Game learning guide')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final venue in store.curriculum!.venues.where(
          (v) => v.playable,
        )) ...[
          Text(venue.title, style: Theme.of(context).textTheme.titleLarge),
          for (final day in venue.days)
            Card(
              child: ExpansionTile(
                title: Text('Lesson ${day.number}: ${day.title}'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(day.objective),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            GabayScreen(store: store, dayId: day.id),
                      ),
                    ),
                    child: const Text('Learn with Gabay · English / Chinese'),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
