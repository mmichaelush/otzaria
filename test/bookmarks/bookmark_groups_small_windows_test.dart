// סימניות מרוכזות בחלונות נמוכים: הרשימה שמתחתן נשארת בשימוש.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/bookmarks/bloc/bookmark_bloc.dart';
import 'package:otzaria/bookmarks/bloc/bookmark_state.dart';
import 'package:otzaria/bookmarks/models/bookmark.dart';
import 'package:otzaria/bookmarks/models/bookmark_group.dart';
import 'package:otzaria/bookmarks/view/bookmark_screen.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/widgets/lists/items_list_view.dart';

import '../design_system/responsive/responsive_harness.dart';
import '../support/golden_fonts.dart';
import '../test_helpers/memory_cache_provider.dart';

class _BookmarkBloc extends Cubit<BookmarkState> implements BookmarkBloc {
  _BookmarkBloc(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Bookmark _bookmark(int i) => Bookmark(
  ref: 'ספר $i, פרק א',
  book: TextBook(title: 'ספר $i'),
  index: i,
);

BookmarkState _state({int groups = 6, int bookmarks = 20}) => BookmarkState(
  bookmarks: [for (var i = 0; i < bookmarks; i++) _bookmark(i)],
  groups: [
    for (var g = 0; g < groups; g++)
      BookmarkGroup(name: 'קבוצה $g', items: [_bookmark(100 + g)]),
  ],
);

Widget _dialogOpener(BuildContext context) => Center(
  child: Builder(
    builder: (context) => TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => const BookmarksDialog(),
      ),
      child: const Text('פתח'),
    ),
  ),
);

/// במגע הבדיקה רצה כ-Android, כמו ב-[testResponsive]: מידות שטחי הלחיצה
/// שבערכת הנושא תלויות בפלטפורמה.
TargetPlatformVariant _platform(bool touch) => TargetPlatformVariant.only(
  touch ? TargetPlatform.android : goldenPlatform,
);

ResponsiveRun? _lastRun;

/// כמו [testWidgets]. כשל בגוף הבדיקה מחזיר קודם את מטפל השגיאות המקורי,
/// אחרת flutter_test נתקע במקום לדווח על הכשל.
void _test(
  String description,
  Future<void> Function(WidgetTester) body, {
  bool touch = false,
}) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } on Object {
      _lastRun?.release();
      rethrow;
    }
  }, variant: _platform(touch));
}

Future<ResponsiveRun> _openDialog(
  WidgetTester tester,
  ResponsiveViewport viewport, {
  int groups = 6,
}) async {
  final run = _lastRun = await pumpResponsive(
    tester,
    viewport,
    _dialogOpener,
    wrapApp: (app) => BlocProvider<BookmarkBloc>(
      create: (_) => _BookmarkBloc(_state(groups: groups)),
      child: app,
    ),
  );
  await tester.tap(find.text('פתח'));
  await tester.pumpAndSettle();
  return run;
}

/// רשימת הסימניות המרוכזות: הראשונה במסך, מעל [_bookmarksList].
final _groupsList = find
    .descendant(
      of: find.byType(BookmarkView),
      matching: find.byType(ListView),
    )
    .first;

/// הרשימה הנגללת של הסימניות (בלי שדה החיפוש שמעליה).
final _bookmarksList = find
    .descendant(
      of: find.byType(ItemsListView),
      matching: find.byWidgetPredicate(
        (w) => w is ScrollView && w.scrollDirection == Axis.vertical,
      ),
    )
    .first;

double _height(WidgetTester tester, Finder finder) =>
    finder.evaluate().isEmpty ? 0 : tester.getSize(finder).height;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGoldenFonts();
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  for (final (viewport, minList) in const [
    (ResponsiveViewport(1366, 500), 70.0),
    (ResponsiveViewport(1366, 500, compact: true), 80.0),
    (ResponsiveViewport(1024, 600), 110.0),
    (ResponsiveViewport(1366, 768), 200.0),
    (ResponsiveViewport(800, 360, touch: true), 28.0),
    (ResponsiveViewport(360, 800, touch: true), 250.0),
  ]) {
    _test('שש קבוצות: הרשימה נשארת בשימוש @ ${viewport.label}', (
      tester,
    ) async {
      final run = await _openDialog(tester, viewport);
      debugPrint(
        'MEASURE bookmarks ${viewport.label}: body '
        '${_height(tester, find.byType(BookmarkView))}, groups '
        '${_height(tester, _groupsList)}, list '
        '${_height(tester, _bookmarksList)}',
      );
      expect(_height(tester, _bookmarksList), greaterThanOrEqualTo(minList));
      // כל הקבוצות נגישות בגלילה בתוך המשבצת שלהן.
      await tester.scrollUntilVisible(
        find.text('קבוצה 5'),
        40,
        scrollable: find
            .descendant(of: _groupsList, matching: find.byType(Scrollable))
            .first,
      );
      await tester.ensureVisible(find.text('קבוצה 5'));
      await tester.pumpAndSettle();
      expectVisible(tester, run, find.text('קבוצה 5'), name: 'הקבוצה האחרונה');
      run
        ..release()
        ..expectClean();
    }, touch: viewport.touch);
  }

  for (final viewport in const [
    ResponsiveViewport(1920, 1080),
    ResponsiveViewport(1366, 768),
    ResponsiveViewport(1280, 720),
  ]) {
    _test('בחלון רגיל התקרה נשארת 180 @ ${viewport.label}', (tester) async {
      final run = await _openDialog(tester, viewport);
      expect(_height(tester, _groupsList), 180);
      run
        ..release()
        ..expectClean();
    });
  }

  _test('קבוצה אחת לא נחתכת גם בחלון נמוך', (tester) async {
    final run = await _openDialog(
      tester,
      const ResponsiveViewport(1366, 500),
      groups: 1,
    );
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(of: _groupsList, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    expect(position.maxScrollExtent, 0);
    run
      ..release()
      ..expectClean();
  });

  _test('החיפוש והפוקוס נשמרים כשגובה החלון משתנה', (tester) async {
    final run = await _openDialog(tester, const ResponsiveViewport(1366, 900));
    final input = find.byType(EditableText);
    await tester.enterText(input, 'ספר');
    await tester.pumpAndSettle();
    final state = tester.state<EditableTextState>(input);
    for (final height in const [500.0, 900.0]) {
      tester.view.physicalSize = Size(1366, height);
      await tester.pumpAndSettle();
      expect(tester.state<EditableTextState>(input), same(state));
      expect(state.textEditingValue.text, 'ספר');
      expect(state.widget.focusNode.hasFocus, isTrue);
    }
    run
      ..release()
      ..expectClean();
  });
}
