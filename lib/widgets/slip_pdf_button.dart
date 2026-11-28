import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'sheet_widgets.dart';

/// "PDF" button for a slip page's top bar, styled like Khata's. Tapping it
/// asks Share or Save or print, then makes the PDF with [build].
class SlipPdfButton extends StatefulWidget {
  /// File name without ".pdf", e.g. "RubberLink-S-0008".
  final String fileName;
  final Future<Uint8List> Function() build;

  const SlipPdfButton({super.key, required this.fileName, required this.build});

  @override
  State<SlipPdfButton> createState() => _SlipPdfButtonState();
}

class _SlipPdfButtonState extends State<SlipPdfButton> {
  static const green = Color(0xFF1F6B45);
  bool busy = false;

  Future<void> _open() async {
    final share = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: SheetStyle.background,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined, color: green),
              title: const Text('Share'),
              subtitle: const Text('Send on WhatsApp, email…'),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.print_outlined, color: green),
              title: const Text('Save or print'),
              subtitle: const Text('Save the PDF on this phone, or print it'),
              onTap: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (share == null || !mounted) return;

    setState(() => busy = true);
    try {
      final bytes = await widget.build();
      final name = '${widget.fileName}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: name);
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not make the PDF. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: OutlinedButton.icon(
        onPressed: busy ? null : _open,
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: green),
              )
            : const Icon(Icons.picture_as_pdf_outlined, size: 18),
        label: const Text('PDF'),
        style: OutlinedButton.styleFrom(
          foregroundColor: green,
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFCFE0D5), width: 1.5),
          shape: const StadiumBorder(),
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
