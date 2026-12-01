import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../../../core/constants/categories.dart';
import '../../data/models/receipt_model.dart';
import '../../services/pdf_service.dart';
import '../providers/receipt_provider.dart';
import 'home_page.dart' show CategoryBadge;

/// Fiş detay ekranı: fişi kâğıt bir fiş gibi gösterir; PDF olarak
/// paylaşma, yazdırma ve PDF önizleme buradan yapılır.
class ReceiptPreviewPage extends ConsumerWidget {
  final ReceiptModel receipt;

  const ReceiptPreviewPage({super.key, required this.receipt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Sayfa açıkken AI kategoriyi bitirirse ekran da güncellensin
    final current = ref.watch(
      receiptProvider.select(
        (list) => list.firstWhere(
          (r) => r.localId == receipt.localId,
          orElse: () => receipt,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fiş Detayı'),
        actions: [
          IconButton(
            tooltip: 'PDF önizleme',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _PdfViewPage(receipt: current),
                  ),
                ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: _PaperReceipt(receipt: current),
                  ),
                ),
              ),
            ),
            _ActionBar(receipt: current),
          ],
        ),
      ),
    );
  }
}

final _money = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');
const _tabular = [FontFeature.tabularFigures()];

class _PaperReceipt extends StatelessWidget {
  const _PaperReceipt({required this.receipt});

  final ReceiptModel receipt;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paper = isDark ? const Color(0xFF1c232c) : const Color(0xFFfffdf8);
    final ink = isDark ? const Color(0xFFe6edf3) : const Color(0xFF1f2937);
    final faded = isDark ? const Color(0xFF8b98a8) : const Color(0xFF6b7280);

    return DefaultTextStyle(
      style: TextStyle(color: ink, fontSize: 14, height: 1.35),
      child: PhysicalShape(
        clipper: const _TornEdgeClipper(),
        color: paper,
        elevation: isDark ? 0 : 3,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                receipt.storeName.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                DateFormat('dd.MM.yyyy  HH:mm').format(receipt.date),
                textAlign: TextAlign.center,
                style: TextStyle(color: faded, fontFeatures: _tabular),
              ),
              Text(
                'FİŞ NO: ${receipt.displayNumber.toUpperCase()}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: faded,
                  fontSize: 12,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),
              Center(child: CategoryBadge(category: receipt.category)),
              _DashedDivider(color: faded),
              if (receipt.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Bu fişte ürün bilgisi yok.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: faded),
                  ),
                )
              else
                for (final item in receipt.items)
                  _ItemRow(item: item, faded: faded),
              _DashedDivider(color: faded),
              Row(
                children: [
                  Text(
                    '${receipt.items.length} ürün',
                    style: TextStyle(color: faded, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'TOPLAM',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _money.format(receipt.totalAmount),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      fontFeatures: _tabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'DigReceipt ile dijital olarak kaydedildi',
                textAlign: TextAlign.center,
                style: TextStyle(color: faded, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.faded});

  final ReceiptItem item;
  final Color faded;

  @override
  Widget build(BuildContext context) {
    final category = item.category;
    final showCategory =
        category != null && category != ReceiptCategories.uncategorized;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name.isEmpty ? 'Ürün' : item.name,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                if (showCategory)
                  Text(category, style: TextStyle(color: faded, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _money.format(item.price),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const dash = 5.0, gap = 4.0;
        final count = (constraints.maxWidth / (dash + gap)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: dash,
              height: 1,
              color: color.withValues(alpha: 0.6),
            ),
          ),
        );
      },
    ),
  );
}

/// Fişin alt kenarını yırtılmış kâğıt gibi tırtıklı keser.
class _TornEdgeClipper extends CustomClipper<Path> {
  const _TornEdgeClipper();

  @override
  Path getClip(Size size) {
    const tooth = 10.0;
    const depth = 7.0;
    final path =
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height - depth);
    final teeth = (size.width / tooth).ceil();
    final step = size.width / teeth;
    for (var i = teeth; i > 0; i--) {
      final x = i * step;
      path
        ..lineTo(x - step / 2, size.height)
        ..lineTo(x - step, size.height - depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _ActionBar extends StatefulWidget {
  const _ActionBar({required this.receipt});

  final ReceiptModel receipt;

  @override
  State<_ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends State<_ActionBar> {
  bool _busy = false;

  String get _fileName =>
      'DigReceipt_${_safeFileName(widget.receipt.storeName)}_'
      '${widget.receipt.date.millisecondsSinceEpoch}.pdf';

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('İşlem tamamlanamadı: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _run(() async {
    final bytes = await PdfService.generateReceiptPdf(widget.receipt);
    await Printing.sharePdf(bytes: bytes, filename: _fileName);
  });

  Future<void> _print() => _run(
    () => Printing.layoutPdf(
      name: _fileName,
      onLayout: (_) => PdfService.generateReceiptPdf(widget.receipt),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _print,
              icon: const Icon(Icons.print_outlined),
              label: const Text('Yazdır'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon:
                  _busy
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.ios_share),
              label: const Text('PDF paylaş'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PdfViewPage extends StatelessWidget {
  const _PdfViewPage({required this.receipt});

  final ReceiptModel receipt;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('PDF Önizleme')),
    body: PdfPreview(
      build: (format) => PdfService.generateReceiptPdf(receipt),
      allowPrinting: true,
      allowSharing: true,
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      pdfFileName:
          'DigReceipt_${_safeFileName(receipt.storeName)}_'
          '${receipt.date.millisecondsSinceEpoch}.pdf',
    ),
  );
}

// Mağaza adındaki / \ : gibi karakterler dosya adını bozmasın
String _safeFileName(String name) =>
    name.replaceAll(RegExp(r'[^\w\-]+', unicode: true), '_');
