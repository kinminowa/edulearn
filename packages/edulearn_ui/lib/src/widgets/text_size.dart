import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';

/// Reading size for the web portals, on top of the browser's own text setting.
///
/// Flutter web blocks pinch zoom on phones (it sets `user-scalable=no`, and
/// re-enabling it either collapses the layout or hides fields behind the
/// keyboard), so the portals offer their own 100–200% control instead
/// (WCAG 1.4.4 Resize Text). The choice is remembered per browser.
abstract final class TextSize {
  static const steps = [1.0, 1.25, 1.5, 1.75, 2.0];
  static final scale = ValueNotifier<double>(1);
  static const _key = 'edulearn.textScale';

  /// Loads the saved size; call before `runApp`. Storage failures keep 100%.
  static Future<void> restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getDouble(_key);
      if (saved != null && steps.contains(saved)) scale.value = saved;
    } catch (_) {}
  }

  static Future<void> set(double value) async {
    scale.value = value;
    try {
      await (await SharedPreferences.getInstance()).setDouble(_key, value);
    } catch (_) {}
  }

  /// Use as `MaterialApp.builder` so every route, dialog and menu follows it.
  static Widget apply(BuildContext context, Widget? child) =>
      ValueListenableBuilder<double>(
        valueListenable: scale,
        builder: (context, value, _) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(media.textScaler.scale(1) * value),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      );
}

/// "Text size" menu: 100%, 125%, 150%, 175% or 200%.
class TextSizeButton extends StatelessWidget {
  const TextSizeButton({super.key, this.color = AppColors.ink});

  final Color color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: TextSize.scale,
    builder: (context, value, _) => PopupMenuButton<double>(
      tooltip: 'Text size: ${(value * 100).round()}%',
      initialValue: value,
      onSelected: TextSize.set,
      icon: Icon(Icons.format_size_rounded, color: color),
      itemBuilder: (context) => [
        for (final step in TextSize.steps)
          CheckedPopupMenuItem<double>(
            value: step,
            checked: step == value,
            child: Text('${(step * 100).round()}%'),
          ),
      ],
    ),
  );
}
