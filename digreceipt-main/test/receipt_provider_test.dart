import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/ai/services/receipt_categorizer.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/receipt/data/receipt_repository.dart';
import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';

class FakeCategorizer implements ReceiptCategorizer {
  bool fail = false;
  int calls = 0;
  Completer<void>? gate;

  @override
  Future<CategorizationResult> categorize(ReceiptModel receipt) async {
    calls++;
    if (gate != null) await gate!.future;
    if (fail) throw Exception('internet yok');
    return CategorizationResult(
      receiptCategory: 'Market',
      itemCategories: List.filled(receipt.items.length, 'Gıda'),
    );
  }
}

ReceiptModel makeReceipt({String id = '', String store = 'Migros'}) =>
    ReceiptModel.fromNfcJson({
      'id': id,
      'storeName': store,
      'totalAmount': 10,
      'items': [
        {'name': 'Elma', 'price': 10},
      ],
    });

void main() {
  late InMemoryReceiptRepository repo;
  late FakeCategorizer ai;
  late ProviderContainer container;

  ProviderContainer create() => ProviderContainer(
    overrides: [
      receiptRepositoryProvider.overrideWithValue(repo),
      receiptCategorizerProvider.overrideWithValue(ai),
    ],
  );

  setUp(() {
    repo = InMemoryReceiptRepository();
    ai = FakeCategorizer();
    container = create();
  });

  tearDown(() => container.dispose());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('eklenen fiş kaydedilir ve kategorize edilir', () async {
    final notifier = container.read(receiptProvider.notifier);
    expect(await notifier.addReceipt(makeReceipt()), AddReceiptResult.added);
    await settle();

    final r = container.read(receiptProvider).single;
    expect(r.category, 'Market');
    expect(r.items.single.category, 'Gıda');
    expect(repo.getAll().single.category, 'Market');
  });

  test('aynı fiş ikinci kez eklenmez', () async {
    final notifier = container.read(receiptProvider.notifier);
    await notifier.addReceipt(makeReceipt(id: 'F1'));
    final result = await notifier.addReceipt(makeReceipt(id: 'F1'));
    expect(result, AddReceiptResult.duplicate);
    expect(container.read(receiptProvider).length, 1);
  });

  test('AI hata verirse fiş "Kategorisiz" olur, tekrar deneme düzeltir', () async {
    ai.fail = true;
    final notifier = container.read(receiptProvider.notifier);
    await notifier.addReceipt(makeReceipt());
    await settle();
    expect(
      container.read(receiptProvider).single.category,
      ReceiptCategories.uncategorized,
    );

    ai.fail = false;
    notifier.retryUncategorized();
    await settle();
    expect(container.read(receiptProvider).single.category, 'Market');
  });

  test('fişler uygulama yeniden açılınca geri gelir', () async {
    await container.read(receiptProvider.notifier).addReceipt(makeReceipt());
    await settle();
    container.dispose();

    container = create();
    final loaded = container.read(receiptProvider);
    expect(loaded.single.storeName, 'Migros');
    expect(loaded.single.category, 'Market');
  });

  test('yarım kalan kategorizasyon açılışta tamamlanır', () async {
    await repo.save(makeReceipt()); // kategori yok
    container.read(receiptProvider);
    await settle();
    await settle();
    expect(container.read(receiptProvider).single.category, 'Market');
  });

  test('silinen fiş AI cevabı gelince geri dönmez', () async {
    ai.gate = Completer();
    final notifier = container.read(receiptProvider.notifier);
    final receipt = makeReceipt();
    await notifier.addReceipt(receipt);
    await notifier.deleteReceipt(receipt.localId);

    ai.gate!.complete();
    await settle();
    expect(container.read(receiptProvider), isEmpty);
    expect(repo.getAll(), isEmpty);
  });
}
