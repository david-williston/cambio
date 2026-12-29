import 'package:flutter/material.dart';

import '../data/currencies.dart';
import '../logic/currency_choice.dart';
import '../strings.dart';

/// Bottom sheet listing every supported currency. Resolves to the chosen one,
/// or null if dismissed. [other] is the currency on the opposite side:
/// choosing it swaps the sides. The [recent] codes are listed first,
/// above a divider.
Future<CurrencyInfo?> pickCurrency(
  BuildContext context, {
  required String title,
  required CurrencyInfo current,
  required CurrencyInfo other,
  required List<String> recent,
}) => showModalBottomSheet<CurrencyInfo>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final (i, c) in CurrencyChoice.ordered(recent).indexed) ...[
              if (i > 0 && i == recent.length)
                const Divider(indent: 24, endIndent: 24),
              ListTile(
                key: Key('pick-${c.code}'),
                minTileHeight: 64,
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Text(c.flag, style: const TextStyle(fontSize: 30)),
                title: Text(
                  c.code,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  c.code == other.code
                      ? '${c.name} · ${Strings.swapsSides}'
                      : c.name,
                ),
                trailing: c.code == current.code
                    ? Icon(Icons.check, color: scheme.primary)
                    : c.code == other.code
                    ? Icon(Icons.swap_horiz, color: scheme.onSurfaceVariant)
                    : null,
                selected: c.code == current.code,
                onTap: () => Navigator.of(context).pop(c),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  },
);
