import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/category_repository.dart';

const _palette = <int>[
  0xFFDC2626, 0xFFEA580C, 0xFFCA8A04, 0xFF65A30D, 0xFF0E9F78, 0xFF0F766E, 0xFF0284C7,
  0xFF1D4ED8, 0xFF4338CA, 0xFF7C3AED, 0xFFDB2777, 0xFF9F1239, 0xFF7C2D12, 0xFF475569,
];

/// Income and expense categories: add, rename, change icon or colour,
/// archive. Archiving (not deleting) keeps past entries as they were.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ref.watch rebuilds this widget whenever the provider emits new data.
    final cats = ref.watch(allCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-categories',
        onPressed: () => showCategoryEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('New category'),
      ),
      body: cats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not open the database: $e')),
        data: (list) {
          Iterable<Category> of(CategoryKind k, {required bool archived}) =>
              list.where((c) => c.kind == k && c.archived == archived);
          final archived = list.where((c) => c.archived).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              const _Header('Income categories'),
              ...of(CategoryKind.income, archived: false).map(_CategoryTile.new),
              const _Header('Expense categories'),
              ...of(CategoryKind.expense, archived: false).map(_CategoryTile.new),
              if (archived.isNotEmpty) ...[
                const _Header('Archived'),
                for (final c in archived) Opacity(opacity: .55, child: _CategoryTile(c)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.c);
  final Category c;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(
          backgroundColor: Color(c.colorValue),
          foregroundColor: Colors.white,
          child: Icon(iconFor(c.iconKey), size: 20),
        ),
        title: Text(c.name),
        trailing: const Icon(Icons.edit_outlined, size: 20),
        onTap: () => showCategoryEditor(context, existing: c),
      );
}

Future<void> showCategoryEditor(BuildContext context, {Category? existing}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategoryEditor(existing: existing),
    );

class _CategoryEditor extends ConsumerStatefulWidget {
  const _CategoryEditor({this.existing});
  final Category? existing;

  @override
  ConsumerState<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<_CategoryEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late CategoryKind _kind = widget.existing?.kind ?? CategoryKind.expense;
  late String _icon = widget.existing?.iconKey ?? 'misc';
  late int _color = widget.existing?.colorValue ?? _palette[9];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(categoryRepositoryProvider);
    try {
      if (widget.existing == null) {
        await repo.create(name: _name.text, kind: _kind, iconKey: _icon, colorValue: _color);
      } else {
        await repo.update(widget.existing!, name: _name.text, iconKey: _icon, colorValue: _color);
      }
      if (mounted) Navigator.pop(context);
    } on CategoryException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = widget.existing;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c == null ? 'New category' : 'Edit category', style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            if (c == null) ...[
              SegmentedButton<CategoryKind>(
                segments: const [
                  ButtonSegment(value: CategoryKind.expense, label: Text('Expense')),
                  ButtonSegment(value: CategoryKind.income, label: Text('Income')),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _name,
              autofocus: c == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Name', errorText: _error, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            Text('Icon', style: t.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry(key: k, value: icon) in categoryIcons.entries)
                  Semantics(
                    label: k,
                    selected: _icon == k,
                    button: true,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _icon = k),
                      child: CircleAvatar(
                        radius: 20,
                        backgroundColor: _icon == k ? Color(_color) : t.colorScheme.surfaceContainerHighest,
                        foregroundColor: _icon == k ? Colors.white : t.colorScheme.onSurfaceVariant,
                        child: Icon(icon, size: 20),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Colour', style: t.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final col in _palette)
                  Semantics(
                    label: 'Colour',
                    selected: _color == col,
                    button: true,
                    child: GestureDetector(
                      onTap: () => setState(() => _color = col),
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(col),
                        child: _color == col ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _save, child: Text(c == null ? 'Add category' : 'Save changes')),
            if (c != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  await ref.read(categoryRepositoryProvider).setArchived(c.id, !c.archived);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(c.archived ? 'Restore' : 'Archive (keeps past entries as they are)'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
