import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// Roboto for the PDFs: unlike the built-in PDF font it has the ₹ sign.
/// Loaded once from the app's assets. If it can't be loaded, the PDF falls
/// back to the built-in font and amounts are written "Rs".
class PdfFonts {
  PdfFonts._();

  static pw.ThemeData? _theme;
  static bool _tried = false;

  /// The theme to pass to a pw.Document, or null when Roboto isn't there.
  static Future<pw.ThemeData?> theme() async {
    if (_tried) return _theme;
    _tried = true;
    try {
      final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
      _theme = pw.ThemeData.withFont(
        base: pw.Font.ttf(regular),
        bold: pw.Font.ttf(bold),
      );
    } catch (_) {
      _theme = null;
    }
    return _theme;
  }

  /// The money sign the current PDF can print.
  static String get rupee => _theme == null ? 'Rs ' : '₹';
}
