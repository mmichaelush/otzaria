import 'dart:ui' show Tristate;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/theme/app_theme_data.dart';
import 'package:otzaria/widgets/misc/rtl_icon.dart';
import 'package:otzaria/widgets/navigation/nav_rail_column.dart';
import 'package:otzaria/widgets/navigation/nav_rail_item.dart';
import 'package:otzaria/widgets/navigation/nav_rail_labels.dart';

import '../../support/golden_fonts.dart';

const _names = ['ספרייה', 'איתור', 'עיון', 'חיפוש', 'כלים', 'הרחבות'];
const _shortcut = 'CTRL + SHIFT + F';

ThemeData _theme() => AppThemeData.light(
  ColorScheme.fromSeed(seedColor: Colors.brown),
  compactMenuMode: true,
);

void main() {
  setUpAll(loadGoldenFonts);

  group('מדיניות התוויות', () {
    NavRailLabels of(NavRailLabelPolicy policy, {bool? choice}) =>
        policy.labelsFor(
          isCompact: choice ?? true,
          isExplicit: choice != null,
        );

    test('צפיפות רגילה: שמות בכל מדיניות', () {
      for (final policy in NavRailLabelPolicy.values) {
        expect(of(policy, choice: false), NavRailLabels.shown);
        expect(
          policy.labelsFor(isCompact: false, isExplicit: false),
          NavRailLabels.shown,
          reason: '"אוטומטי" בחלון גדול',
        );
      }
    });

    test('"מצומצם" שנבחר מול "אוטומטי" בחלון קטן', () {
      const expected = {
        NavRailLabelPolicy.keep: (NavRailLabels.shown, NavRailLabels.shown),
        NavRailLabelPolicy.anyCompact: (
          NavRailLabels.hidden,
          NavRailLabels.hidden,
        ),
        NavRailLabelPolicy.explicitCompact: (
          NavRailLabels.hidden,
          NavRailLabels.shown,
        ),
        NavRailLabelPolicy.overflow: (
          NavRailLabels.whenAllFit,
          NavRailLabels.whenAllFit,
        ),
        NavRailLabelPolicy.explicitCompactOrOverflow: (
          NavRailLabels.hidden,
          NavRailLabels.whenAllFit,
        ),
      };
      expect(expected.keys, unorderedEquals(NavRailLabelPolicy.values));
      for (final MapEntry(key: policy, value: labels) in expected.entries) {
        expect(
          (of(policy, choice: true), of(policy)),
          labels,
          reason: policy.name,
        );
      }
    });

    test('המדיניות הנוכחית היא ההצעה: B+C', () {
      expect(
        NavRailLabelPolicy.current,
        NavRailLabelPolicy.explicitCompactOrOverflow,
      );
    });
  });

  group('NavRailItem בלי תווית', () {
    Future<void> pumpItem(
      WidgetTester tester, {
      required bool showLabel,
      String? tooltip = _shortcut,
      bool isSelected = true,
      bool isTourHighlighted = false,
      TextDirection direction = TextDirection.rtl,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Directionality(
          textDirection: direction,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: NavRailItem(
              icon: FluentIcons.library_24_regular,
              label: 'ספרייה',
              tooltip: tooltip,
              isSelected: isSelected,
              isTourHighlighted: isTourHighlighted,
              compact: true,
              showLabel: showLabel,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    for (final (platform, button, item) in [
      (TargetPlatform.windows, 40.0, 44.0),
      (TargetPlatform.android, 48.0, 52.0),
    ]) {
      testWidgets(
        'שטח הלחיצה נשאר $button, והפריט $item',
        (tester) async {
          await pumpItem(tester, showLabel: true);
          final withLabel = tester.getSize(find.byType(IconButton));
          final fullHeight = tester.getSize(find.byType(NavRailItem)).height;
          await pumpItem(tester, showLabel: false);
          expect(find.text('ספרייה'), findsNothing);
          expect(tester.getSize(find.byType(IconButton)), withLabel);
          expect(withLabel.height, button);
          expect(tester.getSize(find.byType(NavRailItem)).height, item);
          expect(fullHeight, greaterThan(item + 15));
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('קורא המסך: השם, הקיצור והבחירה זהים, והשם פעם אחת', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      Future<SemanticsData> data({required bool showLabel}) async {
        await pumpItem(tester, showLabel: showLabel);
        return tester.getSemantics(find.byType(IconButton)).getSemanticsData();
      }

      final shown = await data(showLabel: true);
      final hidden = await data(showLabel: false);
      for (final d in [shown, hidden]) {
        expect(d.label, 'ספרייה');
        expect(d.tooltip, _shortcut);
        expect(d.flagsCollection.isSelected, Tristate.isTrue);
        expect(d.flagsCollection.isButton, isTrue);
        expect(d.hasAction(SemanticsAction.tap), isTrue);
      }

      await pumpItem(tester, showLabel: false, tooltip: null);
      final tool = tester
          .getSemantics(find.byType(IconButton))
          .getSemanticsData();
      expect(tool.label, 'ספרייה');
      expect(tool.tooltip, isEmpty);
      handle.dispose();
    });

    testWidgets('יעד הסיור מסומן גם בלי תווית', (tester) async {
      Color? iconColor() => tester
          .widget<Icon>(
            find.descendant(
              of: find.byType(RtlIcon),
              matching: find.byType(Icon),
            ),
          )
          .color;
      await pumpItem(tester, showLabel: false, isSelected: false);
      final plain = iconColor();
      await pumpItem(
        tester,
        showLabel: false,
        isSelected: false,
        isTourHighlighted: true,
      );
      await tester.pumpAndSettle();
      final primary = _theme().colorScheme.primary;
      expect(iconColor(), primary);
      expect(plain, isNot(primary));
      final box =
          tester
                  .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                  .decoration!
              as BoxDecoration;
      expect(box.color!.a, greaterThan(0));
    });

    testWidgets('פריט בלי קיצור (כלי מוצמד או תוסף): השם לבדו ב-tooltip', (
      tester,
    ) async {
      await pumpItem(tester, showLabel: false, tooltip: null);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer(location: const Offset(400, 400));
      // בפינת הכפתור, לא על האייקון: כל הכפתור מציג את השם.
      await gesture.moveTo(
        tester.getTopLeft(find.byType(IconButton)) + const Offset(4, 4),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('ספרייה'), findsOneWidget);
    });
  });

  group('הבלון לצד הסרגל', () {
    for (final direction in TextDirection.values) {
      testWidgets(
        'אינו מכסה אף כפתור ואינו יוצא מהחלון (${direction.name})',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(1366, 500));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            _rail(
              height: 500,
              labels: NavRailLabels.hidden,
              direction: direction,
            ),
          );
          final gesture = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          addTearDown(gesture.removePointer);
          await gesture.addPointer(location: const Offset(683, 250));
          for (final name in [..._names, 'הגדרות']) {
            final button = tester.getRect(_button(name));
            await gesture.moveTo(button.center);
            await tester.pump(const Duration(seconds: 2));
            await tester.pumpAndSettle();
            final message = find.text('$name ($_shortcut)');
            expect(message, findsOneWidget);
            final bubble = tester.getRect(
              find
                  .ancestor(of: message, matching: find.byType(DecoratedBox))
                  .first,
            );
            for (final other in [..._names, 'הגדרות']) {
              expect(
                bubble.overlaps(tester.getRect(_button(other))),
                isFalse,
                reason: 'הבלון של $name מכסה את $other',
              );
            }
            expect(bubble.center.dy, closeTo(button.center.dy, 1));
            expect(bubble.left, greaterThanOrEqualTo(0));
            expect(bubble.right, lessThanOrEqualTo(1366));
            final text = tester.renderObject<RenderParagraph>(message);
            expect(text.size.height, lessThan(30), reason: 'שורה אחת');
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    }
  });

  group('NavRailColumn — whenAllFit', () {
    bool labelsShown() => find.text('עיון').evaluate().isNotEmpty;

    Future<double> naturalHeight(WidgetTester tester, double textScale) async {
      await tester.pumpWidget(
        _rail(height: 100, labels: NavRailLabels.shown, textScale: textScale),
      );
      return tester.getSize(find.byType(NavRailItem).first).height *
          (_names.length + 1);
    }

    for (final textScale in [1.0, 2.0]) {
      testWidgets('הסף הוא הגובה שהשמות צריכים בפועל, בטקסט $textScale', (
        tester,
      ) async {
        final needed = await naturalHeight(tester, textScale);
        // הלוך ושוב סביב הסף: אותה תשובה לכל גובה, בפריים אחד.
        for (final (height, shown) in [
          (needed, true),
          (needed - 1, false),
          (needed, true),
          (needed - 1, false),
          (needed + 200, true),
        ]) {
          await tester.pumpWidget(
            _rail(
              height: height,
              labels: NavRailLabels.whenAllFit,
              textScale: textScale,
            ),
          );
          expect(labelsShown(), shown, reason: 'גובה $height מתוך $needed');
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(_item('הגדרות')).bottom,
            closeTo(tester.getRect(find.byType(NavRailColumn)).bottom, .5),
            reason: 'ההגדרות צמודות לתחתית',
          );
          final frame = tester.binding.hasScheduledFrame;
          await tester.pump();
          expect(labelsShown(), shown, reason: 'יציב גם בפריים הבא ($frame)');
        }
      });
    }

    testWidgets('הגדלת הטקסט לבדה מסתירה את השמות, והקטנה מחזירה', (
      tester,
    ) async {
      final needed = await naturalHeight(tester, 1);
      Widget rail(double scale) => _rail(
        height: needed,
        labels: NavRailLabels.whenAllFit,
        textScale: scale,
      );
      await tester.pumpWidget(rail(1));
      expect(labelsShown(), isTrue);
      await tester.pumpWidget(rail(1.3));
      expect(labelsShown(), isFalse);
      await tester.pumpWidget(rail(1));
      expect(labelsShown(), isTrue);
    });

    testWidgets('גם בלי שמות אין מקום: הסרגל גולל עד ההגדרות', (tester) async {
      await tester.pumpWidget(
        _rail(height: 200, labels: NavRailLabels.whenAllFit),
      );
      expect(tester.takeException(), isNull);
      expect(labelsShown(), isFalse);
      await tester.ensureVisible(_button('הגדרות'));
      await tester.pump();
      expect(_button('הגדרות').hitTestable(), findsOneWidget);
    });

    testWidgets('מעבר בין המצבים שומר על הפוקוס ועל הכפתור עצמו', (
      tester,
    ) async {
      final needed = await naturalHeight(tester, 1);
      await tester.pumpWidget(
        _rail(height: needed, labels: NavRailLabels.whenAllFit),
      );
      Focus.of(tester.element(_icon('חיפוש'))).requestFocus();
      await tester.pump();
      final node = FocusManager.instance.primaryFocus!;
      final element = tester.element(_button('חיפוש'));
      for (final (height, labels) in [
        (needed - 1, NavRailLabels.whenAllFit),
        (needed, NavRailLabels.whenAllFit),
        (needed, NavRailLabels.hidden),
        (needed, NavRailLabels.shown),
        (needed - 1, NavRailLabels.whenAllFit),
      ]) {
        await tester.pumpWidget(_rail(height: height, labels: labels));
        expect(node.hasPrimaryFocus, isTrue, reason: '$labels $height');
        expect(tester.element(_button('חיפוש')), same(element));
      }
    });
  });
}

Finder _item(String label) =>
    find.byWidgetPredicate((w) => w is NavRailItem && w.label == label);

Finder _button(String label) =>
    find.descendant(of: _item(label), matching: find.byType(IconButton));

Finder _icon(String label) =>
    find.descendant(of: _item(label), matching: find.byType(RtlIcon));

Widget _rail({
  required double height,
  required NavRailLabels labels,
  double textScale = 1,
  TextDirection direction = TextDirection.rtl,
}) => MaterialApp(
  theme: _theme(),
  builder: (context, child) => MediaQuery.withClampedTextScaling(
    minScaleFactor: textScale,
    maxScaleFactor: textScale,
    child: child!,
  ),
  home: Directionality(
    textDirection: direction,
    child: OverflowBox(
      alignment: AlignmentDirectional.topStart,
      minHeight: 0,
      maxHeight: height,
      child: SizedBox(
        width: NavRailItem.compactWidth,
        height: height,
        child: NavRailColumn.builder(
          labels: labels,
          builder: (context, showLabels) {
            NavRailItem item(String label) => NavRailItem(
              icon: FluentIcons.book_24_regular,
              label: label,
              tooltip: _shortcut,
              isSelected: false,
              compact: true,
              showLabel: showLabels,
              onTap: () {},
            );
            return (
              items: [for (final name in _names) item(name)],
              bottomItem: item('הגדרות'),
            );
          },
        ),
      ),
    ),
  ),
);
