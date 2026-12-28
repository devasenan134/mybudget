import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'trends.dart';

class ChartSlice {
  const ChartSlice(this.name, this.amount, this.style);

  final String name;

  /// Net spending in minor units; refunds can make it zero or negative.
  final int amount;
  final CategoryStyle style;
}

/// Share of the positive total, in whole percent; 0 for non-positive rows.
int slicePercent(ChartSlice slice, Iterable<ChartSlice> all) {
  final total = all.fold<int>(0, (sum, s) => sum + math.max(0, s.amount));
  return total == 0 || slice.amount <= 0
      ? 0
      : (slice.amount * 100 / total).round();
}

/// A ring split by category color. Non-positive slices are left out.
class SpendingDonut extends StatelessWidget {
  const SpendingDonut({super.key, required this.slices, this.center});

  final List<ChartSlice> slices;
  final Widget? center;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 220,
    // Sweeps in again whenever the numbers change.
    child: TweenAnimationBuilder<double>(
      key: ValueKey(Object.hashAll([for (final s in slices) s.amount])),
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => CustomPaint(
        painter: _DonutPainter(slices, 34, context.ivy.surface, progress),
        child: child,
      ),
      child: Center(child: center),
    ),
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.slices, this.stroke, this.track, this.progress);

  final List<ChartSlice> slices;
  final double stroke;
  final Color track;

  /// How much of the ring is drawn, 0 to 1.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    final total = slices.fold<int>(0, (sum, s) => sum + math.max(0, s.amount));
    if (total == 0) return;
    final drawn = slices.where((s) => s.amount > 0).toList();
    // A 2px gap in the track colour between slices keeps neighbours apart.
    final gap = drawn.length > 1 ? 2 / (rect.width / 2) : 0.0;
    var start = -math.pi / 2;
    for (final slice in drawn) {
      final sweep = slice.amount / total * math.pi * 2 * progress;
      if (sweep > gap) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          paint..color = slice.style.color,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.slices != slices || old.track != track || old.progress != progress;
}

/// How spending splits: the largest categories, then the rest in gray. The
/// list beside it carries the names and amounts.
class CategoryBar extends StatelessWidget {
  const CategoryBar({super.key, required this.top, required this.rest});

  final List<ChartSlice> top;

  /// The other categories' total in minor units.
  final int rest;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final slice in top)
        if (slice.amount > 0) (slice.amount, slice.style.color),
      if (rest > 0) (rest, context.ivy.muted),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          spacing: 2,
          children: [
            for (final (amount, color) in parts)
              Expanded(
                flex: amount,
                child: SizedBox.expand(child: ColoredBox(color: color)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen spending view: total, ring, then each category with its
/// share. Rows open that category's transactions.
class SpendingChartPage extends StatelessWidget {
  const SpendingChartPage({
    super.key,
    required this.slices,
    required this.total,
    required this.money,
    required this.period,
    required this.onCategory,
    this.spent = 0,
    this.usual,
    this.months,
  });

  /// Total spending in minor units, to compare with [usual].
  final int spent;

  /// Null hides the comparison: a custom period, or no earlier month.
  final UsualSpending? usual;

  /// Bars for recent months; null hides them.
  final Widget? months;

  final List<ChartSlice> slices;
  final String total;
  final String Function(int) money;

  /// Month and currency controls from the wallet.
  final Widget period;
  final ValueChanged<String> onCategory;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        period,
        const SizedBox(height: 20),
        Text(
          'Spending',
          style: TextStyle(
            color: context.ivy.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        MoneyText(total, size: 40, color: context.ivy.ink),
        if (usual case final usual?) ...[
          Text(
            UsualSpending.compare(spent, usual.total, money),
            style: TextStyle(
              color: context.ivy.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(usual.note, style: TextStyle(color: context.ivy.muted)),
        ],
        if (months case final months?) ...[const SizedBox(height: 20), months],
        const SizedBox(height: 24),
        Center(
          child: SpendingDonut(
            slices: slices,
            center: Icon(
              Icons.north_east_rounded,
              color: context.ivy.ink,
              size: 34,
            ),
          ),
        ),
        const SizedBox(height: 28),
        if (slices.isEmpty)
          Text(
            'No posted spending for the selected accounts.',
            style: TextStyle(color: context.ivy.muted),
          ),
        for (final slice in slices)
          Padding(
            key: Key('category-${slice.name}'),
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: context.ivy.card,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onCategory(slice.name),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 20, 16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: slice.style.color,
                        child: Icon(
                          slice.style.icon,
                          color: onColor(slice.style.color),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slice.name,
                              style: TextStyle(
                                color: context.ivy.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            MoneyText(
                              money(slice.amount),
                              size: 18,
                              color: context.ivy.ink,
                            ),
                            if (usual case final usual?)
                              Text(
                                UsualSpending.compare(
                                  slice.amount,
                                  usual.categories[slice.name] ?? 0,
                                  money,
                                ),
                                style: TextStyle(
                                  color: context.ivy.muted,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        '${slicePercent(slice, slices)}%',
                        style: TextStyle(
                          color: context.ivy.ink,
                          fontWeight: FontWeight.w600,
                          fontFeatures: moneyFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
