import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/currencies.dart';
import '../logic/currency_choice.dart';
import '../strings.dart';

/// Drops the list of currencies down from [anchor], the code that was tapped,
/// which stays in view above it. Resolves to the chosen currency, or null if
/// dismissed. [other] is the currency on the opposite side: choosing it swaps
/// the sides. The [recent] codes are listed first, above a divider.
Future<CurrencyInfo?> pickCurrency(
  BuildContext context, {
  required BuildContext anchor,
  required bool left,
  required String title,
  required CurrencyInfo current,
  required CurrencyInfo other,
  required List<String> recent,
}) {
  final navigator = Navigator.of(context);
  final box = anchor.findRenderObject()! as RenderBox;
  final top = box
      .localToGlobal(
        Offset(0, box.size.height),
        ancestor: navigator.context.findRenderObject(),
      )
      .dy;
  return showGeneralDialog<CurrencyInfo>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260),
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (context, animation, _) => _CurrencyDropDown(
      animation: CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      top: top,
      left: left,
      title: title,
      current: current,
      other: other,
      recent: recent,
    ),
  );
}

class _CurrencyDropDown extends StatelessWidget {
  const _CurrencyDropDown({
    required this.animation,
    required this.top,
    required this.left,
    required this.title,
    required this.current,
    required this.other,
    required this.recent,
  });

  final Animation<double> animation;

  /// Right below the tapped code.
  final double top;

  /// On the left side of the screen, under the left code, or on the right.
  final bool left;
  final String title;
  final CurrencyInfo current;
  final CurrencyInfo other;
  final List<String> recent;

  static const _width = 336.0;
  static const _margin = 12.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    return Stack(
      children: [
        // Only what is below the codes dims, so the tapped one stays clear.
        Positioned.fill(
          top: top,
          child: IgnorePointer(
            child: FadeTransition(
              opacity: animation,
              child: const ColoredBox(color: Color(0x52000000)),
            ),
          ),
        ),
        Positioned(
          top: top,
          left: left ? _margin : null,
          right: left ? null : _margin,
          width: math.min(_width, media.size.width - 2 * _margin),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(
                160,
                media.size.height - top - media.padding.bottom - _margin,
              ),
            ),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: Material(
                key: const Key('currency-list'),
                color: scheme.surface,
                elevation: 12,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                // Unrolls downwards, its top edge fixed under the code.
                child: SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, c) in CurrencyChoice.ordered(
                          recent,
                        ).indexed) ...[
                          if (i > 0 && i == recent.length)
                            const Divider(height: 9, indent: 18, endIndent: 18),
                          _row(context, scheme, c),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, ColorScheme scheme, CurrencyInfo c) =>
      ListTile(
        key: Key('pick-${c.code}'),
        minTileHeight: 60,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        leading: Text(c.flag, style: const TextStyle(fontSize: 28)),
        title: Text(
          c.code,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          c.code == other.code ? '${c.name} · ${Strings.swapsSides}' : c.name,
        ),
        trailing: c.code == current.code
            ? Icon(Icons.check, color: scheme.primary)
            : c.code == other.code
            ? Icon(Icons.swap_horiz, color: scheme.onSurfaceVariant)
            : null,
        selected: c.code == current.code,
        selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.5),
        onTap: () => Navigator.of(context).pop(c),
      );
}
