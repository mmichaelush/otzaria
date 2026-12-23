// חלון הארגונים בחלון צר: שוליים של 8 כמו בשאר הדיאלוגים, ולא 40.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/services/support_organizations_service.dart';
import 'package:otzaria/widgets/dialogs/ad_popup_dialog.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';

void main() {
  setUpAll(loadGoldenFonts);
  setUp(() {
    SupportOrganizationsService.resetCache();
    rootBundle.clear();
  });

  for (final (viewport, width) in const [
    (ResponsiveViewport(360, 800, touch: true), 344.0),
    (ResponsiveViewport(360, 800, touch: true, compact: true), 344.0),
    (ResponsiveViewport(360, 800, touch: true, textScale: 1.3), 344.0),
    (ResponsiveViewport(599, 800), 583.0),
    // מ-600 ומעלה כמו קודם: 40 מכל צד, עד 600.
    (ResponsiveViewport(600, 800), 520.0),
    (ResponsiveViewport(1366, 768), 600.0),
  ]) {
    testWidgets(
      'רוחב החלון ב-$viewport הוא $width',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final run = await pumpResponsive(
          tester,
          viewport,
          (_) => const AdPopupDialog(title: 'ארגוני סיוע'),
          settle: false,
        );
        run.release();
        for (
          var i = 0;
          i < 20 && find.text('קווי חירום').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.text('קווי חירום'), findsOneWidget);
        final surface = find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first;
        expect(tester.getSize(surface).width, width);
        expectInsideViewport(tester, run, surface, name: 'החלון');
        expectVisible(tester, run, find.text('אל תציג שוב'), name: 'אל תציג');
        expectVisible(tester, run, find.byTooltip('סגור'), name: 'סגירה');
        run.release();
        run.expectClean();
      },
      variant: TargetPlatformVariant.only(
        viewport.touch ? TargetPlatform.android : goldenPlatform,
      ),
    );
  }
}
