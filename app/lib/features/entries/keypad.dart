import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// What a key press means. Sealed classes let `switch` check that every case
/// is handled: add a new kind of key and the compiler points at every switch
/// that needs updating.
sealed class KeyAction {
  const KeyAction();
}

class DigitKey extends KeyAction {
  const DigitKey(this.digit);
  final String digit;
}

class DotKey extends KeyAction {
  const DotKey();
}

class OpKey extends KeyAction {
  const OpKey(this.op);
  final String op;
}

class EqualsKey extends KeyAction {
  const EqualsKey();
}

class BackspaceKey extends KeyAction {
  const BackspaceKey();
}

/// Maps a physical keyboard press (web/desktop) to a keypad action.
KeyAction? keyActionFor(KeyEvent event) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) return null;
  final k = event.logicalKey;
  if (k == LogicalKeyboardKey.backspace) return const BackspaceKey();
  return switch (event.character) {
    final c? when RegExp(r'^\d$').hasMatch(c) => DigitKey(c),
    '.' || ',' => const DotKey(),
    '+' => const OpKey('+'),
    '-' => const OpKey('−'),
    '*' || 'x' || 'X' => const OpKey('×'),
    '/' => const OpKey('÷'),
    '=' => const EqualsKey(),
    _ => null,
  };
}

/// The 4×4 calculator pad from MyMoney: operators on the left.
class Keypad extends StatelessWidget {
  const Keypad({super.key, required this.onKey});
  final ValueChanged<KeyAction> onKey;

  @override
  Widget build(BuildContext context) {
    const rows = [
      [OpKey('+'), DigitKey('7'), DigitKey('8'), DigitKey('9')],
      [OpKey('−'), DigitKey('4'), DigitKey('5'), DigitKey('6')],
      [OpKey('×'), DigitKey('1'), DigitKey('2'), DigitKey('3')],
      [OpKey('÷'), DigitKey('0'), DotKey(), EqualsKey()],
    ];
    return Column(
      children: [
        for (final row in rows)
          Expanded(
            child: Row(
              children: [for (final k in row) Expanded(child: _KeyButton(k, onKey))],
            ),
          ),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton(this.action, this.onKey);
  final KeyAction action;
  final ValueChanged<KeyAction> onKey;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isOp = action is OpKey || action is EqualsKey;
    final (String label, String semantics) = switch (action) {
      DigitKey(:final digit) => (digit, digit),
      DotKey() => ('.', 'decimal point'),
      OpKey(op: '+') => ('+', 'plus'),
      OpKey(op: '−') => ('−', 'minus'),
      OpKey(op: '×') => ('×', 'times'),
      OpKey(:final op) => (op, 'divided by'),
      EqualsKey() => ('=', 'equals'),
      BackspaceKey() => ('⌫', 'delete'),
    };
    return Padding(
      key: ValueKey('key-$label'), // lets tests find a key without matching the display
      padding: const EdgeInsets.all(3),
      child: Material(
        color: isOp ? c.secondaryContainer : c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onKey(action),
          child: Semantics(
            label: semantics,
            button: true,
            excludeSemantics: true,
            child: Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: isOp ? c.onSecondaryContainer : c.onSurface,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
