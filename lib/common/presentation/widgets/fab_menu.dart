import 'package:flutter/widgets.dart';

/// One option of the filter sheet of a [FilterSummaryCard].
class FabMenuItem<T> {
  const FabMenuItem({required this.value, required this.label, required this.icon, this.count});

  final T value;
  final String label;
  final IconData icon;

  /// Optional number shown after the label (e.g. how many alerts match).
  final int? count;
}
