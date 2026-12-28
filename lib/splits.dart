import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart' show formatMoney;
import 'bank_data.dart';
import 'wallet_models.dart';

/// A [CategorySplit] being typed.
class SplitDraft {
  SplitDraft([this.category, this.text = '']);
  String? category;
  String text;
}

List<SplitDraft> splitDrafts(List<CategorySplit> splits, String currency) {
  final digits = currencyDigits(currency);
  return [
    for (final split in splits)
      SplitDraft(
        split.category,
        (split.cents / math.pow(10, digits)).toStringAsFixed(digits),
      ),
  ];
}

/// A typed amount in minor units, or null when it isn't one.
int? typedAmount(String text, String currency) {
  try {
    return minorUnits(text.replaceAll(RegExp(r'[^0-9.\-]'), ''), currency);
  } on FormatException {
    return null;
  }
}

/// The splits typed in [drafts] of a transaction of [total], or what is wrong
/// with them. Something must be left for the main category.
({List<CategorySplit> splits, String? problem}) readSplits(
  List<SplitDraft> drafts,
  int total,
  String currency,
) {
  final splits = <CategorySplit>[];
  var sum = 0;
  for (final draft in drafts) {
    final cents = typedAmount(draft.text, currency);
    if (draft.category == null || cents == null || cents <= 0) {
      return (
        splits: const [],
        problem: 'Give each split a category and an amount.',
      );
    }
    splits.add((category: draft.category, cents: cents));
    sum += cents;
  }
  return sum < total || splits.isEmpty
      ? (splits: splits, problem: null)
      : (
          splits: const [],
          problem: 'The splits must add up to less than the total.',
        );
}

/// Moves parts of a transaction to other categories; what is left stays in
/// [mainCategory]. Changes [drafts] in place and then calls [onChanged].
class SplitEditor extends StatelessWidget {
  const SplitEditor({
    super.key,
    required this.drafts,
    required this.categories,
    required this.mainCategory,
    required this.total,
    required this.currency,
    required this.onChanged,
  });

  final List<SplitDraft> drafts;
  final List<String> categories;
  final String? mainCategory;

  /// Null while the amount isn't valid.
  final int? total;
  final String currency;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final left =
        (total ?? 0) -
        drafts.fold<int>(
          0,
          (sum, d) => sum + (typedAmount(d.text, currency) ?? 0),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final draft in drafts)
          Padding(
            key: ObjectKey(draft),
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: categories.contains(draft.category)
                        ? draft.category
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Split category',
                    ),
                    items: [
                      for (final name in categories)
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: (value) {
                      draft.category = value;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: draft.text,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Split amount',
                    ),
                    onChanged: (value) {
                      draft.text = value;
                      onChanged();
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Remove split',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    drafts.remove(draft);
                    onChanged();
                  },
                ),
              ],
            ),
          ),
        if (drafts.isNotEmpty && total != null && left > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${formatMoney(left, currency)} stays in '
              '${mainCategory ?? 'Uncategorized'}.',
            ),
          ),
        TextButton.icon(
          icon: const Icon(Icons.call_split_rounded),
          label: Text(
            drafts.isEmpty ? 'Split across categories' : 'Add another split',
          ),
          onPressed: () {
            drafts.add(SplitDraft());
            onChanged();
          },
        ),
      ],
    );
  }
}
