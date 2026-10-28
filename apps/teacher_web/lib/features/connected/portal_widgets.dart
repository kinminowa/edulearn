import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared pieces for the connected teacher portal pages.

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
  return letters.isEmpty ? '?' : letters;
}

Tone statusTone(String status) => switch (status) {
  'published' || 'graded' || 'returned' || 'active' => Tone.green,
  'pending' || 'submitted' => Tone.amber,
  'scheduled' => Tone.blue,
  'closed' || 'archived' => Tone.neutral,
  _ => Tone.neutral,
};

String statusLabel(String status) => status.isEmpty
    ? status
    : '${status[0].toUpperCase()}${status.substring(1).replaceAll('_', ' ')}';

String classNameOf(Map<String, dynamic> c) =>
    'Grade ${c['grade_level']} – ${c['section']}';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
String monthShort(DateTime d) => _months[d.month - 1];
String shortDate(DateTime d) => '${monthShort(d)} ${d.day}, ${d.year}';
String timeOf(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

DateTime? parseDate(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

/// Score as a 0–1 ratio, or null when there is no score yet.
double? scoreRatio(Map<String, dynamic> submission) {
  final score = submission['score'], max = submission['max_score'];
  if (score is! num || max is! num || max <= 0) return null;
  return (score / max).toDouble();
}

/// DepEd descriptor for a 0–100 average.
(String, Tone) descriptorFor(int percent) => percent >= 90
    ? ('Outstanding', Tone.green)
    : percent >= 85
    ? ('Very satisfactory', Tone.blue)
    : percent >= 80
    ? ('Satisfactory', Tone.purple)
    : percent >= 75
    ? ('Fairly satisfactory', Tone.amber)
    : ('Did not meet expectations', Tone.red);

double? gameRatio(Map? summary) {
  final done = summary?['completedDays'], total = summary?['totalDays'];
  return done is num && total is num && total > 0
      ? (done / total).toDouble()
      : null;
}

num numberIn(Map? summary, String key) {
  final v = summary?[key];
  return v is num ? v : 0;
}

/// Copies [text] and confirms with a snackbar.
Future<void> copyWithNotice(
  BuildContext context,
  String text,
  String notice,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
  }
}

String csvOf(List<List<Object?>> rows) => rows
    .map(
      (r) => r
          .map((v) {
            final s = '${v ?? ''}';
            return s.contains(RegExp(r'[",\n]'))
                ? '"${s.replaceAll('"', '""')}"'
                : s;
          })
          .join(','),
    )
    .join('\n');

/// One row in a card list: icon, title, details, status pill and actions.
class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.status = '',
    this.actions = const [],
    this.icon,
    this.tone = Tone.green,
    this.leading,
  });
  final IconData? icon;
  final Tone tone;
  final Widget? leading;
  final String title, subtitle, status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final pill = status.isEmpty
        ? null
        : Pill(statusLabel(status), tone: statusTone(status), dot: true);
    // On narrow rows, and when text is enlarged, the status moves under the text.
    final info = LayoutBuilder(
      builder: (context, box) {
        final stacked =
            box.maxWidth < MediaQuery.textScalerOf(context).scale(320);
        return Row(
          children: [
            leading ?? ToneIcon(icon ?? Icons.article_outlined, tone: tone),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.itemTitle.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppText.meta),
                  if (pill != null && stacked) ...[
                    const SizedBox(height: 6),
                    pill,
                  ],
                ],
              ),
            ),
            if (pill != null && !stacked) ...[const SizedBox(width: 12), pill],
          ],
        );
      },
    );
    if (actions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: info,
      );
    }
    final buttons = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 620
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [info, const SizedBox(height: 8), buttons],
              )
            : Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 16),
                  buttons,
                ],
              ),
      ),
    );
  }
}

/// Rows separated by thin dividers, as in the design's card lists.
class DividedList extends StatelessWidget {
  const DividedList(this.items, {super.key});
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const Divider(),
        items[i],
      ],
    ],
  );
}

/// Muted one-line message inside a card.
class QuietNote extends StatelessWidget {
  const QuietNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Text(text, style: AppText.meta.copyWith(fontSize: 13)),
  );
}

/// "12/40 days" with a small completion bar.
class GameProgress extends StatelessWidget {
  const GameProgress(this.summary, {super.key});
  final Map? summary;

  @override
  Widget build(BuildContext context) {
    final ratio = gameRatio(summary);
    if (summary?.isNotEmpty != true || ratio == null) {
      return Text('Not started', style: AppText.meta.copyWith(fontSize: 13));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 90, child: ProgressBar(value: ratio)),
        const SizedBox(width: 10),
        Text('${summary!['completedDays']}/${summary!['totalDays']} days'),
      ],
    );
  }
}

/// Small white tile: label, big value, note.
class MiniStat extends StatelessWidget {
  const MiniStat({
    super.key,
    required this.label,
    required this.value,
    required this.note,
    this.accent,
  });
  final String label, value, note;
  final Color? accent;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    decoration: AppDecorations.card,
    child: Row(
      children: [
        if (accent != null) ...[
          Container(
            width: 10,
            height: 36,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.meta),
              Text(
                value,
                style: AppText.statValue.copyWith(fontSize: 24),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                note,
                style: AppText.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Labelled horizontal bar ("Quarter 1 ........ 64%").
class LabeledBar extends StatelessWidget {
  const LabeledBar({
    super.key,
    required this.label,
    required this.ratio,
    this.trailing,
    this.color,
  });
  final String label;
  final double ratio;
  final String? trailing;

  /// Fixed bar color; by default it follows the value (red, gold, green).
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final pct = (ratio * 100).round();
    final color =
        this.color ??
        (pct < 65
            ? AppColors.classPalette[4]
            : pct < 75
            ? AppColors.gold
            : AppColors.primary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppText.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                trailing ?? '$pct%',
                style: AppText.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ProgressBar(value: ratio, color: color, height: 10),
        ],
      ),
    );
  }
}

/// Month/day chip used by the calendar and "due soon" lists.
class DateBadge extends StatelessWidget {
  const DateBadge(this.date, {super.key});
  final DateTime date;
  @override
  Widget build(BuildContext context) => Container(
    width: 46,
    padding: const EdgeInsets.symmetric(vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        Text(
          monthShort(date).toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
            height: 1.3,
          ),
        ),
        Text(
          '${date.day}',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
      ],
    ),
  );
}

/// Card explaining that a section is not part of the connected release yet.
class NotAvailableCard extends StatelessWidget {
  const NotAvailableCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
    decoration: AppDecorations.card,
    child: Column(
      children: [
        ToneIcon(icon, tone: Tone.amber, size: 64, circle: true),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppText.sectionTitle.copyWith(fontSize: 18),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.meta.copyWith(fontSize: 13, height: 1.55),
          ),
        ),
        if (actionLabel != null) ...[
          const SizedBox(height: 20),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}
