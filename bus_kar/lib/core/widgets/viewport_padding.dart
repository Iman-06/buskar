// lib/core/widgets/viewport_padding.dart
import 'package:flutter/widgets.dart';

import 'ui_constants.dart';

class ViewportPadding extends StatelessWidget {
  const ViewportPadding({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding),
      child: child,
    );
  }
}


