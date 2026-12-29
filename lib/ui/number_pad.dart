import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../strings.dart';

/// Calculator keys drawn inside the screen, so typing an amount never raises
/// the phone's keyboard. They share out whatever height they are given.
class NumberPad extends StatelessWidget {
  const NumberPad({
    super.key,
    required this.onDigit,
    required this.onOperator,
    required this.onEquals,
    required this.onBackspace,
    required this.onClear,
  });

  final ValueChanged<int> onDigit;

  /// Called with one of "+−×÷".
  final ValueChanged<String> onOperator;
  final VoidCallback onEquals;
  final VoidCallback onBackspace;

  /// The C key, and a long press on the back key.
  final VoidCallback onClear;

  Widget _key(
    BuildContext context,
    Widget child,
    VoidCallback onTap, {
    VoidCallback? onLongPress,
    Color? color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: color ?? scheme.onSurface.withValues(alpha: 0.07),
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            onLongPress: onLongPress == null
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    onLongPress();
                  },
            child: Center(child: child),
          ),
        ),
      ),
    );
  }

  static Widget _label(String text, {double size = 28, String? spoken}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          semanticsLabel: spoken,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
        ),
      );

  Widget _digit(BuildContext context, int d) =>
      _key(context, _label('$d'), () => onDigit(d));

  Widget _zeros(BuildContext context, int count) =>
      _key(context, _label('0' * count, size: 24), () {
        for (var i = 0; i < count; i++) {
          onDigit(0);
        }
      });

  Widget _operator(BuildContext context, String op, String spoken) => _key(
    context,
    _label(op, size: 32, spoken: spoken),
    () => onOperator(op),
    color: Theme.of(context).colorScheme.primaryContainer,
  );

  static Widget _row(List<Widget> keys) => Expanded(
    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: keys),
  );

  /// Two rows of keys with a fourth column beside them.
  static Widget _block(List<Widget> rows, List<Widget> side) => Expanded(
    flex: 2,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 3, child: Column(children: rows)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: side,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        _row([
          _operator(context, '+', Strings.plus),
          _operator(context, '−', Strings.minus),
          _operator(context, '×', Strings.times),
          _operator(context, '÷', Strings.divide),
        ]),
        // "=" is one tall key beside these two rows.
        _block(
          [
            _row([
              for (final d in const [7, 8, 9]) _digit(context, d),
            ]),
            _row([
              for (final d in const [4, 5, 6]) _digit(context, d),
            ]),
          ],
          [
            _key(
              context,
              _label('=', size: 32, spoken: Strings.equals),
              onEquals,
              color: scheme.primaryContainer,
            ),
          ],
        ),
        // Back sits beside 000, where the thumb is after a zero too many. C is
        // tinted, so it is not mistaken for it.
        _block(
          [
            _row([
              for (final d in const [1, 2, 3]) _digit(context, d),
            ]),
            _row([_digit(context, 0), _zeros(context, 2), _zeros(context, 3)]),
          ],
          [
            _key(
              context,
              _label('C', spoken: Strings.clear),
              onClear,
              color: scheme.errorContainer,
            ),
            _key(
              context,
              const Icon(
                Icons.backspace_outlined,
                semanticLabel: Strings.backspace,
              ),
              onBackspace,
              onLongPress: onClear,
            ),
          ],
        ),
      ],
    );
  }
}
