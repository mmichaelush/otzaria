import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/widgets/layout/adaptive_side_pane.dart';
import 'package:otzaria/widgets/layout/resizable_drag_handle.dart';

import '../../design_system/density/density_harness.dart';

/// הרווחים של חלונית שאינה צמודה: מעל ומתחת לפי הצפיפות, ובצדדים קבועים (שטח
/// הלחיצה של ידית הגרירה נשען עליהם).
void main() {
  const pane = ValueKey('pane');

  Widget build({
    bool attach = false,
    double paneWidth = 300,
    ValueChanged<double>? onWidth,
  }) => AdaptiveSidePane(
    isOpen: true,
    paneWidth: paneWidth,
    minMainContentWidth: 400,
    attachToTopEdge: attach,
    isResizable: true,
    autoHandleResponsiveVisibility: false,
    onClose: () {},
    onPaneWidthChanged: onWidth ?? (_) {},
    mainContent: const SizedBox.expand(),
    paneContent: const SizedBox.expand(key: pane),
  );

  /// הרווחים סביב החלונית (בצד ימין) והידית.
  ({double top, double bottom, double side, double handleWidth}) gaps(
    WidgetTester tester,
    Size window,
  ) {
    final rect = tester.getRect(find.byKey(pane));
    final handle = tester.getRect(find.byType(ResizableDragHandle));
    expect(handle.top, rect.top);
    expect(handle.bottom, rect.bottom);
    return (
      top: rect.top,
      bottom: window.height - rect.bottom,
      side: window.width - rect.right,
      handleWidth: handle.width,
    );
  }

  for (final window in const [Size(1024, 600), Size(1366, 500)]) {
    testWidgets('${window.width.toInt()}x${window.height.toInt()}: 16 פיקסלים '
        'נוספים לגובה החלונית, בלי שינוי בצדדים', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final host = DensityHost(tester, size: window);
      await host.pump(build());
      final regular = gaps(tester, window);
      final regularHeight = tester.getSize(find.byKey(pane)).height;
      final width = tester.getSize(find.byKey(pane)).width;
      expect((regular.top, regular.bottom), (14, 10));

      await host.switchTo(compact: true);
      final compact = gaps(tester, window);
      expect((compact.top, compact.bottom), (4, 4));
      expect(compact.side, regular.side);
      expect(tester.getSize(find.byKey(pane)).width, width);
      expect(tester.getSize(find.byKey(pane)).height, regularHeight + 16);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('שכבה בחלון צר: אותם רווחים', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const window = Size(600, 600);
    final host = DensityHost(tester, size: window);
    await host.pump(build());
    expect(gaps(tester, window).top, 14);
    expect(gaps(tester, window).bottom, 10);
    await host.switchTo(compact: true);
    expect(gaps(tester, window).top, 4);
    expect(gaps(tester, window).bottom, 4);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('חלונית צמודה נשארת בלי רווחים', (tester) async {
    const window = Size(1024, 600);
    final host = DensityHost(tester, size: window, compact: true);
    await host.pump(build(attach: true));
    expect(tester.getSize(find.byKey(pane)).height, window.height);
  });

  testWidgets('במצומצם הידית נגררת גם מהקצה החיצוני שלה', (tester) async {
    final widths = <double>[];
    final host = DensityHost(
      tester,
      size: const Size(1024, 600),
      compact: true,
    );
    await host.pump(build(onWidth: widths.add));
    final handle = tester.getRect(find.byType(ResizableDragHandle));
    await tester.dragFrom(
      Offset(handle.left + 2, handle.top + 2),
      const Offset(-40, 0),
    );
    await tester.pumpAndSettle();
    expect(widths.last, greaterThan(300));
  });
}
