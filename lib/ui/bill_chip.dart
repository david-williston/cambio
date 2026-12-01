import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/currencies.dart';

/// A banknote: the real image where we have one, otherwise a coloured
/// rounded rectangle showing the denomination.
///
/// Images are CAD ones listed in [BillLook.asset], or, for any currency, a
/// file named assets/bills/`<code>_<value>.png` if it exists in the bundle.
class BillChip extends StatelessWidget {
  const BillChip({
    super.key,
    required this.currency,
    required this.value,
    this.width = w,
  });

  final CurrencyInfo currency;
  final int value;

  /// Display width; height follows the note's aspect ratio.
  final double width;

  static const double w = 92;
  static const double h = 48;

  double get _h => width * h / w;

  static Future<Set<String>>? _assets;

  static Future<Set<String>> _assetSet() =>
      _assets ??= AssetManifest.loadFromAssetBundle(rootBundle)
          .then((m) => m.listAssets().toSet());

  @override
  Widget build(BuildContext context) {
    final look = currency.looks[value];
    if (look == null) return const SizedBox.shrink();
    final convention = 'assets/bills/${currency.code.toLowerCase()}_$value.png';
    final explicit = look.asset;
    if (explicit != null) return _image(explicit, look.rotate, look);
    return FutureBuilder<Set<String>>(
      future: _assetSet(),
      builder: (_, snap) => snap.data?.contains(convention) == true
          ? _image(convention, look.rotate, look)
          : _chip(look),
    );
  }

  Widget _image(String asset, bool rotate, BillLook look) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: rotate
        // Portrait notes: turned sideways into a fixed landscape box.
        ? SizedBox(
            width: width,
            height: look.height > 0 ? width * look.width / look.height : _h,
            child: RotatedBox(
              quarterTurns: 1,
              child: Image.asset(
                asset,
                fit: BoxFit.fill,
                errorBuilder: (_, _, _) => _chip(look),
              ),
            ),
          )
        // Landscape notes keep their own aspect ratio at the standard height.
        : Image.asset(
            asset,
            width: width,
            fit: BoxFit.fitWidth,
            errorBuilder: (_, _, _) => _chip(look),
          ),
  );

  Widget _chip(BillLook look) => Container(
    width: width,
    height: _h,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: look.color,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.5),
        width: 1.5,
      ),
    ),
    child: Text(
      '$value',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}
