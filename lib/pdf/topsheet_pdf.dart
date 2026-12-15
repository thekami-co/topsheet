import 'dart:isolate';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/topsheet_data.dart';
import 'shaped_pdf_text.dart';

const _ink = PdfColor.fromInt(0xFF1B2733);
const _muted = PdfColor.fromInt(0xFF5B6B7A);
const _primary = PdfColor.fromInt(0xFF1E54B7);
const _primaryTint = PdfColor.fromInt(0xFFE1EAFB);
const _line = PdfColor.fromInt(0xFFC3CEDB);
const _labelFill = PdfColor.fromInt(0xFFF1F4F8);
final _pageWidth = PdfPageFormat.a4.width - 100;
final _subjectWidth = _pageWidth * 1.3 / 2.3 - 18;
final _footerWidth = _pageWidth / 2 - 22;

Future<Uint8List> generateTopsheetPdf(TopsheetData d) async {
  final snapshot = d.toJson();
  final shaped = await _shapeText(TopsheetData.fromJson(snapshot));
  return Isolate.run(() async {
    final doc = _buildTopsheetPdf(TopsheetData.fromJson(snapshot), shaped);
    return doc.save();
  });
}

Future<ShapedPdfText> _shapeText(TopsheetData d) {
  final collector = ShapedPdfText.collect();
  _pageContent(d, collector);
  return collector.render();
}

Future<pw.Document> buildTopsheetPdf(TopsheetData d) async =>
    _buildTopsheetPdf(d, await _shapeText(d));

pw.Document _buildTopsheetPdf(TopsheetData d, ShapedPdfText shaped) {
  final doc = pw.Document();

  // Content sits on a 50pt page margin — the same inner box the original
  // bordered Container produced (28pt margin + 22pt padding) — while the
  // frame is painted 22pt outside it, so the cover-page frame keeps its
  // original position on every page. The table itself must stay a direct
  // child of MultiPage so it can span pages; wrapping content in a padded
  // Container is what made long topsheets unbreakable.
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(50),
        buildBackground: (context) => pw.CustomPaint(
          size: const PdfPoint(double.infinity, double.infinity),
          painter: (canvas, size) {
            canvas
              ..setColor(_line)
              ..setLineWidth(1)
              ..drawRect(-22, -22, size.x + 44, size.y + 44)
              ..strokePath();
          },
        ),
      ),
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      build: (context) => _pageContent(d, shaped),
    ),
  );

  return doc;
}

List<pw.Widget> _pageContent(TopsheetData d, ShapedPdfText shaped) => [
  _header(d, shaped),
  pw.SizedBox(height: 16),
  _deptBanner(d, shaped),
  pw.SizedBox(height: 20),
  _exptTable(d, DateFormat('dd/MM/yyyy'), shaped),
  pw.SizedBox(height: 28),
  _footer(d, shaped),
];

pw.Widget _header(TopsheetData d, ShapedPdfText shaped) {
  final children = <pw.Widget>[
    if (d.instituteName.isNotEmpty)
      shaped.text(
        d.instituteName,
        width: _pageWidth,
        style: pw.TextStyle(
          fontSize: 22,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
        centered: true,
        maxLines: 4,
      ),
  ];

  if (d.instituteCode.isNotEmpty) {
    children.addAll([
      pw.SizedBox(height: 4),
      shaped.text(
        '(Institute Code: ${d.instituteCode})',
        width: _pageWidth,
        style: pw.TextStyle(fontSize: 11, color: _muted),
        centered: true,
        maxLines: 2,
      ),
    ]);
  }

  if (d.instituteAddress.isNotEmpty) {
    children.addAll([
      pw.SizedBox(height: 2),
      shaped.text(
        d.instituteAddress,
        width: _pageWidth,
        style: pw.TextStyle(fontSize: 11, color: _muted),
        centered: true,
        maxLines: 4,
      ),
    ]);
  }

  if (d.instituteWebsite.isNotEmpty) {
    children.addAll([
      pw.SizedBox(height: 2),
      if (needsBengaliShaping(d.instituteWebsite))
        shaped.text(
          'Web: ${d.instituteWebsite}',
          width: _pageWidth,
          style: const pw.TextStyle(fontSize: 11, color: _muted),
          maxLines: 2,
          centered: true,
        )
      else
        pw.RichText(
          textAlign: pw.TextAlign.center,
          maxLines: 2,
          overflow: pw.TextOverflow.clip,
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'Web: ',
                style: pw.TextStyle(fontSize: 11, color: _muted),
              ),
              pw.TextSpan(
                text: d.instituteWebsite,
                style: pw.TextStyle(
                  fontSize: 11,
                  color: _primary,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
    ]);
  }

  // The column has to fill the page width so the centered lines stay
  // centered once this content is laid out by MultiPage.
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: children,
  );
}

pw.Widget _deptBanner(TopsheetData d, ShapedPdfText shaped) => pw.Container(
  width: double.infinity,
  padding: const pw.EdgeInsets.symmetric(vertical: 10),
  decoration: pw.BoxDecoration(
    color: _primaryTint,
    border: pw.Border.all(width: 1, color: _primary),
    borderRadius: pw.BorderRadius.circular(4),
  ),
  child: shaped.text(
    'Department of ${d.department?.longName} (${d.department?.code})',
    width: _pageWidth - 2,
    style: pw.TextStyle(
      fontSize: 14,
      fontWeight: pw.FontWeight.bold,
      color: _primary,
    ),
    centered: true,
    maxLines: 2,
  ),
);

pw.Widget _exptTable(TopsheetData d, DateFormat df, ShapedPdfText shaped) {
  final rows = [
    ['Subject Name', d.subject?.name ?? ''],
    ['Subject Code', '${d.subject?.code ?? ''}'],
    ['Expt. No', (d.exptNo ?? 0).toString().padLeft(2, '0')],
    ['Name of Expt', d.exptName],
    ['Date of Expt', d.dateOfExpt != null ? df.format(d.dateOfExpt!) : ''],
    [
      'Submission Date',
      d.submissionDate != null ? df.format(d.submissionDate!) : '',
    ],
  ];
  return pw.Table(
    border: pw.TableBorder.all(width: 0.75, color: _line),
    columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(1.3)},
    children: rows
        .map(
          (r) => pw.TableRow(
            children: [
              pw.Container(
                color: _labelFill,
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7,
                ),
                child: pw.Text(
                  r[0],
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: _muted,
                  ),
                  maxLines: 2,
                  overflow: pw.TextOverflow.clip,
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7,
                ),
                child: shaped.text(
                  r[1],
                  width: _subjectWidth,
                  style: pw.TextStyle(fontSize: 11, color: _ink),
                  // Keeps a pathological value from becoming taller than a
                  // whole page, which a table row cannot be split across.
                  maxLines: 8,
                ),
              ),
            ],
          ),
        )
        .toList(),
  );
}

pw.Widget _footer(TopsheetData d, ShapedPdfText shaped) => pw.Table(
  border: pw.TableBorder.all(width: 0.75, color: _line),
  columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(1)},
  children: [
    pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(10),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  'Submitted by',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                    color: _primary,
                  ),
                ),
              ),
              pw.SizedBox(height: 22),
              _footerLine('Name', d.studentName, shaped),
              _footerLine('Index', d.studentIndex, shaped),
              _footerLine('Board Roll', d.boardRoll, shaped),
              _footerLine('Semester', d.semester, shaped),
              _footerLine('Batch', d.batch, shaped),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(10),
          child: pw.Column(
            children: [
              pw.Text(
                'Submitted to',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 11,
                  color: _primary,
                ),
              ),
              pw.SizedBox(height: 60),
              shaped.text(
                d.teacherName,
                width: _footerWidth,
                style: pw.TextStyle(
                  fontSize: 11,
                  color: _ink,
                  fontWeight: pw.FontWeight.bold,
                ),
                centered: true,
                maxLines: 8,
              ),
              pw.SizedBox(height: 3),
              shaped.text(
                d.teacherRole,
                width: _footerWidth,
                style: pw.TextStyle(fontSize: 10, color: _muted),
                centered: true,
                maxLines: 3,
              ),
              pw.SizedBox(height: 3),
              shaped.text(
                '${d.teacherDepartment} Department',
                width: _footerWidth,
                style: pw.TextStyle(fontSize: 10, color: _muted),
                centered: true,
                maxLines: 3,
              ),
            ],
          ),
        ),
      ],
    ),
  ],
);

pw.Widget _footerLine(String label, String value, ShapedPdfText shaped) =>
    pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: needsBengaliShaping(value)
          ? shaped.text(
              '$label: $value',
              width: _footerWidth,
              style: const pw.TextStyle(fontSize: 10, color: _ink),
              maxLines: 4,
            )
          : pw.RichText(
              maxLines: 4,
              overflow: pw.TextOverflow.clip,
              text: pw.TextSpan(
                children: [
                  pw.TextSpan(
                    text: '$label: ',
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: _muted,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.TextSpan(
                    text: value,
                    style: pw.TextStyle(fontSize: 10, color: _ink),
                  ),
                ],
              ),
            ),
    );
