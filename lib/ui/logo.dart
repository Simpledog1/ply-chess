import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// kiv's mark, a bishop split into two purples that read on dark and light
/// alike. The same file is drawn in the sidebar and made into the app icons
/// (`test/make_icon_test.dart`).
const kivBishop = 'assets/brand/kiv-bishop.svg';

/// The bishop beside the name.
const kivLockup = 'assets/brand/kiv-logo-horizontal.svg';

class KivMark extends StatelessWidget {
  const KivMark({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    kivBishop,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}
