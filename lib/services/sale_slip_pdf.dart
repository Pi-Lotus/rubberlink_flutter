import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/formatters.dart';
import '../models/purchase.dart';
import '../models/sale.dart';
import 'pdf_brand.dart';
import 'pdf_fonts.dart';

/// A one-page sale slip: buyer, rubber, deductions, total, money got and
/// what's still due.
Future<Uint8List> buildSaleSlipPdf(Sale sale) => _buildSlip(
  title: 'Sale slip',
  number: sale.saleNumber,
  date: sale.date,
  partyLabel: 'Buyer',
  party: sale.buyer,
  productType: sale.productType,
  kg: sale.kg,
  paidKg: sale.paidKg,
  rate: sale.rate,
  gross: sale.gross,
  total: sale.net,
  deductions: sale.deductions,
  moneyLabel: 'Received',
  money: sale.received,
  left: sale.due,
  leftLabel: 'Due',
  dueDate: sale.dueDate,
  stamp: true,
);

/// A one-page purchase slip, laid out like the sale slip.
Future<Uint8List> buildPurchaseSlipPdf(Purchase p) => _buildSlip(
  title: 'Purchase slip',
  number: p.purchaseNumber,
  date: p.date,
  partyLabel: 'Seller',
  party: p.seller,
  productType: p.productType,
  kg: p.kg,
  paidKg: p.paidKg,
  rate: p.rate,
  gross: p.gross,
  total: p.amount,
  deductions: p.deductions,
  moneyLabel: 'Paid',
  money: p.paid,
  left: p.owed,
  leftLabel: 'Owe by',
  dueDate: p.dueDate,
  stockNote: p.lotNumber == null
      ? null
      : '${formatKg(p.paidKg)} added to My Stock as ${p.lotNumber}',
  stamp: true,
);

/// Uses Roboto so amounts show ₹; "Rs" only if the font can't load.
Future<Uint8List> _buildSlip({
  required String title,
  required String number,
  required DateTime date,
  required String partyLabel,
  required String party,
  required String productType,
  required double kg,
  required double paidKg,
  required double rate,
  required double gross,
  required double total,
  required List<SaleDeduction> deductions,
  required String moneyLabel,
  required double money,
  required double left,
  required String leftLabel,
  required DateTime dueDate,
  String? stockNote,
  bool stamp = false,
}) async {
  final theme = await PdfFonts.theme();
  final rupee = PdfFonts.rupee;
  String rs(double v) =>
      '${v < 0 ? '-' : ''}${formatRupees(v.abs()).replaceFirst('₹', rupee)}';
  final rateText = rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 1);

  const green = PdfColor.fromInt(0xFF1F6B45);
  const muted = PdfColor.fromInt(0xFF5D6A61);
  const orange = PdfColor.fromInt(0xFFB87512);

  pw.Widget line(String k, String v, {bool bold = false, PdfColor? color}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                k,
                style: pw.TextStyle(
                  fontWeight: bold ? pw.FontWeight.bold : null,
                  color: color,
                ),
              ),
            ),
            pw.Text(
              v,
              style: pw.TextStyle(
                fontWeight: bold ? pw.FontWeight.bold : null,
                color: color,
              ),
            ),
          ],
        ),
      );

  pw.Widget rule() => pw.Container(
    margin: const pw.EdgeInsets.symmetric(vertical: 6),
    height: 1,
    color: const PdfColor.fromInt(0xFFC9D2CC),
  );

  final doc = pw.Document(
    title: '$title $number',
    author: 'RubberLink',
    theme: theme,
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          rubberLinkHeader(
            title: title,
            subtitle: '$number · ${formatDate(date)}',
          ),
          line(partyLabel, party, bold: true),
          rule(),
          line('$productType weighed', formatKg(kg)),
          for (final d in deductions.where((d) => d.isKg))
            line(d.reason, '-${formatKg(d.amount)}'),
          line('${formatKg(paidKg)} x $rupee$rateText', rs(gross)),
          for (final d in deductions.where((d) => !d.isKg))
            line(d.reason, rs(-d.amount)),
          rule(),
          line('Total', rs(total), bold: true),
          if (money > 0) line(moneyLabel, rs(money)),
          left < 0.5
              ? line('Fully paid', '', color: green)
              : line(
                  '$leftLabel ${formatDate(dueDate)}',
                  rs(left),
                  bold: true,
                  color: orange,
                ),
          if (stockNote != null) ...[
            pw.SizedBox(height: 10),
            pw.Text(stockNote, style: const pw.TextStyle(color: muted)),
          ],
          // RubberLink stamp at the bottom right of the page.
          if (stamp) ...[
            pw.Spacer(),
            pw.Align(
              alignment: pw.Alignment.bottomRight,
              child: rubberLinkStamp(bottom: number),
            ),
          ],
        ],
      ),
    ),
  );
  return doc.save();
}
