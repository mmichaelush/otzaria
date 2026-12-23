// שמות הפריטים בעמודת הניווט, בחלון הראשי האמיתי: "מצומצם" שנבחר ו"אוטומטי".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/navigation/nav_rail_item.dart';

import 'nav_rail_window_host.dart';

const _desktop = TargetPlatformVariant({TargetPlatform.windows});

/// שבעה פריטים קבועים ושלושה מוצמדים.
const _count = 10;

void main() {
  setUpAll(loadNavRailFonts);

  bool labels(WidgetTester tester) => tester
      .widgetList<NavRailItem>(find.byType(NavRailItem))
      .map((item) => item.showLabel)
      .toSet()
      .single;

  double maxScroll(WidgetTester tester) => Scrollable.of(
    tester.element(find.byType(NavRailItem).first),
  ).position.maxScrollExtent;

  testWidgets('"מצומצם" ב-1366×500: אייקונים בלבד, וכל הפריטים נראים', (
    tester,
  ) async {
    await pumpNavRailWindow(tester, size: const Size(1366, 500), compact: true);
    expect(tester.takeException(), isNull);
    expect(find.byType(NavRailItem), findsNWidgets(_count));
    expect(labels(tester), isFalse);
    expect(maxScroll(tester), 0);
    expect(fullyVisibleNavRailItems(tester), _count);
  }, variant: _desktop);

  testWidgets('"רגיל" ו"אוטומטי" ב-1366×500: השמות נשארים', (tester) async {
    for (final compact in [false, null]) {
      await pumpNavRailWindow(
        tester,
        size: const Size(1366, 500),
        compact: compact,
      );
      expect(tester.takeException(), isNull);
      expect(labels(tester), isTrue);
      expect(
        tester.widget<NavRailItem>(find.byType(NavRailItem).first).compact,
        isFalse,
      );
    }
  }, variant: _desktop);

  testWidgets('"אוטומטי": השמות נעלמים רק כשאינם נכנסים', (tester) async {
    // שבעה פריטים; כותרת החלון 32, ולכן לסרגל 447 ב-479 ו-428 ב-460.
    for (final (height, shown) in [(479.0, true), (460.0, false)]) {
      await pumpNavRailWindow(
        tester,
        size: Size(1366, height),
        compact: null,
        pinned: false,
      );
      expect(
        AppDensity.of(tester.element(find.byType(NavRailItem).first)).isCompact,
        isTrue,
      );
      expect(labels(tester), shown, reason: 'גובה $height');
      expect(maxScroll(tester), 0);
      expect(tester.takeException(), isNull);
    }
  }, variant: _desktop);

  testWidgets('מגע 640×360 "אוטומטי": בלי גלישה, 48 לכפתור, והכול נגיש', (
    tester,
  ) async {
    await pumpNavRailWindow(
      tester,
      size: const Size(640, 360),
      compact: null,
      touch: true,
    );
    expect(tester.takeException(), isNull);
    expect(labels(tester), isFalse);
    expect(tester.getSize(navRailButton('עיון')).height, 48);
    await tester.ensureVisible(navRailButton('הגדרות'));
    await settleNavRailWindow(tester);
    expect(navRailButton('הגדרות').hitTestable(), findsOneWidget);
  });

  testWidgets('הגדלת טקסט 2.0: בלי גלישה בשני המצבים', (tester) async {
    for (final compact in [true, null]) {
      await pumpNavRailWindow(
        tester,
        size: const Size(1366, 470),
        compact: compact,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(labels(tester), isFalse);
      expect(tester.getSize(navRailItem('עיון')).height, 44);
    }
  }, variant: _desktop);

  testWidgets('שינוי הצפיפות ומעבר הסף תוך כדי שימוש שומרים על הפוקוס', (
    tester,
  ) async {
    await pumpNavRailWindow(
      tester,
      size: const Size(1366, 479),
      compact: null,
      pinned: false,
    );
    expect(labels(tester), isTrue);
    final icon = find.descendant(
      of: navRailButton('עיון'),
      matching: find.byType(AnimatedSwitcher),
    );
    Focus.of(tester.element(icon)).requestFocus();
    await tester.pump();
    final node = FocusManager.instance.primaryFocus!;
    final element = tester.element(navRailButton('עיון'));

    Future<void> check(bool shown, String reason) async {
      await settleNavRailWindow(tester);
      expect(labels(tester), shown, reason: reason);
      expect(
        tester.element(navRailButton('עיון')),
        same(element),
        reason: reason,
      );
      expect(node.hasPrimaryFocus, isTrue, reason: reason);
      expect(tester.takeException(), isNull, reason: reason);
    }

    updateNavRailSettings(
      tester,
      (s) => s.copyWith(compactMenuMode: true, compactMenuModeIsSet: true),
    );
    await check(false, 'נבחר מצומצם');
    updateNavRailSettings(
      tester,
      (s) => s.copyWith(compactMenuMode: false, compactMenuModeIsSet: true),
    );
    await check(true, 'נבחר רגיל');
    updateNavRailSettings(
      tester,
      (s) => s.copyWith(compactMenuMode: false, compactMenuModeIsSet: false),
    );
    await check(true, 'אוטומטי, 479');
    tester.view.physicalSize = const Size(1366, 440);
    await check(false, 'אוטומטי, 440');
    tester.view.physicalSize = const Size(1366, 768);
    await check(true, 'אוטומטי, 768');
  }, variant: _desktop);

  testWidgets('ממשק באנגלית: הסרגל משמאל, אייקונים בלבד ובלי גלישה', (
    tester,
  ) async {
    await pumpNavRailWindow(
      tester,
      size: const Size(1366, 500),
      compact: true,
      language: 'en',
    );
    expect(tester.takeException(), isNull);
    expect(labels(tester), isFalse);
    expect(tester.getTopLeft(find.byType(NavRailItem).first).dx, 0);
    expect(fullyVisibleNavRailItems(tester), _count);
  }, variant: _desktop);
}
