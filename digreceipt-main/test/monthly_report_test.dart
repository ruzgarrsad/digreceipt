import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/report/monthly_report.dart';
import 'package:flutter_test/flutter_test.dart';

ReceiptModel receipt(
  String store,
  double total,
  DateTime date, {
  String? category,
  List<String> items = const [],
}) => ReceiptModel(
  localId: '$store-${date.toIso8601String()}-$total',
  id: '',
  storeName: store,
  totalAmount: total,
  date: date,
  category: category,
  items: [for (final i in items) ReceiptItem(name: i, price: 1)],
);

void main() {
  final all = [
    receipt('Migros', 200, DateTime(2026, 11, 3), category: 'Market'),
    receipt('Migros', 100, DateTime(2026, 11, 20), category: 'Market'),
    receipt('Shell', 900, DateTime(2026, 11, 12), category: 'Akaryakıt'),
    receipt('Starbucks', 150, DateTime(2026, 11, 25)),
    receipt('Migros', 400, DateTime(2026, 10, 8), category: 'Market'),
    receipt('Gratis', 50, DateTime(2026, 7, 1), category: 'Kozmetik'),
  ];

  group('MonthlyReport', () {
    final report = MonthlyReport.build(all, DateTime(2026, 11, 18));

    test('ayın toplamı, sayısı ve ortalaması', () {
      expect(report.month, DateTime(2026, 11));
      expect(report.count, 4);
      expect(report.total, 1350);
      expect(report.average, 337.5);
      expect(report.largestReceipt?.storeName, 'Shell');
    });

    test('fişler yeniden eskiye sıralı', () {
      expect(report.receipts.first.storeName, 'Starbucks');
      expect(report.receipts.last.date, DateTime(2026, 11, 3));
    });

    test('önceki aya göre değişim', () {
      expect(report.previousTotal, 400);
      expect(report.changeRatio, closeTo(2.375, 1e-9));
    });

    test('kategoriler büyükten küçüğe, kategorisiz dahil', () {
      expect(
        [for (final c in report.categories) c.category],
        ['Akaryakıt', 'Market', 'Kategorisiz'],
      );
      expect(report.categories[1].total, 300);
      expect(report.categories[1].count, 2);
    });

    test('mağazalar büyükten küçüğe', () {
      expect(report.stores.first.store, 'Shell');
      expect(report.stores[1].store, 'Migros');
      expect(report.stores[1].count, 2);
    });

    test('son 6 ayın trendi, boş aylar 0', () {
      expect(report.trend.length, 6);
      expect(report.trend.first.month, DateTime(2026, 6));
      expect(report.trend.last.month, DateTime(2026, 11));
      expect([for (final m in report.trend) m.total], [0, 50, 0, 0, 400, 1350]);
    });

    test('fişi olmayan ay ve karşılaştırılamayan değişim', () {
      final empty = MonthlyReport.build(all, DateTime(2026, 9));
      expect(empty.count, 0);
      expect(empty.total, 0);
      expect(empty.average, 0);
      expect(empty.largestReceipt, isNull);
      expect(empty.previousTotal, isNull);
      expect(empty.changeRatio, isNull);
    });

    test('yıl geçişi: Ocak raporu Aralık ile karşılaştırılır', () {
      final report = MonthlyReport.build([
        receipt('A', 100, DateTime(2026, 12, 31)),
        receipt('B', 150, DateTime(2027, 1, 1)),
      ], DateTime(2027, 1, 15));
      expect(report.previousTotal, 100);
      expect(report.changeRatio, closeTo(0.5, 1e-9));
    });
  });

  test('en eski ay', () {
    expect(earliestMonth(all, DateTime(2026, 11, 25)), DateTime(2026, 7));
    expect(earliestMonth([], DateTime(2026, 11, 25)), DateTime(2026, 11));
  });

  test('ay etiketleri Türkçe', () {
    expect(monthLabel(DateTime(2026, 2, 14)), 'Şubat 2026');
    expect(shortMonthLabel(DateTime(2026, 8)), 'Ağu');
  });

  group('arama', () {
    final r = receipt(
      'Şok Market',
      1375.5,
      DateTime(2026, 11, 25),
      category: 'Market',
      items: ['Çikolata', 'Islak Mendil'],
    );

    test('mağaza adında Türkçe karakterlerden bağımsız arar', () {
      expect(receiptMatches(r, 'şok'), isTrue);
      expect(receiptMatches(r, 'SOK'), isTrue);
      expect(receiptMatches(r, 'ŞOK MARKET'), isTrue);
    });

    test('ürün adı, kategori, tarih ve tutarda arar', () {
      expect(receiptMatches(r, 'cikolata'), isTrue);
      expect(receiptMatches(r, 'ıslak'), isTrue);
      expect(receiptMatches(r, 'market'), isTrue);
      expect(receiptMatches(r, '25/11'), isTrue);
      expect(receiptMatches(r, 'kasım'), isTrue);
      expect(receiptMatches(r, '1375'), isTrue);
      expect(receiptMatches(r, '1375,50'), isTrue);
    });

    test('tüm kelimeler eşleşmeli; boş arama her şeyi gösterir', () {
      expect(receiptMatches(r, 'şok çikolata'), isTrue);
      expect(receiptMatches(r, 'şok benzin'), isFalse);
      expect(receiptMatches(r, '   '), isTrue);
    });
  });
}
