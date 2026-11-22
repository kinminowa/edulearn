import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'report_files.dart';

class ReportTable {
  const ReportTable(this.headers, this.rows);
  final List<String> headers;
  final List<List<String>> rows;
}

class ReportSection {
  const ReportSection(this.title, {this.lines = const [], this.table});
  final String title;
  final List<String> lines;
  final ReportTable? table;
}

/// Builds PDF/CSV reports on the device, stores them under
/// `reports/{uid}/…` in Cloud Storage and returns a download URL.
/// Storing (rather than saving locally) works the same on web, Android and
/// iOS, and gives teachers a link they can share with the school head.
class ReportExporter {
  ReportExporter(this._storage, this.uid);

  final FirebaseStorage _storage;
  final String uid;

  Future<String> exportPdf({
    required String title,
    required String subtitle,
    required List<ReportSection> sections,
    required String fileName,
  }) async =>
      _upload(await reportPdfBytes(title: title, subtitle: subtitle, sections: sections), '$fileName.pdf', 'application/pdf');

  /// An .ics calendar file (Google Calendar, Outlook, Apple Calendar).
  Future<String> exportIcs({required String ics, required String fileName}) =>
      _upload(Uint8List.fromList(utf8.encode(ics)), '$fileName.ics', 'text/calendar');

  Future<String> exportCsv({required ReportTable table, required String fileName}) =>
      _upload(reportCsvBytes(table), '$fileName.csv', 'text/csv');

  Future<String> _upload(Uint8List bytes, String fileName, String contentType) async {
    final ref = _storage.ref('reports/$uid/${DateTime.now().millisecondsSinceEpoch}_$fileName');
    await ref.putData(
      bytes,
      SettableMetadata(
        contentType: contentType,
        contentDisposition: 'attachment; filename="$fileName"',
      ),
    );
    return ref.getDownloadURL();
  }

}

String fileSlug(String v) =>
    v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
