import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/services/khata_report.dart';
import 'package:rubberlink_flutter/services/pdf_fonts.dart';
import 'package:rubberlink_flutter/services/sale_slip_pdf.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDFs load Roboto, so amounts use the ₹ sign', () async {
    expect(await PdfFonts.theme(), isNotNull);
    expect(PdfFonts.rupee, '₹');

    SalesService.instance.clearAll();
    final sale = SalesService.instance.recordOutsideSale(
      buyer: 'PDF Buyer',
      productType: 'RSS 4',
      kg: 10,
      rate: 186,
    );
    final now = DateTime.now();
    final report = await buildKhataReport(from: now, to: now);
    final slip = await buildSaleSlipPdf(sale);
    expect(report.length, greaterThan(1000));
    expect(slip.length, greaterThan(1000));
  });
}
