import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';

const turkishMonths = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// "Kasım 2026"
String monthLabel(DateTime month) =>
    '${turkishMonths[month.month - 1]} ${month.year}';

/// "Kas"
String shortMonthLabel(DateTime month) =>
    turkishMonths[month.month - 1].substring(0, 3);

/// Ayın ilk günü (saat bilgisi olmadan).
DateTime monthOf(DateTime date) => DateTime(date.year, date.month);

DateTime addMonths(DateTime month, int delta) =>
    DateTime(month.year, month.month + delta);

class CategoryTotal {
  const CategoryTotal(this.category, this.total, this.count);
  final String category;
  final double total;
  final int count;
}

class StoreTotal {
  const StoreTotal(this.store, this.total, this.count);
  final String store;
  final double total;
  final int count;
}

class MonthTotal {
  const MonthTotal(this.month, this.total);
  final DateTime month;
  final double total;
}

/// Bir ayın harcama özeti. Saf hesaplama; arayüzden bağımsızdır.
class MonthlyReport {
  MonthlyReport._({
    required this.month,
    required this.receipts,
    required this.total,
    required this.previousTotal,
    required this.categories,
    required this.stores,
    required this.trend,
  });

  /// Raporun ayı (ayın ilk günü).
  final DateTime month;

  /// O aya ait fişler, yeniden eskiye.
  final List<ReceiptModel> receipts;

  final double total;

  /// Önceki ayın toplamı; önceki ayda hiç fiş yoksa `null`.
  final double? previousTotal;

  /// Kategorilere göre toplamlar, büyükten küçüğe.
  final List<CategoryTotal> categories;

  /// Mağazalara göre toplamlar, büyükten küçüğe.
  final List<StoreTotal> stores;

  /// Bu ay dahil son [trendLength] ayın toplamları, eskiden yeniye.
  final List<MonthTotal> trend;

  static const trendLength = 6;

  int get count => receipts.length;

  double get average => count == 0 ? 0 : total / count;

  /// Önceki aya göre değişim oranı (0.25 = %25 artış). Karşılaştırma
  /// yapılamıyorsa `null`.
  double? get changeRatio {
    final previous = previousTotal;
    if (previous == null || previous == 0) return null;
    return (total - previous) / previous;
  }

  /// En yüksek tutarlı fiş; ay boşsa `null`.
  ReceiptModel? get largestReceipt =>
      receipts.isEmpty
          ? null
          : receipts.reduce((a, b) => b.totalAmount > a.totalAmount ? b : a);

  factory MonthlyReport.build(List<ReceiptModel> all, DateTime month) {
    final target = monthOf(month);

    final byMonth = <DateTime, List<ReceiptModel>>{};
    for (final r in all) {
      byMonth.putIfAbsent(monthOf(r.date), () => []).add(r);
    }
    double sum(Iterable<ReceiptModel> list) =>
        list.fold(0, (s, r) => s + r.totalAmount);

    final receipts = [...?byMonth[target]]
      ..sort((a, b) => b.date.compareTo(a.date));
    final previous = byMonth[addMonths(target, -1)];

    final categoryTotals = <String, (double, int)>{};
    final storeTotals = <String, (double, int)>{};
    for (final r in receipts) {
      final category = r.category ?? ReceiptCategories.uncategorized;
      final c = categoryTotals[category] ?? (0, 0);
      categoryTotals[category] = (c.$1 + r.totalAmount, c.$2 + 1);

      final store = r.storeName.trim().isEmpty ? 'Bilinmeyen' : r.storeName;
      final s = storeTotals[store] ?? (0, 0);
      storeTotals[store] = (s.$1 + r.totalAmount, s.$2 + 1);
    }

    return MonthlyReport._(
      month: target,
      receipts: receipts,
      total: sum(receipts),
      previousTotal: previous == null ? null : sum(previous),
      categories: [
        for (final e in categoryTotals.entries)
          CategoryTotal(e.key, e.value.$1, e.value.$2),
      ]..sort((a, b) => b.total.compareTo(a.total)),
      stores: [
        for (final e in storeTotals.entries)
          StoreTotal(e.key, e.value.$1, e.value.$2),
      ]..sort((a, b) => b.total.compareTo(a.total)),
      trend: [
        for (var i = trendLength - 1; i >= 0; i--)
          MonthTotal(
            addMonths(target, -i),
            sum(byMonth[addMonths(target, -i)] ?? const []),
          ),
      ],
    );
  }
}

/// Rapor ekranında gezilebilecek ilk ay: en eski fişin ayı (fiş yoksa bu ay).
DateTime earliestMonth(List<ReceiptModel> receipts, DateTime now) {
  var earliest = monthOf(now);
  for (final r in receipts) {
    final m = monthOf(r.date);
    if (m.isBefore(earliest)) earliest = m;
  }
  return earliest;
}

/// Türkçe büyük/küçük harf ve aksan farkını yok sayan arama anahtarı.
String searchKey(String text) =>
    text
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .trim();

/// Fiş, aramadaki tüm kelimelerle eşleşiyor mu? Mağaza adı, ürün adları,
/// kategoriler, tarih (gg/aa/yyyy) ve tutarda arar.
bool receiptMatches(ReceiptModel receipt, String query) {
  final words = searchKey(
    query,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;

  final d = receipt.date;
  String two(int n) => n.toString().padLeft(2, '0');
  final amount = receipt.totalAmount.toStringAsFixed(2);
  final haystack = searchKey(
    [
      receipt.storeName,
      receipt.category ?? '',
      for (final item in receipt.items) ...[item.name, item.category ?? ''],
      '${two(d.day)}/${two(d.month)}/${d.year}',
      turkishMonths[d.month - 1],
      amount,
      amount.replaceAll('.', ','),
    ].join(' | '),
  );
  return words.every(haystack.contains);
}
