import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digreceipt/features/ai/services/receipt_categorizer.dart';
import 'package:digreceipt/features/auth/presentation/pages/auth_gate.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/receipt/data/receipt_repository.dart';
import 'package:digreceipt/features/receipt/presentation/pages/home_page.dart';
import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';
import 'package:digreceipt/features/receipt/services/pdf_service.dart';

ReceiptModel stored(String store, String category) =>
    ReceiptModel.fromStorageJson({
      'localId': store,
      'id': '',
      'storeName': store,
      'totalAmount': 100,
      'date': '2026-10-01T10:00:00',
      'items': [
        {'name': 'Ürün', 'price': 100, 'category': 'Gıda'},
      ],
      'category': category,
    });

Widget app(ReceiptRepository repo) => ProviderScope(
  overrides: [
    receiptRepositoryProvider.overrideWithValue(repo),
    receiptCategorizerProvider.overrideWithValue(
      UnavailableCategorizer('test'),
    ),
  ],
  child: const MaterialApp(home: HomePage()),
);

void main() {
  testWidgets('oturum yoksa giriş ekranı görünür', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptRepositoryProvider.overrideWithValue(
            InMemoryReceiptRepository(),
          ),
          receiptCategorizerProvider.overrideWithValue(
            UnavailableCategorizer('test'),
          ),
        ],
        child: const MaterialApp(home: AuthGate()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tekrar hoş geldiniz'), findsOneWidget);
    expect(find.text('E-posta'), findsOneWidget);
    expect(find.text('Şifre'), findsOneWidget);
    expect(find.text('Şifremi unuttum'), findsOneWidget);
    expect(find.text('Google ile devam et'), findsOneWidget);
    expect(find.textContaining('Firebase başlatılamadı'), findsOneWidget);
  });

  testWidgets('demo hesap Firebase olmadan açılır ve örnek fiş ekler', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptRepositoryProvider.overrideWithValue(
            InMemoryReceiptRepository(),
          ),
          receiptCategorizerProvider.overrideWithValue(
            UnavailableCategorizer('test'),
          ),
        ],
        child: const MaterialApp(home: AuthGate()),
      ),
    );
    await tester.pumpAndSettle();

    final demoButton = find.text('Demo hesapla dene');
    await tester.ensureVisible(demoButton);
    await tester.tap(demoButton);
    await tester.pumpAndSettle();

    expect(find.text('Migros'), findsOneWidget);
    expect(find.text('Shell'), findsOneWidget);
    expect(find.text('Starbucks'), findsOneWidget);
  });

  testWidgets('boş liste mesajı görünür', (tester) async {
    await tester.pumpWidget(app(InMemoryReceiptRepository()));
    expect(find.textContaining('Henüz bir fiş okutulmadı'), findsOneWidget);
    expect(find.text('Fiş Oku'), findsOneWidget);
  });

  testWidgets('kategori filtresi çalışır', (tester) async {
    final repo = InMemoryReceiptRepository();
    await repo.save(stored('Migros', 'Market'));
    await repo.save(stored('Shell', 'Akaryakıt'));
    await tester.pumpWidget(app(repo));

    expect(find.text('Tümü (2)'), findsOneWidget);
    expect(find.text('Migros'), findsOneWidget);
    expect(find.text('Shell'), findsOneWidget);

    await tester.tap(find.text('Akaryakıt (1)'));
    await tester.pump();
    expect(find.text('Migros'), findsNothing);
    expect(find.text('Shell'), findsOneWidget);
  });

  testWidgets('fiş arama mağaza ve ürüne göre süzer', (tester) async {
    final repo = InMemoryReceiptRepository();
    await repo.save(stored('Migros', 'Market'));
    await repo.save(stored('Shell', 'Akaryakıt'));
    await tester.pumpWidget(app(repo));

    await tester.tap(find.byTooltip('Fiş ara'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'shell');
    await tester.pump();
    expect(find.text('Migros'), findsNothing);
    expect(find.text('Shell'), findsOneWidget);
    expect(find.textContaining('1 fiş bulundu'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'yok böyle');
    await tester.pump();
    expect(find.textContaining('için fiş bulunamadı'), findsOneWidget);

    await tester.tap(find.byTooltip('Aramayı kapat'));
    await tester.pump();
    expect(find.text('Migros'), findsOneWidget);
    expect(find.text('Shell'), findsOneWidget);
  });

  testWidgets('aylık rapor sekmesi bu ayın toplamını gösterir', (tester) async {
    final repo = InMemoryReceiptRepository();
    final now = DateTime.now();
    for (final (store, category, total) in [
      ('Migros', 'Market', 250.0),
      ('Shell', 'Akaryakıt', 1000.0),
    ]) {
      await repo.save(
        ReceiptModel(
          localId: store,
          id: '',
          storeName: store,
          totalAmount: total,
          date: now,
          items: [ReceiptItem(name: 'Ürün', price: total)],
          category: category,
        ),
      );
    }
    await tester.pumpWidget(app(repo));

    await tester.tap(find.text('Aylık Rapor'));
    await tester.pumpAndSettle();

    expect(find.text('Toplam harcama'), findsOneWidget);
    expect(find.text('₺1.250,00'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('En çok harcanan mağazalar'),
      200,
    );
    expect(find.text('Kategorilere göre'), findsOneWidget);
    // Fiş Oku düğmesi yalnızca Fişler sekmesinde
    expect(find.text('Fiş Oku'), findsNothing);
  });

  testWidgets('kaydırarak silme onay ister', (tester) async {
    final repo = InMemoryReceiptRepository();
    await repo.save(stored('Migros', 'Market'));
    await tester.pumpWidget(app(repo));

    await tester.drag(find.text('Migros'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Fiş silinsin mi?'), findsOneWidget);

    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(find.text('Migros'), findsNothing);
    expect(repo.getAll(), isEmpty);
  });

  testWidgets('fiş detayı kâğıt fiş olarak görünür', (tester) async {
    final repo = InMemoryReceiptRepository();
    await repo.save(stored('Migros', 'Market'));
    await tester.pumpWidget(app(repo));

    await tester.tap(find.text('Migros'));
    await tester.pumpAndSettle();

    expect(find.text('MIGROS'), findsOneWidget);
    expect(find.text('TOPLAM'), findsOneWidget);
    expect(find.text('PDF paylaş'), findsOneWidget);
    expect(find.text('Yazdır'), findsOneWidget);
  });

  test('App Check hatası anlaşılır mesaja çevrilir', () {
    expect(
      describeAiError(
        Exception('[app-check/fetch-status-error] HTTP status: 403'),
      ),
      contains('App Check'),
    );
  });

  testWidgets('PDF kısa fiş numarası ve Türkçe karakterle oluşur', (
    tester,
  ) async {
    final receipt = ReceiptModel.fromNfcJson({
      'id': 'A1',
      'storeName': 'Şık Giyim İş Ğ',
      'totalAmount': 5,
      'items': [
        {'name': 'Çorap', 'price': 5},
      ],
    });
    final bytes = await tester.runAsync(
      () => PdfService.generateReceiptPdf(receipt),
    );
    expect(bytes, isNotNull);
    expect(String.fromCharCodes(bytes!.take(4)), '%PDF');
  });
}
