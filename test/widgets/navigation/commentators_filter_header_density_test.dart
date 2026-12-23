import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/widgets/navigation/commentators_filter_header.dart';

import '../../design_system/density/density_harness.dart';

/// כותרת "בחירת מפרשים": 56 ברגיל; במצומצם גובהה הוא יעד הלחיצה של כפתור
/// החזרה.
void main() {
  for (final platform in const [
    TargetPlatform.windows,
    TargetPlatform.android,
  ]) {
    final touch = platform == TargetPlatform.android;
    testWidgets('${platform.name}: 56 ברגיל, ${touch ? 48 : 40} במצומצם', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      for (final scale in const [1.0, 1.3, 2.0]) {
        var backs = 0;
        final host = DensityHost(
          tester,
          size: const Size(280, 500),
          textScale: scale,
        );
        await host.pump(
          Column(children: [CommentatorsFilterHeader(onBack: () => backs++)]),
        );
        final header = find.byType(CommentatorsFilterHeader);
        final button = find.byType(IconButton);
        expect(tester.getSize(header).height, 56);
        final regularButton = tester.getSize(button);

        await host.switchTo(compact: true);
        expect(tester.getSize(header).height, touch ? 48 : 40);
        expect(tester.getSize(button).height, touch ? 48 : 40);
        expect(tester.getSize(button).width, regularButton.width);
        // הקצה התחתון של הכפתור לחיץ, והפעולה נשארת.
        await tester.tapAt(
          tester.getRect(button).bottomCenter - const Offset(0, 2),
        );
        expect(backs, 1);
        expect(find.byTooltip('חזרה למפרשים'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
