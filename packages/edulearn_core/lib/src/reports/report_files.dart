import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_exporter.dart' show ReportSection, ReportTable;

/// Report files built on the device, independent of where they are stored.

/// UTF-8 CSV with a BOM so Excel opens names with ñ correctly.
Uint8List reportCsvBytes(ReportTable table) {
  String cell(String v) => v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
  final buffer = StringBuffer()..writeln(table.headers.map(cell).join(','));
  for (final row in table.rows) {
    buffer.writeln(row.map(cell).join(','));
  }
  return Uint8List.fromList(utf8.encode('﻿$buffer'));
}

/// The built-in PDF fonts only cover Latin-1; swap typographic dashes and
/// drop anything outside that range.
String pdfSafe(String v) => v
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('•', '-')
    .replaceAll('→', '->')
    .runes
    .where((r) => r <= 0xFF)
    .map(String.fromCharCode)
    .join();

Future<Uint8List> reportPdfBytes({
  required String title,
  required String subtitle,
  required List<ReportSection> sections,
}) async {
  final doc = pw.Document(title: title, author: 'EduLearn');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => [
        pw.Text(pdfSafe(title), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(pdfSafe(subtitle), style: pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
        pw.SizedBox(height: 18),
        for (final s in sections) ...[
          pw.Text(pdfSafe(s.title), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          for (final line in s.lines) pw.Bullet(text: pdfSafe(line)),
          if (s.table != null)
            pw.TableHelper.fromTextArray(
              headers: s.table!.headers.map(pdfSafe).toList(),
              data: [for (final row in s.table!.rows) row.map(pdfSafe).toList()],
              headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
              cellStyle: pw.TextStyle(fontSize: 10),
              headerDecoration: pw.BoxDecoration(color: PdfColors.grey200),
              cellAlignment: pw.Alignment.centerLeft,
            ),
          pw.SizedBox(height: 16),
        ],
      ],
    ),
  );
  return doc.save();
}

/// A real Excel workbook (.xlsx, Office Open XML), one sheet per table.
/// Numbers stay numbers so teachers can sort and sum them in Excel.
Uint8List reportXlsxBytes(List<(String, ReportTable)> sheets) {
  String esc(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  String col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      s = String.fromCharCode(65 + r) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  final number = RegExp(r'^-?\d+(\.\d+)?$');
  String cell(int r, int c, String v) => number.hasMatch(v)
      ? '<c r="${col(c)}${r + 1}"><v>$v</v></c>'
      : '<c r="${col(c)}${r + 1}" t="inlineStr"${r == 0 ? ' s="1"' : ''}><is><t xml:space="preserve">${esc(v)}</t></is></c>';
  String sheetXml(ReportTable t) {
    final all = [t.headers, ...t.rows];
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData>${[
      for (var r = 0; r < all.length; r++)
        '<row r="${r + 1}">${[for (var c = 0; c < all[r].length; c++) cell(r, c, all[r][c])].join()}</row>',
    ].join()}</sheetData></worksheet>';
  }

  final names = <String>{};
  String sheetName(String raw) {
    var n = raw.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ').trim();
    if (n.isEmpty) n = 'Sheet';
    if (n.length > 31) n = n.substring(0, 31);
    var unique = n, i = 2;
    while (!names.add(unique)) {
      unique = '${n.substring(0, n.length.clamp(0, 28))} ${i++}';
    }
    return unique;
  }

  final titles = [for (final s in sheets) sheetName(s.$1)];
  final files = <String, String>{
    '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 0; i < sheets.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
    '_rels/.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>${[for (var i = 0; i < sheets.length; i++) '<sheet name="${esc(titles[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="2"><xf fontId="0"/><xf fontId="1" applyFont="1"/></cellXfs></styleSheet>',
    for (var i = 0; i < sheets.length; i++) 'xl/worksheets/sheet${i + 1}.xml': sheetXml(sheets[i].$2),
  };
  final archive = Archive();
  for (final e in files.entries) {
    final bytes = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
