import 'package:flutter/material.dart';

/// Keeps the app the width of a phone, centred, in a wide browser window. The
/// widgets inside are told the narrower width, so they lay out as on a phone.
class PhoneColumn extends StatelessWidget {
  const PhoneColumn({super.key, required this.child});

  final Widget child;

  static const maxWidth = 460.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final wide = media.size.width > maxWidth;
    final scheme = Theme.of(context).colorScheme;
    // The same widgets either way, so resizing the window loses nothing.
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: wide ? maxWidth : media.size.width,
          child: MediaQuery(
            data: media.copyWith(
              size: Size(wide ? maxWidth : media.size.width, media.size.height),
            ),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
