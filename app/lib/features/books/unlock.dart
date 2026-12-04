import 'package:material_ui/material_ui.dart';

import '../../core/cycles.dart';
import '../../data/repositories/books_repository.dart';

/// For changes that would alter every balanced cycle at once (like an
/// account's starting balance): offers to unlock them all. Returns true if
/// the person agreed (so the caller can retry).
Future<bool> offerUnlockAll(BuildContext context, BooksRepository books, BooksLockedException e) async {
  final n = e.cycles.length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('This changes balanced books'),
      content: Text('An account’s starting balance is part of every balance worked out from it, so this changes '
          '$n balanced cycle${n == 1 ? '' : 's'}. Unlock ${n == 1 ? 'it' : 'them'} and save? '
          'You can balance ${n == 1 ? 'it' : 'them'} again afterwards.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unlock and save')),
      ],
    ),
  );
  if (ok != true) return false;
  await books.unlockAll(e.cycles.map((c) => c.id));
  return true;
}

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
