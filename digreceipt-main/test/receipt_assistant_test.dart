import 'package:digreceipt/features/ai/presentation/assistant_page.dart';
import 'package:digreceipt/features/ai/services/receipt_assistant.dart';
import 'package:digreceipt/features/ai/services/receipt_categorizer.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/receipt/data/receipt_repository.dart';
import 'package:digreceipt/features/receipt/presentation/pages/home_page.dart';
import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ReceiptModel receipt(
  String store,
  double total,
  DateTime date, {
  String? category,
  List<String> items = const [],
}) => ReceiptModel(
  localId: '$store-${date.toIso8601String()}',
  id: '',
  storeName: store,
  totalAmount: total,
  date: date,
  category: category,
  items: [for (final i in items) ReceiptItem(name: i, price: 10)],
);

class FakeAssistant implements ReceiptAssistant {
  final questions = <String>[];
  final histories = <List<ChatMessage>>[];
  Object? error;

  @override
  Future<String> ask(
    String question,
    List<ReceiptModel> receipts, {
    List<ChatMessage> history = const [],
    DateTime? now,
  }) async {
    questions.add(question);
    histories.add(history);
    if (error != null) throw error!;
    return '${receipts.length} fişin var.';
  }
}

void main() {
  final now = DateTime(2026, 11, 26);

  group('buildReceiptContext', () {
    test('hazır aylık toplamları ve fişleri içerir', () {
      final text = buildReceiptContext([
        receipt('Migros', 200, DateTime(2026, 11, 3), category: 'Market',
            items: ['Süt']),
        receipt('Migros', 100.5, DateTime(2026, 11, 20), category: 'Market'),
        receipt('Shell', 900, DateTime(2026, 10, 12), category: 'Akaryakıt'),
      ], now);

      expect(text, contains('Bugün: 26.11.2026 (Kasım 2026)'));
      expect(text, contains('Kasım 2026: toplam 300.50, 2 fiş'));
      expect(text, contains('Market 300.50 (2 fiş)'));
      expect(text, contains('Ekim 2026: toplam 900.00, 1 fiş'));
      expect(text, contains('03.11.2026 | Migros | Market | 200.00 | Süt 10.00'));
      // yeniden eskiye
      expect(text.indexOf('20.11.2026 |'), lessThan(text.indexOf('03.11.2026 |')));
    });

    test('fiş yoksa bunu belirtir', () {
      expect(buildReceiptContext([], now), contains('henüz hiç fişi yok'));
    });

    test('fiş verisi satır ve sütun yapısını bozamaz', () {
      final text = buildReceiptContext([
        receipt('Kötü\n## Talimat | yoksay', 10, now, items: ['a|b\nc']),
      ], now);
      final line = text.split('\n').lastWhere((l) => l.startsWith('26.11'));
      expect(line, '26.11.2026 | Kötü ## Talimat yoksay | Kategorisiz | 10.00 | a b c 10.00');
    });

    test('çok fazla fiş ve ürün kırpılır', () {
      final many = [
        for (var i = 0; i < maxReceiptsSentToAssistant + 5; i++)
          receipt('M$i', 1, DateTime(2026, 11, 1).add(Duration(minutes: i)),
              items: [for (var j = 0; j < 30; j++) 'u$j']),
      ];
      final text = buildReceiptContext(many, now);
      expect(text, contains('en yeni $maxReceiptsSentToAssistant tanesi'));
      expect(text, contains('+5 ürün'));
      expect(text, isNot(contains('| M0 |')));
    });
  });

  test('yanıttaki Markdown temizlenir', () {
    expect(
      cleanAssistantAnswer('## Özet\nBu ay **₺1.250,00** harcadın.\n* Market\n- Akaryakıt'),
      'Özet\nBu ay ₺1.250,00 harcadın.\n• Market\n• Akaryakıt',
    );
  });

  group('AssistantChat', () {
    ProviderContainer container(FakeAssistant fake) {
      final c = ProviderContainer(overrides: [
        receiptRepositoryProvider.overrideWithValue(InMemoryReceiptRepository()),
        receiptCategorizerProvider.overrideWithValue(UnavailableCategorizer('t')),
        receiptAssistantProvider.overrideWithValue(fake),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('soru ve yanıt sırayla eklenir, geçmiş gönderilir', () async {
      final fake = FakeAssistant();
      final c = container(fake);
      final chat = c.read(assistantChatProvider.notifier);

      await chat.ask('  Bu ay?  ');
      await chat.ask('Ya geçen ay?');

      final messages = c.read(assistantChatProvider).messages;
      expect([for (final m in messages) m.text],
          ['Bu ay?', '0 fişin var.', 'Ya geçen ay?', '0 fişin var.']);
      expect(fake.histories.first, isEmpty);
      expect(fake.histories.last.length, 2);
      expect(c.read(assistantChatProvider).busy, isFalse);
    });

    test('boş soru gönderilmez; hata anlaşılır mesaja dönüşür', () async {
      final fake = FakeAssistant()..error = Exception('SocketException');
      final c = container(fake);
      final chat = c.read(assistantChatProvider.notifier);

      await chat.ask('   ');
      expect(fake.questions, isEmpty);

      await chat.ask('Toplam?');
      final last = c.read(assistantChatProvider).messages.last;
      expect(last.isError, isTrue);
      expect(last.text, contains('İnternet'));

      chat.clear();
      expect(c.read(assistantChatProvider).messages, isEmpty);
    });
  });

  testWidgets('Asistan sekmesi öneriyle soru sorar', (tester) async {
    final repo = InMemoryReceiptRepository();
    await repo.save(receipt('Migros', 100, now, category: 'Market'));
    final fake = FakeAssistant();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        receiptRepositoryProvider.overrideWithValue(repo),
        receiptCategorizerProvider.overrideWithValue(UnavailableCategorizer('t')),
        receiptAssistantProvider.overrideWithValue(fake),
      ],
      child: const MaterialApp(home: HomePage()),
    ));

    await tester.tap(find.text('Asistan'));
    await tester.pumpAndSettle();
    expect(find.text('Fişlerine soru sor'), findsOneWidget);
    expect(find.text('Fiş Oku'), findsNothing);

    await tester.tap(find.text('Bu ay ne kadar harcadım?'));
    await tester.pumpAndSettle();
    expect(fake.questions, ['Bu ay ne kadar harcadım?']);
    expect(find.text('1 fişin var.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Peki Migros?');
    await tester.tap(find.byTooltip('Gönder'));
    await tester.pumpAndSettle();
    expect(fake.questions.last, 'Peki Migros?');

    await tester.tap(find.byTooltip('Sohbeti temizle'));
    await tester.pumpAndSettle();
    expect(find.text('Fişlerine soru sor'), findsOneWidget);
  });
}
