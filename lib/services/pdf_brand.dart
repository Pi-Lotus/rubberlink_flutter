import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _green = PdfColor.fromInt(0xFF1F6B45);
const _muted = PdfColor.fromInt(0xFF5D6A61);

/// The app's mark: the same leaf as Icons.eco on the home screen.
const _leafSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path fill="#1F6B45" d="M6.05 8.05c-2.73 2.73-2.73 7.15-.02 9.88 '
    '1.47-3.4 4.09-6.24 7.37-7.93-2.78 2.34-4.73 5.61-5.39 9.32 '
    '2.6 1.23 5.8.78 7.95-1.37C19.43 14.47 20 4 20 4S9.53 4.57 6.05 8.05z"/>'
    '</svg>';

/// RubberLink header for every PDF page: the leaf and "RubberLink" on the
/// left like the app's home screen, [title] and [subtitle] on the right,
/// and a green line under it.
pw.Widget rubberLinkHeader({required String title, String? subtitle}) =>
    pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _green, width: 1.5)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SvgImage(svg: _leafSvg, width: 24, height: 24),
          pw.SizedBox(width: 6),
          pw.Text(
            'RubberLink',
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: _green,
            ),
          ),
          pw.Spacer(),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (subtitle != null)
                pw.Text(
                  subtitle,
                  style: const pw.TextStyle(fontSize: 9, color: _muted),
                ),
            ],
          ),
        ],
      ),
    );

/// A round RubberLink stamp, slightly tilted like an inked rubber stamp:
/// a double green ring with "RUBBERLINK", the app's leaf and [bottom]
/// (e.g. the slip number).
pw.Widget rubberLinkStamp({required String bottom}) => pw.Transform.rotate(
  angle: -0.21,
  child: pw.Container(
    width: 96,
    height: 96,
    padding: const pw.EdgeInsets.all(4),
    decoration: pw.BoxDecoration(
      shape: pw.BoxShape.circle,
      border: pw.Border.all(color: _green, width: 2),
    ),
    child: pw.Container(
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: _green, width: 0.8),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(
            'RUBBERLINK',
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: _green,
              letterSpacing: 1,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.SvgImage(svg: _leafSvg, width: 26, height: 26),
          pw.SizedBox(height: 3),
          pw.Text(
            bottom,
            style: pw.TextStyle(
              fontSize: 7,
              fontWeight: pw.FontWeight.bold,
              color: _green,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    ),
  ),
);
