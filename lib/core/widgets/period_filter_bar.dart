import 'package:flutter/material.dart';
import '../../core/utils/period_filter.dart';

/// Bar chip filter periode (Hari ini … Semua waktu) — dipakai Dashboard
/// dan halaman Analisa agar tampilan filternya identik.
///
/// Mengikuti gaya chip filter yang sudah ada (`FilterChip` tanpa
/// checkmark, warna `primary` saat aktif) — tanpa library baru.
class PeriodFilterBar extends StatelessWidget {
  const PeriodFilterBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final PeriodFilter selected;
  final ValueChanged<PeriodFilter> onSelected;

  static const _icons = <PeriodFilter, IconData>{
    PeriodFilter.today: Icons.today_rounded,
    PeriodFilter.last7Days: Icons.date_range_rounded,
    PeriodFilter.thisMonth: Icons.calendar_month_rounded,
    PeriodFilter.lastMonth: Icons.event_rounded,
    PeriodFilter.allTime: Icons.all_inclusive_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: PeriodFilter.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = PeriodFilter.values[index];
          final active = filter == selected;
          return FilterChip(
            label: Text(filter.label),
            avatar: Icon(
              _icons[filter],
              size: 16,
              color: active
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.primary,
            ),
            selected: active,
            showCheckmark: false,
            onSelected: (_) => onSelected(filter),
            selectedColor: theme.colorScheme.primary,
            labelStyle: TextStyle(
              color: active
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          );
        },
      ),
    );
  }
}
