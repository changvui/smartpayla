import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Draws the paper a demonstration bill would have had.
///
/// The demo ledger is inserted by a button, so no human ever photographs those
/// sales. Without an image the form's evidence slot stays empty and the
/// statement shows "No photo", which makes a working module look unfinished.
/// A bill is drawn here instead, with the same fields a photographed one
/// carries: shop, bill number, date, customer, line items and a total.
class DemoEvidence {
  static const int _width = 640;
  static const int _height = 880;

  static Future<String> cashBill({
    required String shopName,
    required String customer,
    required String billNo,
    required DateTime date,
    required List<(String, int, double)> lines,
    required double total,
    bool paid = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const width = _width * 1.0;
    const height = _height * 1.0;

    // Paper and edge
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFFDFDFB),
    );
    canvas.drawRect(
      Rect.fromLTWH(20, 20, width - 40, height - 40),
      Paint()
        ..color = const Color(0xFFD9D6CC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    _text(canvas, shopName.isEmpty ? 'SmartPayLA' : shopName, 48, 58,
        size: 30, bold: true, color: const Color(0xFF1F2937), maxWidth: 540);
    _text(canvas, 'CASH BILL', 48, 100,
        size: 16, color: const Color(0xFF6B7280), letterSpacing: 3);

    _rule(canvas, 138, width);

    _label(canvas, 'Bill no.', billNo, 48, 158);
    _label(canvas, 'Date', _date(date), 340, 158);
    _label(canvas, 'Customer', customer, 48, 200);

    _rule(canvas, 246, width);

    // Column headings
    double y = 262;
    _text(canvas, 'Item', 48, y, size: 14, bold: true, color: const Color(0xFF6B7280));
    _text(canvas, 'Qty', 430, y,
        size: 14, bold: true, color: const Color(0xFF6B7280), rightAlign: true);
    _text(canvas, 'Price', 510, y,
        size: 14, bold: true, color: const Color(0xFF6B7280), rightAlign: true);
    _text(canvas, 'Amount', width - 48, y,
        size: 14, bold: true, color: const Color(0xFF6B7280), rightAlign: true);
    _rule(canvas, y + 24, width);
    y += 44;

    for (final (name, qty, price) in lines) {
      _text(canvas, name, 48, y, size: 15, color: const Color(0xFF111827), maxWidth: 330);
      _text(canvas, '$qty', 430, y,
          size: 15, color: const Color(0xFF111827), rightAlign: true);
      _text(canvas, price.toStringAsFixed(2), 510, y,
          size: 15, color: const Color(0xFF111827), rightAlign: true);
      _text(canvas, (qty * price).toStringAsFixed(2), width - 48, y,
          size: 15, color: const Color(0xFF111827), rightAlign: true);
      y += 38;
    }

    y = y < 520 ? 520 : y + 20;
    _rule(canvas, y, width);
    y += 34;

    _text(canvas, 'TOTAL', 48, y, size: 18, bold: true, color: const Color(0xFF111827));
    _text(canvas, 'RM ${total.toStringAsFixed(2)}', width - 48, y,
        size: 24, bold: true, color: const Color(0xFF111827), rightAlign: true);
    y += 54;

    if (paid) {
      canvas.save();
      canvas.translate(430, y + 60);
      canvas.rotate(-0.18);
      canvas.drawRect(
        Rect.fromLTWH(-10, -10, 190, 56),
        Paint()
          ..color = const Color(0xFF15803D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      _text(canvas, 'PAID', 24, 2, size: 30, bold: true, color: const Color(0xFF15803D));
      canvas.restore();
      y += 40;
    }

    _text(canvas, 'Received by', 48, height - 150,
        size: 13, color: const Color(0xFF6B7280));
    canvas.drawLine(
      const Offset(48, height - 116),
      Offset(width - 48, height - 116),
      Paint()
        ..color = const Color(0xFF9CA3AF)
        ..strokeWidth = 1.5,
    );
    _text(canvas, 'Signature', 48, height - 106,
        size: 12, color: const Color(0xFF9CA3AF));
    _text(canvas, 'Demo data - SmartPayLA', 48, height - 64,
        size: 12, color: const Color(0xFFB0B7C3));

    final picture = recorder.endRecording();
    final image = await picture.toImage(_width, _height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw StateError('Could not draw the demo bill');
    return 'data:image/png;base64,${base64Encode(bytes.buffer.asUint8List())}';
  }

  static String _date(DateTime at) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)}/${at.year}';
  }

  static void _label(Canvas canvas, String label, String value, double x, double y) {
    _text(canvas, '$label  ', x, y,
        size: 12, color: const Color(0xFF9CA3AF));
    _text(canvas, value, x + _measure('$label  ', 12), y,
        size: 15, color: const Color(0xFF111827));
  }

  static double _measure(String text, double size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size)),
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width;
  }

  static void _rule(Canvas canvas, double y, double width) {
    canvas.drawLine(
      Offset(48, y),
      Offset(width - 48, y),
      Paint()
        ..color = const Color(0xFFE5E7EB)
        ..strokeWidth = 1.5,
    );
  }

  static void _text(
    Canvas canvas,
    String text,
    double x,
    double y, {
    double size = 14,
    Color color = const Color(0xFF111827),
    bool bold = false,
    double letterSpacing = 0,
    double maxWidth = 0,
    bool rightAlign = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          letterSpacing: letterSpacing,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxWidth > 0 ? 2 : 1,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth > 0 ? maxWidth : double.infinity);
    painter.paint(canvas, Offset(rightAlign ? x - painter.width : x, y));
  }
}
