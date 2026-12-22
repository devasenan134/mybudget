import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';

class CategoryStats {
  const CategoryStats({this.spent = 0, this.refunds = 0, this.count = 0});

  /// Posted spending this month before refunds, in minor units.
  final int spent;
  final int refunds;
  final int count;
}

enum CategorySort { custom, amount, name }

/// Category cards with this month's spending; tap opens the category, the
/// pencil edits it. Holds only the sort choice; the wallet owns the data.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({
    super.key,
    required this.categories,
    required this.styleOf,
    required this.stats,
    required this.money,
    required this.onOpen,
    required this.onEdit,
    required this.onAdd,
  });

  final List<String> categories;
  final CategoryStyle Function(String) styleOf;
  final Map<String, CategoryStats> stats;
  final String Function(int) money;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onEdit;
  final VoidCallback onAdd;

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  CategorySort sort = CategorySort.custom;

  @override
  Widget build(BuildContext context) {
    final names = [...widget.categories];
    switch (sort) {
      case CategorySort.amount:
        int net(String n) =>
            (widget.stats[n]?.spent ?? 0) - (widget.stats[n]?.refunds ?? 0);
        names.sort((a, b) => net(b).compareTo(net(a)));
      case CategorySort.name:
        names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      case CategorySort.custom:
        break;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (option, label) in const [
              (CategorySort.custom, 'Default'),
              (CategorySort.amount, 'Amount'),
              (CategorySort.name, 'A–Z'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: sort == option,
                onSelected: (_) => setState(() => sort = option),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final name in names) _card(name),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: context.ivy.inverse,
              foregroundColor: context.ivy.onInverse,
            ),
            icon: const Icon(Icons.add),
            label: const Text('Add category'),
            onPressed: widget.onAdd,
          ),
        ),
      ],
    );
  }

  Widget _card(String name) {
    final style = widget.styleOf(name);
    final stats = widget.stats[name] ?? const CategoryStats();
    return Padding(
      key: ValueKey(name),
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: context.ivy.card,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onOpen(name),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: style.color,
                      child: Icon(style.icon, color: onColor(style.color)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit $name',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => widget.onEdit(name),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _figure('SPENT THIS MONTH', stats.spent)),
                    Expanded(child: _figure('REFUNDS', stats.refunds)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  stats.count == 1
                      ? '1 transaction'
                      : '${stats.count} transactions',
                  style: TextStyle(color: context.ivy.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _figure(String label, int amount) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          color: context.ivy.muted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
      MoneyText(widget.money(amount), size: 17),
    ],
  );
}

/// Result of the category editor: a new name and style, or a deletion.
class CategoryEdit {
  const CategoryEdit(this.name, this.style) : delete = false;
  const CategoryEdit.delete()
    : name = '',
      style = uncategorizedStyle,
      delete = true;

  final String name;
  final CategoryStyle style;
  final bool delete;
}

/// Name, color and icon editor. [name] null adds a category.
Future<CategoryEdit?> showCategoryEditor(
  BuildContext context, {
  String? name,
  required CategoryStyle style,
  Map<String, String> taken = const {},
}) {
  var proposed = name ?? '';
  var color = style.color;
  var iconKey = style.iconKey;
  return showModalBottomSheet<CategoryEdit>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: color,
                    child: Icon(categoryIcons[iconKey], color: onColor(color)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      name == null ? 'Add category' : 'Edit category',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (name != null)
                    IconButton(
                      tooltip: 'Delete category',
                      icon: const Icon(Icons.delete_outline, color: ivyRed),
                      onPressed: () async {
                        final sure = await showDialog<bool>(
                          context: sheet,
                          builder: (dialog) => AlertDialog(
                            title: Text('Delete $name?'),
                            content: const Text(
                              'Its transactions become Uncategorized.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialog, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (sure == true && sheet.mounted) {
                          Navigator.pop(sheet, const CategoryEdit.delete());
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: proposed,
                autofocus: name == null,
                decoration: const InputDecoration(labelText: 'Category name'),
                onChanged: (value) => proposed = value.trim(),
              ),
              const SizedBox(height: 18),
              const Text(
                'Color',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              colorChoices(color, (option) => update(() => color = option)),
              const SizedBox(height: 18),
              const Text('Icon', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              iconChoices(
                sheet,
                categoryIcons,
                iconKey,
                color,
                (key) => update(() => iconKey = key),
                taken: taken,
              ),
              const SizedBox(height: 22),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.ivy.inverse,
                  foregroundColor: context.ivy.onInverse,
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () => Navigator.pop(
                  sheet,
                  CategoryEdit(proposed, CategoryStyle(color, iconKey)),
                ),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A row of color swatches; [selected] shows a check.
Widget colorChoices(Color selected, ValueChanged<Color> onPick) => Wrap(
  spacing: 10,
  runSpacing: 10,
  children: [
    for (final option in categoryColors)
      Semantics(
        selected: option == selected,
        label: 'Color',
        button: true,
        child: InkResponse(
          onTap: () => onPick(option),
          child: CircleAvatar(
            radius: 17,
            backgroundColor: option,
            child: option == selected
                ? Icon(Icons.check, color: onColor(option))
                : null,
          ),
        ),
      ),
  ],
);

/// Icon buttons from [icons]; the [selected] key is filled with [color].
Widget iconChoices(
  BuildContext context,
  Map<String, IconData> icons,
  String selected,
  Color color,
  ValueChanged<String> onPick, {
  Map<String, String> taken = const {},
}) => Wrap(
  spacing: 6,
  runSpacing: 6,
  children: [
    for (final MapEntry(:key, :value) in icons.entries)
      IconButton.filledTonal(
        tooltip: taken[key] == null ? key : '$key (used by ${taken[key]})',
        isSelected: key == selected,
        style: IconButton.styleFrom(
          backgroundColor: key == selected ? color : context.ivy.surface,
          foregroundColor: key == selected ? onColor(color) : context.ivy.ink,
        ),
        icon: Icon(value),
        onPressed: taken.containsKey(key) && key != selected
            ? null
            : () => onPick(key),
      ),
  ],
);
