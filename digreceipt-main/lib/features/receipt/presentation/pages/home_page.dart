import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:digreceipt/features/ai/presentation/assistant_page.dart';
import 'package:digreceipt/core/constants/app_colors.dart';
import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/auth/services/auth_service.dart';
import 'package:digreceipt/features/auth/services/demo_session.dart';
import 'package:digreceipt/features/nfc/services/nfc_service.dart';
import 'package:digreceipt/features/report/monthly_report.dart';
import 'package:digreceipt/features/report/monthly_report_page.dart';
import 'package:digreceipt/features/settings/notification_service.dart';
import 'package:digreceipt/features/settings/settings_drawer.dart';
import 'package:digreceipt/features/settings/settings_provider.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';
import 'package:digreceipt/features/receipt/data/sample_receipts.dart';
import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';
import 'package:digreceipt/features/receipt/presentation/pages/receipt_preview_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _scanning = false;

  /// 0 = Fişler, 1 = Aylık Rapor
  int _tab = 0;

  bool _searching = false;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  void _openSearch() {
    setState(() => _searching = true);
    _searchFocus.requestFocus();
  }

  void _closeSearch() {
    _searchController.clear();
    _searchFocus.unfocus();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  void _selectTab(int tab) {
    if (_searching) _closeSearch();
    setState(() => _tab = tab);
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      if (!mounted) return;
      // Bildirimler açıksa telefondan izin iste (Android 13+ ilk seferde
      // sorar; izin zaten verildiyse ya da reddedildiyse sessiz geçer).
      if (ref.read(settingsProvider).notificationsEnabled) {
        final granted = await NotificationService.requestPermission();
        if (!mounted) return;
        if (!granted && NotificationService.isSupported) {
          ref.read(settingsProvider.notifier).setNotificationsEnabled(false);
        }
      }
      if (!mounted) return;
      if (ref.read(settingsProvider).syncOnStartup &&
          ref.read(authServiceProvider).currentUser != null) {
        try {
          await ref.read(receiptProvider.notifier).syncWithCloud();
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Açılış bulut senkronizasyonu başarısız: $e');
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    NfcService.stopScan();
    super.dispose();
  }

  void _showMessage(String text, Color color, {Duration? duration}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: color,
        duration: duration ?? const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _startScan() async {
    if (_scanning) return;

    final status = await NfcService.startScan(
      onReceipt: _onReceipt,
      onError: (message) {
        if (!mounted) return;
        setState(() => _scanning = false);
        _showMessage(message, Colors.red);
      },
    );
    if (!mounted) return;

    if (status == NfcStartStatus.unavailable) {
      _showMessage(
        'NFC cihazınızda desteklenmiyor veya kapalı! Lütfen ayarlardan açın.',
        Colors.red,
      );
      return;
    }

    setState(() => _scanning = true);
    _showMessage(
      'NFC Okuyucu Aktif. Lütfen telefonu kasaya yaklaştırın...',
      Colors.blueAccent,
      duration: const Duration(seconds: 30),
    );
  }

  Future<void> _onReceipt(ReceiptModel receipt) async {
    final result = await ref.read(receiptProvider.notifier).addReceipt(receipt);
    if (!mounted) return;
    setState(() => _scanning = false);

    if (result == AddReceiptResult.duplicate) {
      _showMessage('Bu fiş zaten kayıtlı.', AppColors.textLight);
    } else {
      _showMessage('Fiş başarıyla okundu ve kaydedildi!', AppColors.primary);
    }
  }

  Future<void> _cancelScan() async {
    await NfcService.stopScan();
    if (!mounted) return;
    setState(() => _scanning = false);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  Future<bool> _confirmDelete(ReceiptModel receipt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Fiş silinsin mi?'),
            content: Text(
              '${receipt.storeName} fişi telefonunuzdan kalıcı olarak silinecek.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Vazgeç'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sil', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final allReceipts = ref.watch(receiptProvider);

    // Filtre çipleri: sadece listede gerçekten olan kategoriler, adet ile
    final categoryCounts = <String, int>{};
    for (final r in allReceipts) {
      if (r.category != null) {
        categoryCounts[r.category!] = (categoryCounts[r.category!] ?? 0) + 1;
      }
    }

    // Seçili kategoride fiş kalmadıysa (ör. silindi) "Tümü"ne dön
    final rawSelected = ref.watch(selectedCategoryProvider);
    final selectedCategory =
        categoryCounts.containsKey(rawSelected) ? rawSelected : null;
    final receipts = [
      for (final r in allReceipts)
        if ((selectedCategory == null || r.category == selectedCategory) &&
            receiptMatches(r, _query))
          r,
    ];
    final filtering = _query.trim().isNotEmpty;

    final hasUncategorized = categoryCounts.containsKey(
      ReceiptCategories.uncategorized,
    );

    final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');
    final aiError = ref.watch(aiErrorProvider);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      drawer: const SettingsDrawer(),
      appBar: AppBar(
        title:
            _searching
                ? TextField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  textInputAction: TextInputAction.search,
                  cursorColor: Theme.of(context).appBarTheme.foregroundColor,
                  style: TextStyle(
                    fontSize: 17,
                    color: Theme.of(context).appBarTheme.foregroundColor,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Mağaza, ürün, kategori, tutar...',
                    hintStyle: TextStyle(
                      color: Theme.of(
                        context,
                      ).appBarTheme.foregroundColor?.withValues(alpha: 0.6),
                    ),
                    border: InputBorder.none,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                )
                : Text(const ['DigReceipt', 'Asistan', 'Aylık Rapor'][_tab]),
        leading:
            _searching
                ? IconButton(
                  tooltip: 'Aramayı kapat',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _closeSearch,
                )
                : Builder(
                  builder:
                      (context) => IconButton(
                        tooltip: 'Menü ve ayarlar',
                        icon: const Icon(Icons.menu),
                        onPressed: () => Scaffold.of(context).openDrawer(),
                      ),
                ),
        actions: [
          if (_searching && _query.isNotEmpty)
            IconButton(
              tooltip: 'Temizle',
              icon: const Icon(Icons.close),
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
                _searchFocus.requestFocus();
              },
            ),
          if (_tab == 0 && !_searching && allReceipts.isNotEmpty)
            IconButton(
              tooltip: 'Fiş ara',
              icon: const Icon(Icons.search),
              onPressed: _openSearch,
            ),
          // Geliştirme modunda ve demo hesapta: NFC olmadan denemek için
          if (!_searching && (kDebugMode || ref.watch(demoSessionProvider)))
            IconButton(
              tooltip: 'Örnek fiş ekle (test)',
              icon: const Icon(Icons.add_card),
              onPressed: () => _onReceipt(randomSampleReceipt()),
            ),
          if (_tab == 1 && ref.watch(assistantChatProvider).messages.isNotEmpty)
            IconButton(
              tooltip: 'Sohbeti temizle',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed:
                  () => ref.read(assistantChatProvider.notifier).clear(),
            ),
          if (_tab == 0 && !_searching && hasUncategorized)
            IconButton(
              tooltip: 'Kategorisiz fişleri tekrar kategorize et',
              icon: const Icon(Icons.auto_awesome),
              onPressed:
                  () => ref.read(receiptProvider.notifier).retryUncategorized(),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Fişler',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'Asistan',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Aylık Rapor',
          ),
        ],
      ),
      body:
          _tab == 1
              ? const AssistantView()
              : _tab == 2
              ? const MonthlyReportView()
              : allReceipts.isEmpty
              ? Center(
                child: Text(
                  'Henüz bir fiş okutulmadı.\nFiş okutmak için aşağıdaki butona basın.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
              : Column(
                children: [
                  if (aiError != null && hasUncategorized)
                    _AiErrorBanner(
                      message: aiError,
                      onRetry:
                          () =>
                              ref
                                  .read(receiptProvider.notifier)
                                  .retryUncategorized(),
                      onDismiss:
                          () => ref.read(aiErrorProvider.notifier).state = null,
                    ),
                  if (categoryCounts.isNotEmpty)
                    SizedBox(
                      height: 56,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        children: [
                          _CategoryChip(
                            label: 'Tümü (${allReceipts.length})',
                            selected: selectedCategory == null,
                            onTap:
                                () =>
                                    ref
                                        .read(selectedCategoryProvider.notifier)
                                        .state = null,
                          ),
                          for (final entry in categoryCounts.entries)
                            _CategoryChip(
                              label: '${entry.key} (${entry.value})',
                              selected: selectedCategory == entry.key,
                              onTap:
                                  () =>
                                      ref
                                          .read(
                                            selectedCategoryProvider.notifier,
                                          )
                                          .state = entry.key,
                            ),
                        ],
                      ),
                    ),
                  if (filtering && receipts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${receipts.length} fiş bulundu · toplam '
                          '${currencyFormat.format(receipts.fold<double>(0, (s, r) => s + r.totalAmount))}',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child:
                        receipts.isEmpty
                            ? _NoResults(
                              query: _query,
                              onClear: () {
                                _searchController.clear();
                                setState(() => _query = '');
                                ref
                                    .read(selectedCategoryProvider.notifier)
                                    .state = null;
                              },
                            )
                            : ListView.builder(
                              // FAB'ın son kartın üstünü kapatmaması için alt boşluk
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                16,
                                16,
                                96,
                              ),
                              itemCount: receipts.length,
                              itemBuilder: (context, index) {
                                final receipt = receipts[index];
                                return Dismissible(
                                  key: ValueKey(receipt.localId),
                                  direction: DismissDirection.endToStart,
                                  confirmDismiss:
                                      (_) => _confirmDelete(receipt),
                                  onDismissed:
                                      (_) => ref
                                          .read(receiptProvider.notifier)
                                          .deleteReceipt(receipt.localId),
                                  background: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 24),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.delete,
                                      color: Colors.white,
                                    ),
                                  ),
                                  child: _ReceiptCard(
                                    receipt: receipt,
                                    currencyFormat: currencyFormat,
                                  ),
                                );
                              },
                            ),
                  ),
                ],
              ),

      floatingActionButton:
          _tab != 0
              ? null
              : FloatingActionButton.extended(
                onPressed: _scanning ? _cancelScan : _startScan,
                backgroundColor:
                    _scanning ? colors.onSurfaceVariant : AppColors.accent,
                icon: Icon(
                  _scanning ? Icons.close : Icons.nfc,
                  color: Colors.white,
                ),
                label: Text(
                  _scanning ? 'İptal' : 'Fiş Oku',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query, required this.onClear});

  final String query;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 48, color: colors.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              query.trim().isEmpty
                  ? 'Bu kategoride fiş yok.'
                  : '"${query.trim()}" için fiş bulunamadı.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
            ),
            const SizedBox(height: 4),
            Text(
              'Mağaza adı, ürün, kategori, tarih (25/11) veya tutar '
              'yazabilirsiniz.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onClear,
              child: const Text('Filtreyi temizle'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  final ReceiptModel receipt;
  final NumberFormat currencyFormat;

  const _ReceiptCard({required this.receipt, required this.currencyFormat});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap:
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ReceiptPreviewPage(receipt: receipt),
                ),
              ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.receipt_long, color: colors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        receipt.storeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${DateFormat('dd/MM/yyyy').format(receipt.date)} · '
                        '${receipt.items.length} ürün',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      CategoryBadge(category: receipt.category),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  currencyFormat.format(receipt.totalAmount),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: colors.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        labelStyle: TextStyle(
          color: selected ? colors.primary : colors.onSurface,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}

/// Fişin kategori etiketi; kategori yoksa AI'ın çalıştığını gösterir.
class CategoryBadge extends StatelessWidget {
  final String? category;

  const CategoryBadge({super.key, required this.category});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (category == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'AI kategorize ediyor...',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ],
      );
    }

    final uncategorized = category == ReceiptCategories.uncategorized;
    final color = uncategorized ? colors.onSurfaceVariant : colors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        category!,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _AiErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const _AiErrorBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFd97706);
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 4),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: amber.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 20, color: amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              children: [
                TextButton(onPressed: onDismiss, child: const Text('Kapat')),
                TextButton(
                  onPressed: onRetry,
                  child: const Text('Tekrar dene'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
