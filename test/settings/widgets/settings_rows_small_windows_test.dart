// שורות הגדרה, תוצאות חיפוש ופעולות דיווח: הכותרת לפי רוחב השורה עצמה, והריפוד
// לפי הצפיפות.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/settings/panels/report_panel_widgets.dart';
import 'package:otzaria/settings/search/settings_search_models.dart';
import 'package:otzaria/settings/search/settings_search_results_view.dart';
import 'package:otzaria/settings/view/settings_screen.dart';
import 'package:otzaria/settings/widgets/settings_card.dart';
import 'package:otzaria/widgets/controls/segmented_control.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';

const _title = 'הצגת סימון הפרשנים הקשורים לשורה';

TargetPlatformVariant _platform({bool touch = false}) =>
    TargetPlatformVariant.only(touch ? TargetPlatform.android : goldenPlatform);

void main() {
  setUpAll(loadGoldenFonts);

  group('כותרת שורת הגדרה', () {
    final rows = <String, Widget>{
      'SettingsSwitchTile': SettingsSwitchTile(
        icon: Icons.settings,
        title: _title,
        value: true,
        onChanged: (_) {},
      ),
      'SettingsActionTile.text': SettingsActionTile.text(
        icon: Icons.settings,
        title: _title,
        onTap: () {},
      ),
      'SettingsSegmentedTile': SettingsSegmentedTile<int>(
        title: _title,
        options: const [
          SegmentOption(value: 0, label: 'אפשרות ראשונה'),
          SegmentOption(value: 1, label: 'אפשרות שנייה'),
        ],
        currentValue: 0,
        onChanged: (_) {},
      ),
    };

    Future<RenderParagraph> title(
      WidgetTester tester,
      Widget row,
      double width,
    ) async {
      final run = await pumpResponsive(
        tester,
        const ResponsiveViewport(1366, 768),
        (_) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, child: row),
        ),
      );
      run.release();
      run.expectClean();
      return tester.renderObject<RenderParagraph>(find.text(_title));
    }

    for (final MapEntry(key: name, value: row) in rows.entries) {
      testWidgets('$name: שורה צרה בחלון רחב — הכותרת לא נקטעת', (
        tester,
      ) async {
        final narrow = await title(tester, row, 340);
        expect(narrow.maxLines, 2);
        expect(narrow.didExceedMaxLines, isFalse);
      }, variant: _platform());

      testWidgets('$name: שורה רחבה — שורה אחת, כמו קודם', (tester) async {
        final wide = await title(tester, row, 800);
        expect(wide.maxLines, 1);
        expect(wide.didExceedMaxLines, isFalse);
      }, variant: _platform());
    }
  });

  group('תוצאות חיפוש', () {
    final results = [
      for (var i = 0; i < 20; i++)
        SettingsSearchEntry(
          id: 'id$i',
          tab: SettingsTab.design,
          cardId: 'card$i',
          title: 'צפיפות ממשק $i',
          // כל תוצאה שלישית בלי שורת משנה.
          subtitle: i % 3 == 2 ? '' : 'הסבר קצר על ההגדרה',
        ),
    ];

    Finder tile(int i) => find.ancestor(
      of: find.text('צפיפות ממשק $i', findRichText: true),
      matching: find.byType(InkWell),
    );

    for (final (touch, compact, titleOnly) in const [
      (false, false, null),
      (false, true, 40.0),
      (true, false, null),
      (true, true, 48.0),
    ]) {
      testWidgets(
        '${touch ? 'מגע' : 'עכבר'} ${compact ? 'מצומצם' : 'רגיל'}',
        (tester) async {
          var tapped = 0;
          final run = await pumpResponsive(
            tester,
            ResponsiveViewport(1024, 600, compact: compact, touch: touch),
            (_) => SettingsSearchResultsView(
              query: '',
              results: results,
              onResultTap: (_) => tapped++,
            ),
          );
          run.release();
          final a = tester.getRect(tile(0));
          final b = tester.getRect(tile(1));
          final c = tester.getRect(tile(2));
          debugPrint(
            'MEASURE search | touch=$touch compact=$compact | '
            'top ${a.top} pitch ${b.top - a.top} titleOnly ${c.height} '
            'right ${1024 - a.right}',
          );
          expect(b.top - a.bottom, compact ? 4 : 6);
          expect(a.top, compact ? 8 : 12);
          if (titleOnly != null) {
            expect(c.height, greaterThanOrEqualTo(titleOnly));
          }
          expect(a.height, greaterThanOrEqualTo(touch ? 48 : 40));
          await tester.tap(tile(0));
          expect(tapped, 1);
          run.release();
          run.expectClean();
        },
        variant: _platform(touch: touch),
      );
    }
  });

  for (final compact in const [false, true]) {
    testWidgets(
      'פעולות הדיווח מתחילות בקו הטקסט של השורה '
      '(${compact ? 'מצומצם' : 'רגיל'})',
      (tester) async {
        final run = await pumpResponsive(
          tester,
          ResponsiveViewport(360, 640, compact: compact),
          (context) => SettingsCard.compactRows(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ListTile(
                  leading: Icon(Icons.bug_report),
                  title: Text('דיווח'),
                ),
                buildReportActions(
                  children: [
                    for (var i = 0; i < 4; i++)
                      SizedBox(key: ValueKey('a$i'), width: 130, height: 40),
                  ],
                ),
              ],
            ),
          ),
        );
        run.release();
        final wrap = tester.getRect(find.byType(Wrap));
        final padding = tester
            .widget<Padding>(
              find
                  .ancestor(
                    of: find.byType(Wrap),
                    matching: find.byType(Padding),
                  )
                  .first,
            )
            .padding
            .resolve(TextDirection.rtl);
        expect(padding.right, compact ? 48 : 56);
        expect(padding.left, compact ? 12 : 16);
        expect(padding.bottom, compact ? 8 : 12);
        expect(
          wrap.right,
          lessThanOrEqualTo(tester.getRect(find.text('דיווח')).right + 0.5),
        );
        run.release();
        run.expectClean();
      },
      variant: _platform(),
    );
  }
}
