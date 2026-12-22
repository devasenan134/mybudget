import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'transfers.dart';
import 'wallet_models.dart';

/// The first rule whose pattern is in [entry]'s description and whose type
/// fits the money's direction: expenses go out, income and refunds come in.
CategoryRule? matchRule(Entry entry, List<CategoryRule> rules) {
  final name = entry.name.toLowerCase();
  final incoming = signedAmount(entry) > 0;
  for (final rule in rules) {
    if ((rule.kind == Kind.expense) != incoming &&
        name.contains(rule.pattern.toLowerCase())) {
      return rule;
    }
  }
  return null;
}

/// Settings › Rules: tried top to bottom; tap one to change or delete it.
class RulesPage extends StatelessWidget {
  const RulesPage({
    super.key,
    required this.rules,
    required this.matches,
    required this.onEdit,
    required this.onAdd,
  });

  final List<CategoryRule> rules;

  /// Transactions each rule currently categorizes, by rule id.
  final Map<int, int> matches;
  final ValueChanged<CategoryRule> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Rules categorize bank transactions by their description. Your own '
          'edits and found transfers always win. The first matching rule '
          'applies.',
          style: TextStyle(color: c.muted),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: c.inverse,
            foregroundColor: c.onInverse,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add rule'),
          onPressed: onAdd,
        ),
        const SizedBox(height: 14),
        if (rules.isEmpty) const Text('No rules yet.'),
        for (final rule in rules)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                '“${rule.pattern}”',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '${ruleLabel(rule)} · ${switch (matches[rule.id] ?? 0) {
                  1 => '1 transaction',
                  final n => '$n transactions',
                }}',
              ),
              trailing: IconButton(
                tooltip: 'Edit rule ${rule.pattern}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => onEdit(rule),
              ),
              onTap: () => onEdit(rule),
            ),
          ),
      ],
    );
  }
}

String ruleLabel(CategoryRule rule) => switch (rule.kind) {
  Kind.income => 'Income',
  Kind.refund => 'Refund · ${rule.category ?? 'Uncategorized'}',
  _ => rule.category ?? 'Uncategorized',
};

/// Pattern, type and category for a rule; [rule] null adds one.
Future<({String pattern, Kind kind, String? category, bool delete})?>
showRuleEditor(
  BuildContext context, {
  CategoryRule? rule,
  required List<String> categories,
}) {
  var pattern = rule?.pattern ?? '';
  var kind = rule?.kind ?? Kind.expense;
  var category = rule?.category;
  return showDialog(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, update) => AlertDialog(
        title: Text(rule == null ? 'New rule' : 'Edit rule'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: pattern,
                autofocus: rule == null,
                decoration: const InputDecoration(
                  labelText: 'Description contains',
                  helperText: 'Not case-sensitive, e.g. UBER',
                ),
                onChanged: (value) => update(() => pattern = value.trim()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Kind>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(value: Kind.expense, child: Text('Expense')),
                  DropdownMenuItem(value: Kind.income, child: Text('Income')),
                  DropdownMenuItem(value: Kind.refund, child: Text('Refund')),
                ],
                onChanged: (value) => update(() => kind = value!),
              ),
              if (kind != Kind.income) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: categories.contains(category) ? category : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final name in categories)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) => update(() => category = value),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (rule != null)
            TextButton(
              onPressed: () => Navigator.pop(dialog, (
                pattern: pattern,
                kind: kind,
                category: category,
                delete: true,
              )),
              child: const Text('Delete', style: TextStyle(color: ivyRed)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed:
                pattern.isEmpty || (kind != Kind.income && category == null)
                ? null
                : () => Navigator.pop(dialog, (
                    pattern: pattern,
                    kind: kind,
                    category: kind == Kind.income ? null : category,
                    delete: false,
                  )),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
