import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' as flutter;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

bool needsBengaliShaping(String value) =>
    RegExp(r'[\u0980-\u09FF]').hasMatch(value);

typedef _Run = ({
  String text,
  double width,
  double size,
  PdfColor color,
  bool bold,
  bool centered,
  int lines,
});

typedef _RenderedRun = ({ByteData png, double height});

/// Only Bengali text is rasterized. The PDF package's text renderer doesn't
/// shape Bengali conjuncts and vowel signs; Flutter's text engine does.
/// Collect and render those fields on the UI isolate before PDF generation.
class ShapedPdfText {
  ShapedPdfText.collect() : _runs = null;
  ShapedPdfText._(this._runs);

  final _pending = <_Run>{};
  final Map<_Run, _RenderedRun>? _runs;

  Future<ShapedPdfText> render() async {
    final rendered = <_Run, _RenderedRun>{};
    for (final run in _pending) {
      rendered[run] = await _paint(run);
    }
    return ShapedPdfText._(rendered);
  }

  pw.Widget text(
    String text, {
    required double width,
    required pw.TextStyle style,
    required int maxLines,
    bool centered = false,
  }) {
    if (!needsBengaliShaping(text)) {
      return pw.Text(
        text,
        style: style,
        textAlign: centered ? pw.TextAlign.center : pw.TextAlign.left,
        maxLines: maxLines,
        overflow: pw.TextOverflow.clip,
      );
    }

    final run = (
      text: text,
      width: width,
      size: style.fontSize ?? 12.0,
      color: style.color ?? PdfColors.black,
      bold: style.fontWeight == pw.FontWeight.bold,
      centered: centered,
      lines: maxLines,
    );
    if (_runs == null) {
      _pending.add(run);
      return pw.SizedBox();
    }
    final image = _runs[run]!;
    return pw.Image(
      pw.MemoryImage(
        image.png.buffer.asUint8List(
          image.png.offsetInBytes,
          image.png.lengthInBytes,
        ),
      ),
      width: width,
      height: image.height,
      fit: pw.BoxFit.fill,
    );
  }

  static Future<_RenderedRun> _paint(_Run run) async {
    const scale = 4.0; // 288 dpi at standard PDF point size.
    final width = (run.width * scale).floor();
    final painter = flutter.TextPainter(
      text: flutter.TextSpan(
        text: run.text,
        style: flutter.TextStyle(
          fontFamily: 'NotoSansBengali',
          fontSize: run.size * scale,
          fontWeight: run.bold ? ui.FontWeight.bold : ui.FontWeight.normal,
          color: ui.Color.from(
            alpha: run.color.alpha,
            red: run.color.red,
            green: run.color.green,
            blue: run.color.blue,
          ),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: run.centered ? ui.TextAlign.center : ui.TextAlign.left,
      maxLines: run.lines,
    );
    try {
      painter.layout(minWidth: width.toDouble(), maxWidth: width.toDouble());
      final height = painter.height.ceil();
      final recorder = ui.PictureRecorder();
      painter.paint(ui.Canvas(recorder), ui.Offset.zero);
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(width, height);
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          if (png == null)
            throw StateError('Could not render Bengali PDF text');
          return (png: png, height: height / scale);
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      painter.dispose();
    }
  }
}
