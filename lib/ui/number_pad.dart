import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A number pad drawn inside the screen, so typing an amount never raises the
/// phone's keyboard over the rest of the layout. Adapted from Effectivo.
class NumberPad extends StatelessWidget {
  const NumberPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    required this.onNext,
    required this.nextLabel,
  });

  final ValueChanged<int> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onNext;
  final String nextLabel;

  Widget _key(BuildContext context, Widget child, VoidCallback onTap) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: fg.withValues(alpha: 0.07),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(height: 48, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  Widget _digit(BuildContext context, int d) => _key(
    context,
    Text(
      '$d',
      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
    ),
    () => onDigit(d),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final row in const [
        [1, 2, 3],
        [4, 5, 6],
        [7, 8, 9],
      ])
        Row(children: [for (final d in row) _digit(context, d)]),
      Row(
        children: [
          _key(
            context,
            const Text(
              '00',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            () {
              onDigit(0);
              onDigit(0);
            },
          ),
          _digit(context, 0),
          _key(context, const Icon(Icons.backspace_outlined), onBackspace),
        ],
      ),
      const SizedBox(height: 4),
      SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FilledButton(
            onPressed: onNext,
            child: Text(nextLabel),
          ),
        ),
      ),
    ],
  );
}
