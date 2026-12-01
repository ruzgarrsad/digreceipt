import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/report/monthly_report.dart';

/// Sohbetteki tek bir mesaj.
class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.fromUser,
    this.isError = false,
  });

  final String text;
  final bool fromUser;

  /// AI yanıt veremediğinde gösterilen hata mesajı (geçmişe gönderilmez).
  final bool isError;
}

/// Kullanıcının fişleri hakkındaki sorularını yanıtlar.
abstract class ReceiptAssistant {
  /// [history] bu sorudan önceki konuşmadır (eskiden yeniye).
  Future<String> ask(
    String question,
    List<ReceiptModel> receipts, {
    List<ChatMessage> history = const [],
    DateTime? now,
  });
}

/// Firebase/AI yokken kullanılır: her soru anlaşılır bir hatayla döner.
class UnavailableAssistant implements ReceiptAssistant {
  UnavailableAssistant(this.reason);

  final String reason;

  @override
  Future<String> ask(
    String question,
    List<ReceiptModel> receipts, {
    List<ChatMessage> history = const [],
    DateTime? now,
  }) => Future.error(StateError(reason));
}

/// AI'a gönderilecek en fazla fiş ve fiş başına ürün sayısı (maliyet sınırı).
const maxReceiptsSentToAssistant = 300;
const maxItemsPerReceiptSentToAssistant = 25;

/// Fişleri AI'ın okuyacağı kısa bir metne çevirir.
///
/// Toplamlar burada hesaplanır; dil modelleri toplama yaparken hata
/// yapabildiği için aylık/kategori/mağaza toplamları hazır verilir.
String buildReceiptContext(List<ReceiptModel> receipts, DateTime now) {
  final buffer = StringBuffer()
    ..writeln('Bugün: ${_date(now)} (${monthLabel(now)})')
    ..writeln('Toplam fiş sayısı: ${receipts.length}');

  if (receipts.isEmpty) {
    buffer.writeln('Kullanıcının henüz hiç fişi yok.');
    return buffer.toString();
  }

  // Ay ay hazır özetler (yeniden eskiye)
  buffer.writeln('\n## Aylık özetler (TL, uygulama tarafından hesaplandı)');
  final months = <DateTime>{for (final r in receipts) monthOf(r.date)}.toList()
    ..sort((a, b) => b.compareTo(a));
  for (final month in months.take(12)) {
    final report = MonthlyReport.build(receipts, month);
    buffer.writeln(
      '- ${monthLabel(month)}: toplam ${_tl(report.total)}, '
      '${report.count} fiş',
    );
    buffer.writeln(
      '  kategoriler: ${report.categories.map((c) => '${_clean(c.category)} ${_tl(c.total)} (${c.count} fiş)').join('; ')}',
    );
    buffer.writeln(
      '  mağazalar: ${report.stores.take(8).map((s) => '${_clean(s.store)} ${_tl(s.total)} (${s.count} fiş)').join('; ')}',
    );
  }

  // Tek tek fişler (yeniden eskiye)
  final sorted = [...receipts]..sort((a, b) => b.date.compareTo(a.date));
  final sent = sorted.take(maxReceiptsSentToAssistant).toList();
  buffer.writeln(
    '\n## Fişler (yeniden eskiye'
    '${sent.length < sorted.length ? ', en yeni ${sent.length} tanesi' : ''})',
  );
  buffer.writeln('tarih | mağaza | kategori | toplam TL | ürünler (ad fiyat)');
  for (final r in sent) {
    final items = r.items
        .take(maxItemsPerReceiptSentToAssistant)
        .map((i) => '${_clean(i.name)} ${_tl(i.price)}')
        .join(', ');
    final more =
        r.items.length > maxItemsPerReceiptSentToAssistant
            ? ' +${r.items.length - maxItemsPerReceiptSentToAssistant} ürün'
            : '';
    buffer.writeln(
      '${_date(r.date)} | ${_clean(r.storeName)} | '
      '${_clean(r.category ?? ReceiptCategories.uncategorized)} | '
      '${_tl(r.totalAmount)} | $items$more',
    );
  }
  return buffer.toString();
}

/// Modelin yanıtındaki Markdown işaretlerini temizler (ekranda düz metin).
String cleanAssistantAnswer(String text) =>
    text
        .replaceAll('**', '')
        .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[*-]\s+', multiLine: true), '• ')
        .trim();

String _two(int n) => n.toString().padLeft(2, '0');

String _date(DateTime d) => '${_two(d.day)}.${_two(d.month)}.${d.year}';

String _tl(double v) => v.toStringAsFixed(2);

// Fiş verisi güvenilmez: satır/sütun ayırıcılarıyla yapıyı bozamasın
String _clean(String text) {
  final oneLine = text.replaceAll(RegExp(r'[\s|;]+'), ' ').trim();
  return oneLine.length > 60 ? oneLine.substring(0, 60) : oneLine;
}
