import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'fab_menu.dart';
import 'status_badge.dart';

/// Compact, one-row card that says what a list is showing: the filter in use,
/// how many items match and out of how many, and a «Filter» button that opens
/// the [items] in a bottom sheet. Nothing floats over the list.
///
/// Tinted with the filter's tone; an optional badge (e.g. critical alerts)
/// sits before the button. Its text animates when the filter changes and the
/// change is announced to screen readers.
class FilterSummaryCard<T> extends StatelessWidget {
  const FilterSummaryCard({
    super.key,
    required this.filterLabel,
    required this.icon,
    required this.tone,
    required this.count,
    required this.total,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.badge,
  });

  final String filterLabel;
  final IconData icon;
  final BadgeTone tone;

  /// Items currently shown (after the filter and the search).
  final int count;

  /// Every item of the list.
  final int total;
  final Widget? badge;

  /// The filters to choose from, with how many items each one matches.
  final List<FabMenuItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;

  Future<void> _choose(BuildContext context) async {
    final chosen = await showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      builder:
          (sheet) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in items)
                  // One label for the option and its count; the tap is declared here
                  // because excluding the tile's semantics also drops its own.
                  Semantics(
                    button: true,
                    selected: item.value == selected,
                    label: item.count == null ? item.label : '${item.label}, ${item.count}',
                    onTap: () => Navigator.of(sheet).pop(item.value),
                    excludeSemantics: true,
                    child: ListTile(
                      leading: Icon(item.icon),
                      title: Text(item.label),
                      trailing: item.count == null ? null : Text('${item.count}'),
                      selected: item.value == selected,
                      onTap: () => Navigator.of(sheet).pop(item.value),
                    ),
                  ),
              ],
            ),
          ),
    );
    if (chosen != null) onSelected(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.i18n;
    final neutral = tone == BadgeTone.neutral;
    final accent = neutral ? AppColors.navy : tone.foreground;
    final ofTotal = i18n.ofTotal(total);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + AppSpacing.xxs),
      decoration: BoxDecoration(color: neutral ? AppColors.surface : tone.background, borderRadius: AppRadius.lgAll),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: '${i18n.showingFilter(filterLabel)}, $count $ofTotal',
              excludeSemantics: true,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Column(
                  key: ValueKey('$filterLabel·$count·$total'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i18n.showingFilter(filterLabel).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.overline,
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '$count', style: AppTypography.metric.copyWith(fontSize: 22, color: accent)),
                          TextSpan(text: '  $ofTotal', style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (badge != null) ...[const SizedBox(width: AppSpacing.sm), badge!],
          const SizedBox(width: AppSpacing.sm),
          TextButton.icon(
            onPressed: () => _choose(context),
            icon: const Icon(Icons.filter_list),
            label: Text(i18n.filter),
          ),
        ],
      ),
    );
  }
}
