import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/currencies.dart';

/// A banknote with its value across it: the real image, lightly shaded, where
/// we have one, otherwise a coloured rounded rectangle.
///
/// Images are CAD ones listed in [BillLook.asset], or, for any currency, a
/// file named assets/bills/`<code>_<value>.webp` if it exists in the bundle.
class BillChip extends StatelessWidget {
  const BillChip({
    super.key,
    required this.currency,
    required this.value,
    required this.label,
    required this.labelStyle,
    required this.labelSide,
    this.width = w,
  });

  final CurrencyInfo currency;
  final int value;

  /// The value as written on the note, and its style. The colours are the
  /// chip's own, and a long value shrinks to stay on the note.
  final String label;
  final TextStyle labelStyle;

  /// The end of the note the value sits at: the one by the sign.
  final Alignment labelSide;

  /// Display width; height follows the note's aspect ratio.
  final double width;

  /// Between the value and the note's edge.
  static const double inset = 8;

  static const double w = 92;
  static const double h = 48;

  double get _h => width * h / w;

  static Future<Set<String>>? _assets;

  /// Kept once loaded, so a note built later has its picture from the start.
  static Set<String>? _known;

  static Future<Set<String>> _assetSet() =>
      _assets ??= AssetManifest.loadFromAssetBundle(rootBundle)
          .then((m) => _known = m.listAssets().toSet());

  @override
  Widget build(BuildContext context) {
    final look = currency.looks[value];
    if (look == null) return const SizedBox.shrink();
    final convention =
        'assets/bills/${currency.code.toLowerCase()}_$value.webp';
    final explicit = look.asset;
    if (explicit != null) return _image(explicit, look.rotate, look);
    return FutureBuilder<Set<String>>(
      future: _assetSet(),
      initialData: _known,
      builder: (_, snap) => snap.data?.contains(convention) == true
          ? _image(convention, look.rotate, look)
          : _chip(look),
    );
  }

  Widget _image(String asset, bool rotate, BillLook look) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: Stack(
      alignment: Alignment.center,
      children: [
        _photo(asset, rotate, look),
        const Positioned.fill(child: ColoredBox(color: _shade)),
        Positioned.fill(child: _value()),
      ],
    ),
  );

  /// Enough shade for white numbers, with the note still easy to recognise.
  static const _shade = Color(0x47000000);
  static const _outline = 2.6;

  Widget _value() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: inset),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: labelSide,
      child: Stack(
        children: [
          // A thin black outline, so the value stands out on any note.
          ExcludeSemantics(
            child: Text(
              label,
              maxLines: 1,
              style: labelStyle.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = _outline
                  ..strokeJoin = StrokeJoin.round
                  ..color = Colors.black,
              ),
            ),
          ),
          Text(
            label,
            key: const Key('bill-value'),
            maxLines: 1,
            style: labelStyle.copyWith(color: Colors.white),
          ),
        ],
      ),
    ),
  );

  Widget _photo(String asset, bool rotate, BillLook look) => rotate
      // Portrait notes: turned sideways into a fixed landscape box.
      ? SizedBox(
          width: width,
          height: look.height > 0 ? width * look.width / look.height : _h,
          child: RotatedBox(
            quarterTurns: 1,
            child: Image.asset(
              asset,
              fit: BoxFit.fill,
              errorBuilder: (_, _, _) => _blank(look),
            ),
          ),
        )
      // Landscape notes keep their own aspect ratio at the standard height.
      : Image.asset(
          asset,
          width: width,
          fit: BoxFit.fitWidth,
          errorBuilder: (_, _, _) => _blank(look),
        );

  /// No picture: the note's colour alone, still with its value.
  Widget _chip(BillLook look) => Stack(
    children: [
      _blank(look),
      Positioned.fill(child: _value()),
    ],
  );

  Widget _blank(BillLook look) => Container(
    width: width,
    height: _h,
    decoration: BoxDecoration(
      color: look.color,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.5),
        width: 1.5,
      ),
    ),
  );
}
