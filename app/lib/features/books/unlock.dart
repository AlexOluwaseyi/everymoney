import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../data/repositories/books_repository.dart';

/// Explains that a cycle's books are balanced and offers to unlock them.
/// Returns true if the person unlocked it (so the caller can retry).
Future<bool> offerUnlock(BuildContext context, BooksRepository books, CycleLockedException e) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Books are balanced'),
      content: Text('You balanced the books for ${cycleLabel(e.cycle)}. '
          'Changing an entry in it will change its carried-forward balance. '
          'Unlock it to make the change, then balance it again when you’re done.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unlock')),
      ],
    ),
  );
  if (ok != true) return false;
  await books.unlock(e.cycle.id);
  return true;
}
