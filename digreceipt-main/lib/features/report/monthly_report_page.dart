import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';
import 'monthly_report.dart';

/// Raporda seçili ay (null = içinde bulunulan ay). Sekme değişince korunur.
final reportMonthProvider = StateProvider<DateTime?>((ref) => null);

final _money = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');
// Grafik etiketleri: kuruşsuz tam tutar ("₺3.342"); "B" gibi kısaltma yok
final _moneyShort = NumberFormat.currency(
  locale: 'tr_TR',
  symbol: '₺',
  decimalDigits: 0,
);

/// Aylık harcama raporu sekmesi.
class MonthlyReportView extends ConsumerWidget {
  const MonthlyReportView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipts = ref.watch(receiptProvider);
    final now = DateTime.now();
    final current = monthOf(now);
    final first = earliestMonth(receipts, now);

    var selected = ref.watch(reportMonthProvider) ?? current;
    if (selected.isAfter(current)) selected = current;
    if (selected.isBefore(first)) selected = first;

    final report = MonthlyReport.build(receipts, selected);
    void select(DateTime m) =>
        ref.read(reportMonthProvider.notifier).state = monthOf(m);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _MonthSelector(
          label: monthLabel(selected),
          onPrevious:
              selected.isAfter(first)
                  ? () => select(addMonths(selected, -1))
                  : null,
          onNext:
              selected.isBefore(current)
                  ? () => select(addMonths(selected, 1))
                  : null,
        ),
        const SizedBox(height: 8),
        _TotalCard(report: report),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: Icons.receipt_long_outlined,
                label: 'Fiş sayısı',
                value: '${report.count}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                icon: Icons.functions,
                label: 'Ortalama fiş',
                value: report.count == 0 ? '—' : _money.format(report.average),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Son 6 ay',
          subtitle: 'Bir aya dokunarak o ayın raporuna geçin',
          child: _TrendChart(
            trend: report.trend,
            selected: report.month,
            first: first,
            onSelect: select,
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'Kategorilere göre',
          child:
              report.count == 0
                  ? const _EmptyNote('Bu ayda kayıtlı fiş yok.')
                  : _CategoryBars(report: report),
        ),
        const SizedBox(height: 12),
        _Section(
          title: 'En çok harcanan mağazalar',
          child:
              report.count == 0
                  ? const _EmptyNote('Bu ayda kayıtlı fiş yok.')
                  : _StoreList(stores: report.stores.take(5).toList()),
        ),
      ],
    );
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'Önceki ay',
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      IconButton(
        tooltip: 'Sonraki ay',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.report});

  final MonthlyReport report;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final change = report.changeRatio;
    final previous = report.previousTotal;

    final String changeText;
    final IconData changeIcon;
    if (change == null) {
      changeText =
          previous == null
              ? 'Geçen ay kayıtlı fiş yok'
              : 'Geçen ay: ${_money.format(previous)}';
      changeIcon = Icons.remove;
    } else {
      final percent = (change.abs() * 100).round();
      final direction =
          change > 0
              ? 'fazla'
              : change < 0
              ? 'az'
              : 'aynı';
      changeText =
          percent == 0
              ? 'Geçen ayla aynı (${_money.format(previous)})'
              : 'Geçen aydan %$percent $direction (${_money.format(previous)})';
      changeIcon =
          change > 0
              ? Icons.trending_up
              : change < 0
              ? Icons.trending_down
              : Icons.trending_flat;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Toplam harcama',
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                _money.format(report.total),
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: colors.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(changeIcon, size: 18, color: colors.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    changeText,
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (report.largestReceipt case final largest?) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.star_outline,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'En büyük fiş: ${largest.storeName} · '
                      '${_money.format(largest.totalAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: colors.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// Son 6 ayın toplamları: tek renkli dikey çubuklar. Seçili ay tam renk ve
/// değeri yazılı; diğerleri soluk. Dokunulan ay seçilir.
class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.trend,
    required this.selected,
    required this.first,
    required this.onSelect,
  });

  final List<MonthTotal> trend;
  final DateTime selected;
  final DateTime first;
  final ValueChanged<DateTime> onSelect;

  static const _plotHeight = 120.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final max = trend.fold<double>(0, (m, t) => t.total > m ? t.total : m);

    return Column(
      children: [
        SizedBox(
          height: _plotHeight + 22,
          child: Row(
            // Tüm sütun yüksekliği dokunulabilir olsun (çubuktan büyük hedef)
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in trend)
                Expanded(
                  child: _TrendBar(
                    value: t.total,
                    fraction: max == 0 ? 0 : t.total / max,
                    plotHeight: _plotHeight,
                    isSelected: t.month == selected,
                    enabled: !t.month.isBefore(first),
                    tooltip:
                        '${monthLabel(t.month)}: ${_money.format(t.total)}',
                    onTap: () => onSelect(t.month),
                  ),
                ),
            ],
          ),
        ),
        Container(height: 1, color: colors.outlineVariant),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final t in trend)
              Expanded(
                child: Text(
                  shortMonthLabel(t.month),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        t.month == selected ? FontWeight.w700 : FontWeight.w400,
                    color:
                        t.month == selected
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TrendBar extends StatelessWidget {
  const _TrendBar({
    required this.value,
    required this.fraction,
    required this.plotHeight,
    required this.isSelected,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
  });

  final double value;
  final double fraction;
  final double plotHeight;
  final bool isSelected;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final barColor =
        isSelected ? colors.primary : colors.primary.withValues(alpha: 0.3);
    // 0 olmayan değer en az 3px görünsün
    final height =
        value == 0 ? 0.0 : (fraction * plotHeight).clamp(3.0, plotHeight);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (isSelected && value > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _moneyShort.format(value),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            Container(
              width: 22,
              height: height,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kategori dağılımı: her satırda ad, tutar, pay ve ince yatay çubuk.
class _CategoryBars extends StatelessWidget {
  const _CategoryBars({required this.report});

  final MonthlyReport report;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final max = report.categories.first.total;

    return Column(
      children: [
        for (final c in report.categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      _money.format(c.total),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder:
                      (context, constraints) => Stack(
                        children: [
                          Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          Container(
                            height: 8,
                            width:
                                max == 0
                                    ? 0
                                    : constraints.maxWidth * (c.total / max),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '%${(report.total == 0 ? 0 : c.total / report.total * 100).round()} '
                  '· ${c.count} fiş',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StoreList extends StatelessWidget {
  const _StoreList({required this.stores});

  final List<StoreTotal> stores;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (var i = 0; i < stores.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == stores.length - 1 ? 0 : 12),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stores[i].store,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                      Text(
                        '${stores[i].count} fiş',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _money.format(stores[i].total),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
