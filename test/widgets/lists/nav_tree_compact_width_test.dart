import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/theme/app_density.dart';
import 'package:otzaria/widgets/lists/nav_tree_tile.dart';

import '../../design_system/density/density_harness.dart';

/// השוליים האופקיים וההזחה בעץ הניווט: במצומצם יותר מקום לשם, וברגיל המידות
/// הקודמות (14 לכרטיס, 12 לשורה, 9 אחרי האייקון, 12 לכל רמה).
void main() {
  const name = 'שם ארוך מאוד של ספר או של כותרת שלא נכנס בשורה אחת בחלונית צרה';

  Widget card(NavTreeTile tile) => NavTreeGroupCard(
    isGroupStart: true,
    isGroupEnd: true,
    child: tile,
  );

  NavTreeTile category({int level = 0, ValueKey<String>? key}) =>
      NavTreeTile.category(
        key: key,
        title: name,
        level: level,
        hasChildren: true,
        count: 128,
        onTap: () {},
        onToggleExpand: () {},
      );

  NavTreeTile heading(int level) => NavTreeTile.heading(
    key: ValueKey('h$level'),
    title: name,
    level: level,
    onTap: () {},
  );

  Rect title(WidgetTester tester, Finder row) => tester.getRect(
    find.descendant(of: row, matching: find.text(name)),
  );

  double width(WidgetTester tester) => tester.view.physicalSize.width;

  for (final paneWidth in const [220.0, 280.0]) {
    testWidgets('חלונית ${paneWidth.toInt()}: יותר מקום לשם במצומצם', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final host = DensityHost(tester, size: Size(paneWidth, 600));
      await host.pump(
        ListView(
          children: [
            card(category(key: const ValueKey('row'))),
            card(heading(0)),
          ],
        ),
      );
      final row = find.byKey(const ValueKey('row'));
      final regular = title(tester, row);
      // RTL: 14 לכרטיס, 12 לשורה, 26 לאייקון, 9 לרווח.
      expect(width(tester) - regular.right, 14 + 12 + 26 + 9);
      final regularHeading = title(tester, find.byKey(const ValueKey('h0')));
      expect(width(tester) - regularHeading.right, 14 + 12);

      await host.switchTo(compact: true);
      final compact = title(tester, row);
      expect(width(tester) - compact.right, 8 + 8 + 22 + 6);
      // 6+6 כרטיס, 4+4 שורה, 3 רווח, 4 מהאייקון שכבר קטן במצומצם.
      expect(compact.width - regular.width, 27);
      final compactHeading = title(tester, find.byKey(const ValueKey('h0')));
      expect(width(tester) - compactHeading.right, 8 + 8);
      expect(compactHeading.width - regularHeading.width, 20);
      debugPrint(
        'M2-13 pane $paneWidth: category title ${regular.width} -> '
        '${compact.width}, heading ${regularHeading.width} -> '
        '${compactHeading.width}',
      );
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('כותרת העץ מיושרת לשמות שבכרטיסים בשתי הצפיפויות', (
    tester,
  ) async {
    final host = DensityHost(tester, size: const Size(280, 600));
    await host.pump(
      ListView(
        children: [
          const NavTreeHeader(title: 'ראש העץ'),
          card(heading(0)),
        ],
      ),
    );
    for (final compact in [false, true, false]) {
      await host.switchTo(compact: compact);
      expect(
        tester.getRect(find.text('ראש העץ')).right,
        title(tester, find.byKey(const ValueKey('h0'))).right,
      );
    }
  });

  group('הזחה בעץ עמוק', () {
    Future<Map<int, double>> indents(
      WidgetTester tester, {
      required DensityHost host,
      required bool compact,
    }) async {
      await host.switchTo(compact: compact);
      final base = title(tester, find.byKey(const ValueKey('h0'))).right;
      return {
        for (var level = 0; level <= 9; level++)
          level: base - title(tester, find.byKey(ValueKey('h$level'))).right,
      };
    }

    Widget tree() => ListView(
      children: [for (var level = 0; level <= 9; level++) card(heading(level))],
    );

    testWidgets('ברגיל 12 לכל רמה; במצומצם צר ההזחה מתכווצת מרמה עמוקה', (
      tester,
    ) async {
      final host = DensityHost(tester, size: const Size(280, 800));
      await host.pump(tree());
      final regular = await indents(tester, host: host, compact: false);
      for (var level = 0; level <= 9; level++) {
        expect(regular[level], 12.0 * level);
      }
      final regularTitle = title(
        tester,
        find.byKey(const ValueKey('h9')),
      ).width;

      final compact = await indents(tester, host: host, compact: true);
      // הרמות הראשונות כמו ברגיל.
      for (var level = 0; level <= 4; level++) {
        expect(compact[level], closeTo(12.0 * level, 0.01));
      }
      // רמה עמוקה יותר תמיד מוזחת יותר, וההזחה לא עוברת שליש מהשורה.
      for (var level = 1; level <= 9; level++) {
        expect(compact[level], greaterThan(compact[level - 1]!));
      }
      expect(compact[9], lessThan((280 - 32) / 3));
      final compactTitle = title(
        tester,
        find.byKey(const ValueKey('h9')),
      ).width;
      expect(compactTitle, greaterThan(regularTitle + 50));
      debugPrint(
        'M1-23 pane 280, level 9: indent ${regular[9]} -> ${compact[9]}, '
        'title $regularTitle -> $compactTitle',
      );
    });

    testWidgets('בחלונית רחבה ההזחה מלאה גם במצומצם', (tester) async {
      final host = DensityHost(tester, size: const Size(700, 800));
      await host.pump(tree());
      final compact = await indents(tester, host: host, compact: true);
      expect(compact[9], closeTo(108, 0.01));
    });
  });

  testWidgets('במידות פנימיות (IntrinsicHeight) אין שגיאה', (tester) async {
    final host = DensityHost(tester, size: const Size(280, 600), compact: true);
    await host.pump(
      SingleChildScrollView(
        child: IntrinsicWidth(child: IntrinsicHeight(child: heading(8))),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const ValueKey('h8'))).height, 42);
  });

  testWidgets('החלפת צפיפות שומרת את הפוקוס על השורה', (tester) async {
    final host = DensityHost(tester, size: const Size(280, 600));
    await host.pump(ListView(children: [card(category(level: 3))]));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'navTreeRow');
    for (final compact in [true, false]) {
      await host.switchTo(compact: compact);
      expect(FocusManager.instance.primaryFocus, same(focused));
    }
  });

  testWidgets('עץ עמוק בחלונית של 220: אין גלישה בהגדלת טקסט, וכפתור ההרחבה '
      'לחיץ', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    for (final scale in const [1.0, 1.3, 2.0]) {
      var toggles = 0;
      final host = DensityHost(
        tester,
        size: const Size(220, 600),
        textScale: scale,
        compact: true,
      );
      final errors = await collectErrors(
        () => host.pump(
          ListView(
            children: [
              card(
                NavTreeTile.heading(
                  title: name,
                  level: 9,
                  hasChildren: true,
                  onTap: () {},
                  onToggleExpand: () => toggles++,
                ),
              ),
            ],
          ),
        ),
      );
      expect(errors, isEmpty, reason: 'הגדלה $scale');
      await tester.tap(find.byType(IconButton));
      expect(toggles, 1);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('השוליים לפי הצפיפות', (tester) async {
    final host = DensityHost(tester);
    late BuildContext context;
    await host.pump(
      Builder(
        builder: (c) {
          AppDensity.of(c);
          context = c;
          return const SizedBox();
        },
      ),
    );
    expect((navTreeSideInset(context), navTreeRowInset(context)), (14, 12));
    await host.switchTo(compact: true);
    expect((navTreeSideInset(context), navTreeRowInset(context)), (8, 8));
  });
}
