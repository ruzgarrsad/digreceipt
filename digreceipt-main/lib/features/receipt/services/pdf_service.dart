import 'package:flutter/services.dart' show rootBundle, Uint8List;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';

import '../data/models/receipt_model.dart';

class PdfService {
  static Future<Uint8List> generateReceiptPdf(ReceiptModel receipt) async {
    final pdf = pw.Document();

    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

    // Uygulamaya gömülü Roboto: Türkçe karakterleri (ş, ğ, ı, İ) ve ₺ işaretini
    // destekler, internet gerektirmez.
    final pw.Font defaultFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final pw.Font boldFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );

    // ÇÖZÜM: 80mm'lik fiş formatını dijitalde 3 katına (x3) ölçeklendiriyoruz
    final double scale = 3.0;

    pdf.addPage(
      pw.Page(
        // Genişliği 3 katına çıkarıyoruz, yükseklik sonsuz (içeriğe göre uzar)
        pageFormat: PdfPageFormat(
          80 * PdfPageFormat.mm * scale,
          double.infinity,
        ),
        margin: pw.EdgeInsets.all(16 * scale),
        theme: pw.ThemeData.withFont(base: defaultFont, bold: boldFont),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // --- BAŞLIK ---
              pw.Center(
                child: pw.Text(
                  receipt.storeName.toUpperCase(),
                  style: pw.TextStyle(
                    fontSize: 16 * scale,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (receipt.category != null)
                pw.Center(
                  child: pw.Text(
                    receipt.category!,
                    style: pw.TextStyle(
                      fontSize: 9 * scale,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),
              pw.SizedBox(height: 4 * scale),
              pw.Center(
                child: pw.Text(
                  'TEŞEKKÜR EDERİZ',
                  style: pw.TextStyle(fontSize: 10 * scale),
                ),
              ),
              pw.SizedBox(height: 12 * scale),

              // --- TARİH VE FİŞ NO ---
              pw.Text(
                'Tarih: ${dateFormat.format(receipt.date)}',
                style: pw.TextStyle(fontSize: 10 * scale),
              ),
              pw.Text(
                'Fiş No: ${receipt.displayNumber}',
                style: pw.TextStyle(fontSize: 10 * scale),
              ),
              pw.Divider(
                thickness: 1 * scale,
                borderStyle: pw.BorderStyle.dashed,
              ),
              pw.SizedBox(height: 8 * scale),

              // --- ÜRÜN LİSTESİ ---
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'ÜRÜN',
                    style: pw.TextStyle(
                      fontSize: 10 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'FİYAT',
                    style: pw.TextStyle(
                      fontSize: 10 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 4 * scale),
              ...receipt.items.map((item) {
                return pw.Padding(
                  padding: pw.EdgeInsets.symmetric(vertical: 2 * scale),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              item.name,
                              style: pw.TextStyle(fontSize: 10 * scale),
                            ),
                            if (item.category != null)
                              pw.Text(
                                item.category!,
                                style: pw.TextStyle(
                                  fontSize: 7 * scale,
                                  color: PdfColors.grey600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      pw.Text(
                        currencyFormat.format(item.price),
                        style: pw.TextStyle(fontSize: 10 * scale),
                      ),
                    ],
                  ),
                );
              }),

              pw.SizedBox(height: 8 * scale),
              pw.Divider(
                thickness: 1 * scale,
                borderStyle: pw.BorderStyle.dashed,
              ),
              pw.SizedBox(height: 8 * scale),

              // --- TOPLAM TUTAR ---
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOPLAM:',
                    style: pw.TextStyle(
                      fontSize: 14 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    currencyFormat.format(receipt.totalAmount),
                    style: pw.TextStyle(
                      fontSize: 14 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 20 * scale),

              // --- ALT BİLGİ ---
              pw.Center(
                child: pw.Text(
                  'Bu fiş DigReceipt ile\nçevreci olarak dijitalleştirilmiştir.',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 8 * scale,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }
}
