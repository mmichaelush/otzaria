import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/library/view/library_rows.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/navigation/side_panels/side_panel_frame.dart';
import 'package:otzaria/search/view/search_panel_rows.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/l10n/settings_l10n_exports.dart';
import 'package:otzaria/widgets/layout/context_overlay_panel.dart';
import 'package:otzaria/widgets/text/otzaria_search_field.dart';

import '../../design_system/density/density_harness.dart';
import '../../helpers/memory_settings_cache.dart';
import '../../library/view/library_panel_harness.dart';

/// "מצומצם" בחלוניות הספרייה, האיתור והחיפוש. ברגיל המידות נשארות בדיוק
/// כמו לפני שהחלוניות הגיבו לצפיפות.
void main() {
  setUp(() => Settings.init(cacheProvider: MemorySettingsCache()));

  ThemeData theme({required bool compact, bool touch = false}) =>
      DensityHost.theme(compact: compact).copyWith(
        materialTapTargetSize: touch
            ? MaterialTapTargetSize.padded
            : MaterialTapTargetSize.shrinkWrap,
      );

  Future<LibraryPanelHarness> pumpLibrary(
    WidgetTester tester, {
    required bool compact,
    bool touch = false,
    Size size = const Size(1200, 900),
    double textScale = 1,
    SettingsLanguage language = SettingsLanguage.hebrew,
  }) => LibraryPanelHarness.live(
    tester,
    library: panelLibrary([
      panelCategory(
        'הלכה',
        books: (self) => [
          for (var i = 0; i < 40; i++)
            TextBook(title: 'ספר $i', order: i, category: self),
        ],
      ),
      panelCategory('תנ"ך'),
    ]),
    options: PanelOptions(
      size: size,
      textScale: textScale,
      language: language,
      theme: theme(compact: compact, touch: touch),
    ),
  );

  Rect panelRect(WidgetTester tester) =>
      tester.getRect(find.byType(SidePanelFrame));

  group('ספרייה', () {
    for (final (:compact, :row, :folder, :inset, :icon) in [
      (compact: false, row: 44.0, folder: 42.0, inset: 16.0, icon: 26.0),
      (compact: true, row: 36.0, folder: 36.0, inset: 8.0, icon: 22.0),
    ]) {
      testWidgets('שורה, שוליים וסמל (compact: $compact)', (tester) async {
        final harness = await pumpLibrary(tester, compact: compact);
        await harness.tapRow(tester, 'הלכה');
        final book = tester.getRect(panelRow('ספר 1'));
        final panel = panelRect(tester);
        expect(book.height, row);
        expect(tester.getSize(panelRow('הלכה')).height, folder);
        expect(
          panel.right - tester.getRect(find.byType(OtzariaSearchField)).right,
          inset,
        );
        final iconBox = find
            .descendant(of: panelRow('ספר 1'), matching: find.byType(Container))
            .first;
        expect(tester.getSize(iconBox), Size.square(icon));
      });
    }

    testWidgets('במגע גובה השורה לא יורד', (tester) async {
      final heights = <double>[];
      for (final compact in [false, true]) {
        final harness = await pumpLibrary(
          tester,
          compact: compact,
          touch: true,
        );
        await harness.tapRow(tester, 'הלכה');
        heights
          ..add(tester.getSize(panelRow('ספר 1')).height)
          ..add(tester.getSize(panelRow('הלכה')).height);
      }
      expect(heights, [44, 42, 44, 44]);
    });

    testWidgets('במצומצם נכנסים יותר ספרים, בלי גלישה גם בטקסט מוגדל', (
      tester,
    ) async {
      final shown = <int>[];
      for (final compact in [false, true]) {
        final harness = await pumpLibrary(
          tester,
          compact: compact,
          size: const Size(640, 480),
        );
        await harness.tapRow(tester, 'הלכה');
        final panel = panelRect(tester);
        shown.add(
          find
              .byType(LibraryRow)
              .evaluate()
              .where(
                (row) =>
                    tester.getRect(find.byWidget(row.widget)).bottom <=
                    panel.bottom,
              )
              .length,
        );
      }
      expect(shown[1], greaterThan(shown[0]));

      for (final language in SettingsLanguage.values) {
        final harness = await pumpLibrary(
          tester,
          compact: true,
          size: const Size(400, 480),
          textScale: 1.6,
          language: language,
        );
        await harness.tapRow(tester, 'הלכה');
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('רכיבי השורות של חלונית החיפוש', () {
    Future<Size> rowSize(
      WidgetTester tester, {
      required bool compact,
      bool touch = false,
      VoidCallback? onTap,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme(compact: compact, touch: touch),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 330,
                child: SearchPanelRow(title: 'שורה', onTap: onTap),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getSize(find.byType(SearchPanelRow));
    }

    testWidgets('44 ברגיל ו-40 במצומצם; במגע שורה לחיצה נשארת 48', (
      tester,
    ) async {
      expect((await rowSize(tester, compact: false)).height, 44);
      expect((await rowSize(tester, compact: true)).height, 40);
      for (final compact in [false, true]) {
        final size = await rowSize(
          tester,
          compact: compact,
          touch: true,
          onTap: () {},
        );
        expect(size.height, 48);
      }
    });

    testWidgets('הרווח מעל מקטע: 16 ברגיל ו-8 במצומצם', (tester) async {
      final host = DensityHost(tester);
      await host.pump(
        const Align(
          alignment: Alignment.topCenter,
          child: SearchPanelSection(title: 'היקף', children: [Text('שורה')]),
        ),
      );
      double gap() =>
          tester.getTopLeft(find.text('היקף')).dy -
          tester.getTopLeft(find.byType(SearchPanelSection)).dy;
      expect(gap(), 16);
      await host.switchTo(compact: true);
      expect(gap(), 8);
    });
  });

  testWidgets('התחתית המשותפת של החלוניות: 16/8 ברגיל, 8/4 במצומצם', (
    tester,
  ) async {
    final host = DensityHost(tester);
    await host.pump(
      const SidePanelFrame(
        icon: Icons.abc,
        title: 'חלונית',
        footer: SizedBox(key: ValueKey('footer'), height: 20),
        child: SizedBox.expand(),
      ),
    );
    Offset inset() =>
        tester.getBottomRight(find.byType(SidePanelFrame)) -
        tester.getBottomRight(find.byKey(const ValueKey('footer')));
    expect(inset(), const Offset(16, 8));
    await host.switchTo(compact: true);
    expect(inset(), const Offset(8, 4));
  });

  testWidgets('החלונית נפתחת ברוחב המשותף גם בחלון רחב במצומצם', (
    tester,
  ) async {
    await pumpLibrary(tester, compact: true);
    expect(find.byType(ContextOverlayPanel), findsOneWidget);
    expect(panelRect(tester).width, closeTo(440, 8));
  });
}
