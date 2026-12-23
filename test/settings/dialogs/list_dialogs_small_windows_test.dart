// דיאלוגי הרשימה (רשימת הספרים, בחירת ספרים להסתרה) בחלון נמוך: הבורר והחיפוש
// בשורה אחת, והגובה שנחסך עובר לרשימה. בחלון גבוה או צר — כמו קודם.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/library/hidden/hidden_library_selection.dart';
import 'package:otzaria/library/models/library.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/settings/dialogs/books_list_dialog.dart';
import 'package:otzaria/settings/dialogs/hidden_books_picker_dialog.dart';
import 'package:otzaria/widgets/controls/segmented_control.dart';
import 'package:otzaria/widgets/text/otzaria_search_field.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';

Library _library() {
  final library = Library(categories: []);
  final category = Category(
    title: 'הלכה',
    description: '',
    shortDescription: '',
    order: 0,
    subCategories: [],
    books: [],
    parent: library,
  );
  for (var i = 0; i < 40; i++) {
    category.books.add(TextBook(title: 'ספר מספר $i', category: category));
  }
  library.subCategories.add(category);
  return library;
}

typedef _Open = void Function(BuildContext context);

final Map<String, _Open> _dialogs = {
  'רשימת הספרים': (context) => showBooksListDialog(
    context: context,
    books: _library().getAllBooks(),
  ),
  'בחירת ספרים להסתרה': (context) => showHiddenBooksPickerDialog(
    context: context,
    library: _library(),
    hidden: HiddenLibrarySelection(
      bookKeys: const {},
      categoryPaths: const {},
    ),
  ),
};

Finder get _chooser => find.byType(AppSegmentedControl<bool>);
Finder get _search => find.byType(OtzariaSearchField);
Finder get _list => find.byType(ListView);

Future<ResponsiveRun> _pump(
  WidgetTester tester,
  ResponsiveViewport viewport,
  _Open open,
) async {
  final run = await pumpResponsive(
    tester,
    viewport,
    (context) => TextButton(
      onPressed: () => open(context),
      child: const Text('open'),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  run.release();
  return run;
}

bool _oneRow(WidgetTester tester) =>
    (tester.getCenter(_chooser).dy - tester.getCenter(_search).dy).abs() < 1;

double _rows(WidgetTester tester) =>
    tester.getSize(_list).height /
    tester.getSize(find.byType(ListTile).first).height;

TargetPlatformVariant _platform({required bool touch}) =>
    TargetPlatformVariant.only(touch ? TargetPlatform.android : goldenPlatform);

void main() {
  setUpAll(loadGoldenFonts);

  for (final MapEntry(key: name, value: open) in _dialogs.entries) {
    group(name, () {
      for (final (viewport, oneRow, minRows) in const [
        (ResponsiveViewport(1366, 500, compact: true), true, 3.0),
        (ResponsiveViewport(1366, 500), true, 2.5),
        (ResponsiveViewport(1024, 600, compact: true), true, 4.5),
        (ResponsiveViewport(1024, 600), true, 3.5),
        (ResponsiveViewport(800, 600, compact: true), true, 4.5),
        (ResponsiveViewport(640, 360, compact: true, touch: true), true, 0.5),
        // הטקסט המוגדל לא נכנס בשורה אחת: זה מעל זה.
        (ResponsiveViewport(800, 600, textScale: 2), false, 0.0),
        (ResponsiveViewport(800, 600, textScale: 1.3), true, 2.0),
        // גבוה מספיק, או צר מדי: כמו קודם.
        (ResponsiveViewport(1366, 768), false, 5.0),
        (ResponsiveViewport(1366, 768, compact: true), false, 5.0),
        (ResponsiveViewport(360, 800, touch: true), false, 4.0),
        (ResponsiveViewport(360, 800, compact: true, touch: true), false, 4.0),
      ]) {
        testWidgets(
          '$viewport: ${oneRow ? 'שורה אחת' : 'זה מעל זה'}',
          (tester) async {
            final run = await _pump(tester, viewport, open);
            debugPrint(
              'MEASURE $name | $viewport | oneRow ${_oneRow(tester)} | '
              'list ${tester.getSize(_list).height} | '
              'rows ${_rows(tester).toStringAsFixed(1)} | '
              'chooser ${tester.getRect(_chooser)} | '
              'search ${tester.getRect(_search)} | '
              'listRect ${tester.getRect(_list)}',
            );
            expect(_oneRow(tester), oneRow);
            expect(_rows(tester), greaterThanOrEqualTo(minRows));
            expectVisible(tester, run, _chooser, name: 'בורר');
            expectVisible(tester, run, _search, name: 'חיפוש');
            expectVisible(
              tester,
              run,
              find.text(name == 'רשימת הספרים' ? 'סגור' : 'שמור'),
              name: 'כפתור',
            );
            expectNoClippedText(tester, run, within: _chooser);
            run.release();
            run.expectClean();
          },
          variant: _platform(touch: viewport.touch),
        );
      }

      testWidgets('רגיל ב-1366×768: אותן מידות כמו לפני השינוי', (
        tester,
      ) async {
        final run = await _pump(
          tester,
          const ResponsiveViewport(1366, 768),
          open,
        );
        run.release();
        final chooser = tester.getRect(_chooser);
        final search = tester.getRect(_search);
        expect(chooser.width, 672);
        expect(search.width, 672);
        expect(search.top - chooser.bottom, 16);
      }, variant: _platform(touch: false));

      testWidgets('החלון נעשה נמוך: הטקסט, הפוקוס והגלילה נשמרים', (
        tester,
      ) async {
        final run = await _pump(
          tester,
          const ResponsiveViewport(1024, 768),
          open,
        );
        await tester.enterText(find.byType(EditableText), 'ספר');
        await tester.pumpAndSettle();
        // jumpTo ולא גרירה: לחיצה מחוץ לשדה לוקחת ממנו את הפוקוס.
        final position = Scrollable.of(
          tester.element(find.byType(ListTile).last),
        ).position..jumpTo(200);
        await tester.pump();
        final field = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        expect(field.widget.focusNode.hasFocus, isTrue);

        tester.view.physicalSize = const Size(1024, 560);
        await tester.pumpAndSettle();
        expect(_oneRow(tester), isTrue);
        expect(
          tester.state<EditableTextState>(find.byType(EditableText)),
          same(field),
        );
        expect(field.widget.controller.text, 'ספר');
        expect(field.widget.focusNode.hasFocus, isTrue);
        expect(position.pixels, 200);
        run.release();
        run.expectClean();
      }, variant: _platform(touch: false));
    });
  }

  testWidgets('קטגוריות: ההסבר מתחת לשורה, ברוחב מלא', (tester) async {
    final run = await _pump(
      tester,
      const ResponsiveViewport(1366, 500, compact: true),
      _dialogs['בחירת ספרים להסתרה']!,
    );
    await tester.tap(find.text('קטגוריות'));
    await tester.pumpAndSettle();
    final note = tester.getRect(find.textContaining('הסתרת קטגוריה כוללת'));
    expect(_oneRow(tester), isTrue);
    expect(note.top, greaterThanOrEqualTo(tester.getRect(_chooser).bottom));
    expect(note.height, lessThan(30));
    run.release();
    run.expectClean();
  }, variant: _platform(touch: false));
}
