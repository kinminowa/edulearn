import 'dart:convert';
import 'package:flutter/services.dart';
import 'gabay_context.dart';

enum GabayLanguage {
  filipino('fil', 'Filipino', 'fil-PH'),
  simplified('zh-Hans', '中文（简体）', 'zh-CN'),
  traditional('zh-Hant', '中文（繁體）', 'zh-TW');

  const GabayLanguage(this.code, this.label, this.locale);
  final String code, label, locale;
  bool get chinese => this != filipino;
  static GabayLanguage fromCode(String? code) =>
      values.firstWhere((v) => v.code == code, orElse: () => filipino);
}

class GabayTranslations {
  GabayTranslations(this.records);
  final Map<String, dynamic> records;
  static Future<GabayTranslations>? _loaded;
  static Future<GabayTranslations> load() => _loaded ??= rootBundle
      .load('assets/village/gabay_translations.json')
      .then(
        (s) => GabayTranslations(
          Map<String, dynamic>.from(
            jsonDecode(
                  utf8.decode(
                    s.buffer.asUint8List(s.offsetInBytes, s.lengthInBytes),
                  ),
                )['lessons']
                as Map,
          ),
        ),
      );

  /// Never substitute an old translation after any teacher evidence changes.
  Map<String, dynamic>? forLesson(
    GabayContext context,
    GabayLanguage language,
  ) {
    if (!language.chinese) return null;
    final row = records[context.day.id];
    if (row is! Map || row['sourceReading'] != context.reading) return null;
    final localized = row[language.code];
    return localized is Map ? Map<String, dynamic>.from(localized) : null;
  }
}
