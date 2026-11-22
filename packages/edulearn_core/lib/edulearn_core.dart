/// Shared EduLearn code with no UI: Firestore models, Manila-aware dates,
/// report math and PDF/CSV export. Used by the teacher website today and by
/// the admin website and student app later.
library;
export 'src/models/supabase_models.dart';
export 'src/emulator_startup.dart';

export 'src/calendar/calendar_math.dart';
export 'src/dates.dart';
export 'src/models/activity_entry.dart';
export 'src/models/admin_user.dart';
export 'src/models/announcement.dart';
export 'src/models/app_notification.dart';
export 'src/models/attendance_day.dart';
export 'src/models/calendar_event.dart';
export 'src/models/class_report.dart';
export 'src/models/class_request.dart';
export 'src/models/class_room.dart';
export 'src/models/class_topic.dart';
export 'src/models/classwork_item.dart';
export 'src/models/conversation.dart';
export 'src/models/gradebook.dart';
export 'src/models/missing_work.dart';
export 'src/models/model_utils.dart';
export 'src/models/performance.dart';
export 'src/models/post_attachment.dart';
export 'src/models/quiz_question.dart';
export 'src/models/rewards.dart';
export 'src/models/school_settings.dart';
export 'src/models/stream_comment.dart';
export 'src/models/student.dart';
export 'src/models/submission.dart';
export 'src/models/teacher.dart';
export 'src/models/teacher_preferences.dart';
export 'src/reports/analytics_math.dart';
export 'src/reports/report_exporter.dart';
export 'src/reports/report_files.dart';
export 'src/reports/report_math.dart';
export 'src/rewards/rewards_math.dart';
export 'src/stream/post_format.dart';
