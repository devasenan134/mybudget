import 'package:material_ui/material_ui.dart';

import 'categories_page.dart' show colorChoices;
import 'ivy_style.dart';
import 'wallet_models.dart';

/// Tag chips for a transaction editor: tap to add or remove, or make a new
/// tag with [onCreate] (it returns the new tag, or null if cancelled).
class TagPicker extends StatefulWidget {
  const TagPicker({
    super.key,
    required this.tags,
    required this.selected,
    required this.onCreate,
  });

  final List<Tag> tags;

  /// Changed in place, so the sheet reads it when saving.
  final Set<int> selected;
  final Future<Tag?> Function() onCreate;

  @override
  State<TagPicker> createState() => _TagPickerState();
}

class _TagPickerState extends State<TagPicker> {
  late final List<Tag> tags = [...widget.tags];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Tags', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final tag in tags)
              FilterChip(
                avatar: CircleAvatar(backgroundColor: tag.color, radius: 6),
                label: Text(tag.name),
                selected: widget.selected.contains(tag.id),
                onSelected: (on) => setState(
                  () => on
                      ? widget.selected.add(tag.id)
                      : widget.selected.remove(tag.id),
                ),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('New tag'),
              onPressed: () async {
                final tag = await widget.onCreate();
                if (tag != null && mounted) {
                  setState(() {
                    tags.add(tag);
                    widget.selected.add(tag.id);
                  });
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Small colored labels for a transaction card.
Widget tagPills(Iterable<Tag> tags) => Wrap(
  spacing: 6,
  runSpacing: 4,
  children: [
    for (final tag in tags)
      Pill(
        label: '#${tag.name}',
        background: tag.color,
        foreground: onColor(tag.color),
      ),
  ],
);

/// Name and color for a tag; [tag] null adds one. Returns null if
/// cancelled, or a record with `delete` set.
Future<({String name, Color color, bool delete})?> showTagEditor(
  BuildContext context, {
  Tag? tag,
}) {
  var name = tag?.name ?? '';
  var color = tag?.color ?? categoryColors[4];
  return showDialog(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, update) => AlertDialog(
        title: Text(tag == null ? 'New tag' : 'Edit tag'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              initialValue: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tag name'),
              onChanged: (value) => update(() => name = value.trim()),
            ),
            const SizedBox(height: 16),
            colorChoices(color, (option) => update(() => color = option)),
          ],
        ),
        actions: [
          if (tag != null)
            TextButton(
              onPressed: () => Navigator.pop(dialog, (
                name: name,
                color: color,
                delete: true,
              )),
              child: const Text('Delete', style: TextStyle(color: ivyRed)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: name.isEmpty
                ? null
                : () => Navigator.pop(dialog, (
                    name: name,
                    color: color,
                    delete: false,
                  )),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// Settings › Tags: every tag with its color; tap to rename, recolor or
/// delete.
class TagsPage extends StatelessWidget {
  const TagsPage({
    super.key,
    required this.tags,
    required this.counts,
    required this.onEdit,
    required this.onAdd,
  });

  final List<Tag> tags;

  /// Transactions per tag id.
  final Map<int, int> counts;
  final ValueChanged<Tag> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tags label transactions across categories, like a trip or a '
          'project. They never change totals.',
          style: TextStyle(color: c.muted),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: c.inverse,
            foregroundColor: c.onInverse,
            minimumSize: const Size.fromHeight(48),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add tag'),
          onPressed: onAdd,
        ),
        const SizedBox(height: 16),
        if (tags.isEmpty) const Text('No tags yet.'),
        for (final tag in tags)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: tag.color,
                child: Icon(Icons.sell_outlined, color: onColor(tag.color)),
              ),
              title: Text(
                tag.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(switch (counts[tag.id] ?? 0) {
                1 => '1 transaction',
                final n => '$n transactions',
              }),
              trailing: IconButton(
                tooltip: 'Edit ${tag.name}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => onEdit(tag),
              ),
              onTap: () => onEdit(tag),
            ),
          ),
      ],
    );
  }
}
