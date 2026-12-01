import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/ai/services/receipt_categorizer.dart';
import 'package:digreceipt/features/auth/services/cloud_receipt_service.dart';
import 'package:digreceipt/features/settings/notification_service.dart';
import 'package:digreceipt/features/settings/settings_provider.dart';
import 'package:intl/intl.dart';
import '../../data/models/receipt_model.dart';
import '../../data/receipt_repository.dart';

// Gerçek değerler main.dart'ta ProviderScope overrides ile verilir
final receiptRepositoryProvider = Provider<ReceiptRepository>(
  (ref) =>
      throw UnimplementedError('receiptRepositoryProvider override edilmeli'),
);
final receiptCategorizerProvider = Provider<ReceiptCategorizer>(
  (ref) =>
      throw UnimplementedError('receiptCategorizerProvider override edilmeli'),
);

final cloudReceiptServiceProvider = Provider<CloudReceiptService>(
  (ref) => CloudReceiptService(),
);

enum AddReceiptResult { added, duplicate }

// Riverpod 2.x Modern Notifier Kullanımı
class ReceiptNotifier extends Notifier<List<ReceiptModel>> {
  // Aynı fiş için aynı anda iki AI isteği gitmesin
  final Set<String> _inFlight = {};

  ReceiptRepository get _repository => ref.read(receiptRepositoryProvider);

  @override
  List<ReceiptModel> build() {
    final saved = _repository.getAll();
    // Uygulama kategorize ederken kapandıysa yarım kalanları tamamla
    Future.microtask(() {
      for (final r in saved.where((r) => r.category == null)) {
        _categorize(r);
      }
    });
    return saved;
  }

  // NFC'den yeni fiş okunduğunda listeye ekleyecek metod
  Future<AddReceiptResult> addReceipt(ReceiptModel receipt) async {
    if (state.any((r) => r.isSameReceiptAs(receipt))) {
      return AddReceiptResult.duplicate;
    }
    final settings = ref.read(settingsProvider);
    // Otomatik AI kapalıysa fiş "Kategorisiz" kaydedilir; kullanıcı sonra
    // ✨ düğmesiyle isterse kategorize ettirebilir.
    final toSave =
        settings.autoCategorize
            ? receipt
            : receipt.copyWith(category: ReceiptCategories.uncategorized);

    // Fiş hemen listede görünür ve kaydedilir, kategori arka planda gelir
    state = [toSave, ...state];
    await _repository.save(toSave);
    if (settings.shouldNotifyOnSave) {
      NotificationService.show(
        title: 'Fiş kaydedildi',
        body: '${receipt.storeName} · ${_money.format(receipt.totalAmount)}',
      );
    }
    try {
      await ref.read(cloudReceiptServiceProvider).save(toSave);
    } catch (e) {
      if (kDebugMode) debugPrint('Yeni fiş buluta yüklenemedi: $e');
    }
    if (settings.autoCategorize) _categorize(toSave, notify: true);
    return AddReceiptResult.added;
  }

  static final _money = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

  /// Liste boşsa başlangıç fişlerini ekler (demo hesabı için). Bildirim
  /// göndermez.
  Future<void> addStarterReceipts(List<ReceiptModel> receipts) async {
    if (state.isNotEmpty) return;
    final autoCategorize = ref.read(settingsProvider).autoCategorize;
    final toSave = [
      for (final r in receipts)
        autoCategorize
            ? r
            : r.copyWith(category: ReceiptCategories.uncategorized),
    ];
    state = toSave;
    for (final r in toSave) {
      await _repository.save(r);
    }
    if (autoCategorize) {
      for (final r in toSave) {
        _categorize(r);
      }
    }
  }

  Future<void> deleteReceipt(String localId) async {
    state = [
      for (final r in state)
        if (r.localId != localId) r,
    ];
    await _repository.delete(localId);
    try {
      await ref.read(cloudReceiptServiceProvider).delete(localId);
    } catch (e) {
      if (kDebugMode) debugPrint('Bulut fiş silinemedi: $e');
    }
  }

  Future<void> syncWithCloud() async {
    try {
      final receipts = await ref
          .read(cloudReceiptServiceProvider)
          .sync(_repository);
      state = receipts;
      // Buluttan kategorisi olmadan gelen fişler sonsuza dek "kategorize
      // ediliyor" görünmesin
      for (final r in receipts.where((r) => r.category == null)) {
        _categorize(r);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Bulut senkronizasyonu başarısız: $e');
      rethrow;
    }
  }

  // "Kategorisiz" kalan fişleri (ör. internet yokken okunanlar) tekrar dener
  void retryUncategorized() {
    for (final r in state) {
      if (r.category == ReceiptCategories.uncategorized) _categorize(r);
    }
  }

  /// [notify]: yalnızca yeni eklenen fişler için bildirim gönderilir; tekrar
  /// denemeler ve bulut eşitlemesi bildirim yağdırmasın.
  Future<void> _categorize(ReceiptModel receipt, {bool notify = false}) async {
    if (!_inFlight.add(receipt.localId)) return;
    _replace(receipt.localId, (r) => _clearCategory(r));

    ReceiptModel updated;
    try {
      final result = await ref
          .read(receiptCategorizerProvider)
          .categorize(receipt);
      updated = receipt.copyWith(
        category: result.receiptCategory,
        items: [
          for (var i = 0; i < receipt.items.length; i++)
            receipt.items[i].copyWith(category: result.itemCategories[i]),
        ],
      );
      ref.read(aiErrorProvider.notifier).state = null;
      if (notify && ref.read(settingsProvider).shouldNotifyOnCategorized) {
        NotificationService.show(
          title: 'Kategori belirlendi',
          body: '${receipt.storeName} → ${result.receiptCategory}',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Kategorize edilemedi: $e');
      ref.read(aiErrorProvider.notifier).state = describeAiError(e);
      updated = receipt.copyWith(category: ReceiptCategories.uncategorized);
    } finally {
      _inFlight.remove(receipt.localId);
    }

    // Bu arada fiş silindiyse geri ekleme
    if (!state.any((r) => r.localId == receipt.localId)) return;
    _replace(receipt.localId, (_) => updated);
    await _repository.save(updated);
    try {
      await ref.read(cloudReceiptServiceProvider).save(updated);
    } catch (e) {
      if (kDebugMode) debugPrint('Fiş güncellemesi buluta yüklenemedi: $e');
    }
  }

  void _replace(String localId, ReceiptModel Function(ReceiptModel) update) {
    state = [for (final r in state) r.localId == localId ? update(r) : r];
  }

  // Yeniden denenirken ekranda tekrar "kategorize ediliyor" görünsün
  ReceiptModel _clearCategory(ReceiptModel r) => ReceiptModel(
    localId: r.localId,
    id: r.id,
    storeName: r.storeName,
    totalAmount: r.totalAmount,
    date: r.date,
    items: r.items,
  );
}

// Yeni nesil NotifierProvider
final receiptProvider = NotifierProvider<ReceiptNotifier, List<ReceiptModel>>(
  () {
    return ReceiptNotifier();
  },
);

// Son AI hatasının kullanıcıya gösterilecek açıklaması (null = sorun yok)
final aiErrorProvider = StateProvider<String?>((ref) => null);

// Ana sayfada seçili kategori filtresi (null = Tümü)
final selectedCategoryProvider = StateProvider<String?>((ref) => null);
