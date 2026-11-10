import 'package:flutter/material.dart';
import '../../core/firebase_backend.dart';
import 'class_comments.dart' show commentTime;
import 'connected_classroom.dart' show classroomRows;

typedef LoadNotifications = Future<Map<String, dynamic>> Function();
typedef MarkNotificationRead = Future<Map<String, dynamic>> Function(String? id);

Future<Map<String, dynamic>> loadMyNotifications() =>
    FirebaseBackend.call('getMyNotifications', {});
Future<Map<String, dynamic>> markMyNotificationRead(String? id) =>
    FirebaseBackend.call('markNotificationRead', {'notificationId': id});

IconData notificationIcon(Object? kind) => switch (kind) {
  'new_quiz' => Icons.quiz_outlined,
  'new_game' => Icons.sports_esports_outlined,
  'due_soon' => Icons.alarm,
  'reminder' => Icons.notifications_active_outlined,
  _ => Icons.assignment_outlined,
};

/// The bell in the Classroom app bar, with the unread count.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.unread, required this.onPressed});
  final int unread;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('notification-bell'),
    tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
    onPressed: onPressed,
    icon: Badge(
      isLabelVisible: unread > 0,
      label: Text(unread > 99 ? '99+' : '$unread'),
      child: const Icon(Icons.notifications_outlined),
    ),
  );
}

/// Lists the student's alerts. Tapping one marks it read and returns its
/// work id (or '' for alerts without an item) to the classroom, which opens it.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.load = loadMyNotifications,
    this.markRead = markMyNotificationRead,
  });
  final LoadNotifications load;
  final MarkNotificationRead markRead;
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Map<String, dynamic>? data;
  String? error;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final next = await widget.load();
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = backendMessage(e));
    }
  }

  Future<void> open(Map<String, dynamic> item) async {
    if (item['read'] != true) {
      try {
        await widget.markRead(item['id'] as String);
      } catch (_) {
        // Opening still works; the alert stays unread and is marked next time.
      }
    }
    if (mounted) Navigator.pop(context, '${item['workId'] ?? ''}');
  }

  Future<void> markAll() async {
    try {
      await widget.markRead(null);
      await refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(backendMessage(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = classroomRows(data?['items']);
    final unread = (data?['unread'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(onPressed: markAll, child: const Text('Mark all read')),
        ],
      ),
      body: data == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(padding: const EdgeInsets.all(24), child: Text(error!)),
                        FilledButton(onPressed: refresh, child: const Text('Try again')),
                      ],
                    ),
            )
          : RefreshIndicator(
              onRefresh: refresh,
              child: items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'No notifications yet. New quizzes, activities, games and due-date reminders will appear here.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final item = items[i];
                        final read = item['read'] == true;
                        return ListTile(
                          key: Key('notification-${item['id']}'),
                          tileColor: read ? null : const Color(0xFFE8F4EE),
                          leading: Icon(notificationIcon(item['kind'])),
                          title: Text(
                            '${item['title']}',
                            style: TextStyle(fontWeight: read ? FontWeight.normal : FontWeight.w700),
                          ),
                          subtitle: Text('${item['body']}\n${commentTime(item['createdAt'])}'),
                          isThreeLine: true,
                          trailing: read
                              ? null
                              : Semantics(
                                  label: 'Unread',
                                  child: const Icon(Icons.circle, size: 10, color: Color(0xFF116B50)),
                                ),
                          onTap: () => open(item),
                        );
                      },
                    ),
            ),
    );
  }
}
