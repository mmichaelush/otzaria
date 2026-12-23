// צפיפות "מצומצם" במסכי הכלים: כרטיסי התוצאה, רשת שמור וזכור והוספת ספרים
// למעקב, חלוניות הזמנים והאירועים בלוח, המרת המידות, החלונית הצפה, ובחירת
// הזמנים בדיאלוג ההדפסה. לכל רכיב: ברגיל המידות הקודמות בדיוק, במצומצם יותר
// תוכן, בלי גלישה בהגדלת טקסט ובלי שטח לחיצה קטן מהתקן (DESIGN_SYSTEM §2.5.6).
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/library/bloc/library_bloc.dart';
import 'package:otzaria/library/bloc/library_event.dart';
import 'package:otzaria/library/bloc/library_state.dart';
import 'package:otzaria/library/models/library.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/theme/app_density.dart';
import 'package:otzaria/tools/acronyms_dictionary/acronyms_dictionary_screen.dart';
import 'package:otzaria/tools/acronyms_dictionary/widgets/acronym_result_card.dart';
import 'package:otzaria/tools/aramaic_dictionary/aramaic_dictionary_screen.dart';
import 'package:otzaria/tools/aramaic_dictionary/widgets/aramaic_result_card.dart';
import 'package:otzaria/tools/biographies/biographies_screen.dart';
import 'package:otzaria/tools/biographies/data/biographies_codec.dart';
import 'package:otzaria/tools/biographies/models/biographies_bundle.dart';
import 'package:otzaria/tools/biographies/repository/biographies_repository.dart';
import 'package:otzaria/tools/biographies/widgets/biography_card.dart';
import 'package:otzaria/tools/calendar/bloc/calendar_cubit.dart';
import 'package:otzaria/tools/calendar/dialogs/calendar_print_dialog.dart';
import 'package:otzaria/tools/calendar/dialogs/calendar_print_zmanim_picker.dart';
import 'package:otzaria/tools/calendar/helpers/calendar_print_options.dart';
import 'package:otzaria/tools/calendar/widgets/calendar_events_panel.dart';
import 'package:otzaria/tools/calendar/widgets/calendar_times_panel.dart';
import 'package:otzaria/tools/dictionary/repository/dictionary_lookup_repository.dart';
import 'package:otzaria/tools/measurement_converter/measurement_converter_screen.dart';
import 'package:otzaria/tools/shamor_zachor/models/book_model.dart';
import 'package:otzaria/tools/shamor_zachor/models/progress_model.dart';
import 'package:otzaria/tools/shamor_zachor/providers/shamor_zachor_data_provider.dart';
import 'package:otzaria/tools/shamor_zachor/providers/shamor_zachor_progress_provider.dart';
import 'package:otzaria/tools/shamor_zachor/widgets/add_books_to_tracking_dialog.dart';
import 'package:otzaria/tools/shamor_zachor/widgets/book_card_widget.dart';
import 'package:otzaria/tools/shamor_zachor/widgets/category_books_grid.dart';
import 'package:otzaria/widgets/controls/app_icon_button.dart';
import 'package:otzaria/widgets/layout/context_overlay_panel.dart';
import 'package:otzaria/widgets/layout/tool_result_card_shell.dart';
import 'package:otzaria/widgets/layout/tool_results_header.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../support/golden_fonts.dart';
import '../../test_helpers/memory_cache_provider.dart';
import '../../test_helpers/stub_settings_bloc.dart';
import '../../tools/biographies_codec_test.dart' show encodeBundle;
import '../../tools/calendar/support/calendar_cubit_fakes.dart';
import '../../tools/calendar/support/meal_times_fixture.dart'
    show mealTimesState;
import 'responsive_harness.dart';

/// אותם חלונות בשתי הצפיפויות: נמוך, שטוח, וטלפון במגע.
const List<ResponsiveViewport> compactToolViewports = [
  ResponsiveViewport(1024, 600, compact: true),
  ResponsiveViewport(1366, 500, compact: true),
  ResponsiveViewport(360, 800, compact: true, touch: true),
];

const List<ResponsiveViewport> _textScales = [
  ...compactToolViewports,
  ResponsiveViewport(360, 640, compact: true, touch: true, textScale: 1.3),
  ResponsiveViewport(360, 640, compact: true, touch: true, textScale: 2.0),
  ResponsiveViewport(1024, 600, compact: true, textScale: 1.3),
  ResponsiveViewport(1024, 600, compact: true, textScale: 2.0),
];

const _regular = ResponsiveViewport(1024, 600);
const _compact = ResponsiveViewport(1024, 600, compact: true);

// ─── כרטיסי תוצאה ──────────────────────────────────────────────────────────

Widget settingsApp(Widget app) => BlocProvider<SettingsBloc>(
  create: (_) => StubSettingsBloc(SettingsState.initial()),
  child: app,
);

DictionaryLookupRepository acronymRepository() => DictionaryLookupRepository(
  loadAcronyms: () async => {
    for (final letter in 'אבגדהוזחטיכלמנסעפצקרשת'.split(''))
      'ר"$letter': ['רבי $letter ראשון', 'רבינו $letter השני'],
  },
);

DictionaryLookupRepository aramaicRepository() => DictionaryLookupRepository(
  loadAramaicEntries: () async => [
    for (final a in 'אבגדהוזח'.split(''))
      for (final b in 'טיכלמנסע'.split(''))
        AramaicDictionaryEntry(aramaic: 'ד$a$b', hebrew: 'פירוש $b$a'),
  ],
);

class FakeBiographies extends BiographiesRepository {
  @override
  Future<BiographiesBundle> loadBundle() async => BiographiesCodec.decode(
    encodeBundle({
      'format': 'biographies-app',
      'version': 1,
      'built': '2026-10-23',
      'release': 'v0.3.0',
      'author': 'abaye',
      'eras': [
        {'key': 'rishonim', 'label': 'ראשונים'},
      ],
      'credits': <String, Object?>{},
      'entries': [
        for (var i = 0; i < 30; i++)
          {
            'id': 'Q$i',
            'era': 'rishonim',
            'name': 'רבי אברהם בן דוד מספר $i',
            'known_as': ['הראב"ד'],
            'born': {'hebrew': 'ד\'תתצ"ח', 'gregorian': '1138'},
            'summary': 'מגדולי הפוסקים וראש ישיבה. ' * 3,
          },
      ],
    }),
  );
}

// ─── שמור וזכור ────────────────────────────────────────────────────────────

class SzData extends ShamorZachorDataProvider {
  @override
  bool isBookTrackedById(int bookId) => true;
}

class SzProgress extends ShamorZachorProgressProvider {
  @override
  Map<String, PageProgress> getProgressForBookById(int bookId) => {};

  /// כל המחזורים התחילו: ארבע טבעות עם תווית, והמחזור הראשון הושלם.
  @override
  PageProgress getProgressForItemById(
    int bookId,
    int absoluteIndex, {
    BookDetails? bookDetails,
  }) => PageProgress(
    learn: true,
    review1: absoluteIndex.isEven,
    review2: absoluteIndex.isEven,
    review3: absoluteIndex.isEven,
  );

  @override
  double getLearnProgressPercentageById(int bookId, BookDetails details) => 1;

  @override
  String? getCompletionDateSyncById(int bookId) => null;

  @override
  bool isBookCompletedById(int bookId, BookDetails details) => true;

  @override
  bool isBookConsideredInProgressById(int bookId, BookDetails details) => true;
}

BookCategory szCategory({
  String? longTitle,
  bool nested = false,
  int count = 24,
}) {
  final books = {
    for (var i = 0; i < count; i++)
      longTitle == null ? 'מסכת $i' : '$longTitle $i': BookDetails(
        contentType: 'דף',
        id: 1000 + i,
        categoryPath: longTitle == null
            ? 'תלמוד בבלי'
            : 'הלכה, שולחן ערוך, אורח חיים',
        parts: const [BookPart(name: 'ראשי', startPage: 2, endPage: 60)],
      ),
  };
  BookCategory category(
    String name,
    Map<String, BookDetails> books, [
    List<BookCategory>? subs,
  ]) => BookCategory(
    name: name,
    contentType: 'דף',
    books: books,
    subcategories: subs,
    defaultStartPage: 2,
    isCustom: false,
    sourceFile: 'test',
  );
  return nested
      ? category('תלמוד בבלי', const {}, [category('סדר זרעים', books)])
      : category('תלמוד בבלי', books);
}

Widget szProviders(Widget app) => MultiProvider(
  providers: [
    ChangeNotifierProvider<ShamorZachorDataProvider>(create: (_) => SzData()),
    ChangeNotifierProvider<ShamorZachorProgressProvider>(
      create: (_) => SzProgress(),
    ),
  ],
  child: app,
);

Widget szGrid({String? longTitle, bool nested = false, int count = 24}) =>
    CategoryBooksGrid(
      categoryName: 'תלמוד בבלי',
      topLevelName: 'תלמוד בבלי',
      category: szCategory(longTitle: longTitle, nested: nested, count: count),
      onBookSelected: (_, _, _) {},
    );

const _longBookName =
    'שולחן ערוך אורח חיים עם הערות וביאורים מהדורה מוערת ומתוקנת';

// ─── הוספת ספרים למעקב ─────────────────────────────────────────────────────

class _MockLibraryBloc extends MockBloc<LibraryEvent, LibraryState>
    implements LibraryBloc {}

Category _category(String title, {Category? parent}) {
  final category = Category(
    title: title,
    description: '',
    shortDescription: '',
    order: 0,
    subCategories: [],
    books: [],
    parent: parent,
  );
  parent?.subCategories.add(category);
  return category;
}

/// ארבע רמות, ובתחתית 30 ספרים.
Library deepLibrary() {
  final root = _category('הלכה');
  var parent = root;
  for (var level = 1; level < 4; level++) {
    parent = _category('רמה $level', parent: parent);
  }
  for (var i = 0; i < 30; i++) {
    parent.books.add(TextBook(title: 'ספר $i', id: 100 + i, category: parent));
  }
  return Library(categories: [root]);
}

Widget libraryApp(Widget app) {
  final bloc = _MockLibraryBloc();
  whenListen(
    bloc,
    const Stream<LibraryState>.empty(),
    initialState: LibraryState(library: deepLibrary()),
  );
  return BlocProvider<LibraryBloc>.value(value: bloc, child: app);
}

Future<void> expandDeepTree(WidgetTester tester) async {
  for (final title in ['הלכה', 'רמה 1', 'רמה 2', 'רמה 3']) {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }
}

// ─── לוח השנה ──────────────────────────────────────────────────────────────

/// חלונית הזמנים ברוחב שלה בחלון: 340 לצד הלוח, או רוחב הטלפון.
Widget timesPanel(BuildContext context) => Center(
  child: SizedBox(
    width: MediaQuery.sizeOf(context).width < 840 ? 344 : 340,
    child: CalendarTimesPanel(
      state: mealTimesState(DateTime(2026, 11, 13)).copyWith(
        enabledZmanim: CalendarState.initial().enabledZmanim,
      ),
      onOpenCalendarCalculationPage: (_) async {},
    ),
  ),
);

Widget eventsPanel(BuildContext context) => Center(
  child: SizedBox(
    width: MediaQuery.sizeOf(context).width < 840 ? 344 : 340,
    child: BlocBuilder<CalendarCubit, CalendarState>(
      builder: (context, state) => CalendarEventsPanel(
        state: state,
        onCreateEvent: ({existingEvent, specificDate}) {},
      ),
    ),
  ),
);

CalendarCubit eventsCubit() {
  final cubit = CalendarCubit(
    settingsRepository: InMemoryCalendarSettingsRepository(),
    notificationService: DeniedPermissionsNotificationService(),
    googleCalendarService: FakeGoogleCalendarService(),
  );
  addTearDown(cubit.close);
  return cubit;
}

Future<void> addEvents(WidgetTester tester, CalendarCubit cubit) async {
  cubit.setEventsView(CalendarEventsView.all);
  final today = cubit.state.todayGregorianDate;
  for (var i = 0; i < 8; i++) {
    await cubit.addEvent(
      title: 'אירוע $i',
      description: 'תיאור קצר של האירוע',
      baseGregorianDate: DateTime(today.year, today.month, today.day + i),
      recurrenceType: i.isEven
          ? RecurrenceType.none
          : RecurrenceType.annualHebrew,
    );
  }
  await tester.pumpAndSettle();
}

// ─── מדידה ─────────────────────────────────────────────────────────────────

/// כמה פריטים נראים בחלון, כולל החלק הנראה של פריט חתוך.
double visibleItems(WidgetTester tester, Finder items, Rect viewport) {
  var count = 0.0;
  for (var i = 0; i < items.evaluate().length; i++) {
    final rect = tester.getRect(items.at(i));
    final visible = rect.intersect(viewport);
    if (visible.height > 0 && visible.width > 0) {
      count += visible.height / rect.height;
    }
  }
  return count;
}

/// גובה התוכן כולו של אזור הגלילה.
double contentHeight(WidgetTester tester, Finder scrollable) {
  final position = tester.state<ScrollableState>(scrollable).position;
  return position.maxScrollExtent + position.viewportDimension;
}

Finder verticalScrollableIn(Finder parent) => find
    .descendant(
      of: parent,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axis == Axis.vertical,
      ),
    )
    .first;

/// הפריט העליון שנראה ברשימה (המרכז שלו מתחת לראש אזור הגלילה), לפי הטקסט
/// הראשון שבו.
String topItem(WidgetTester tester, Finder items) {
  final viewport = tester.getRect(
    find.ancestor(of: items.first, matching: find.byType(Scrollable)).first,
  );
  final visible = [
    for (var i = 0; i < items.evaluate().length; i++)
      if (tester.getRect(items.at(i)).center.dy > viewport.top) items.at(i),
  ]..sort((a, b) => tester.getRect(a).top.compareTo(tester.getRect(b).top));
  return tester
      .widget<Text>(
        find.descendant(of: visible.first, matching: find.byType(Text)).first,
      )
      .data!;
}

/// שמות הספרים בשורה העליונה שרובה נראה ברשת.
List<String> topRowOf(WidgetTester tester, Finder cards) {
  final top = tester.getRect(find.byType(CategoryBooksGrid)).top;
  final visible = [
    for (final element in cards.evaluate())
      (
        name: (element.widget as BookCardWidget).bookName,
        rect: tester.getRect(find.byWidget(element.widget)),
      ),
  ].where((card) => card.rect.center.dy > top).toList();
  final first = visible
      .map((card) => card.rect.top)
      .reduce((a, b) => a < b ? a : b);
  return [
    for (final card in visible)
      if (card.rect.top == first) card.name,
  ];
}

EdgeInsets resolvedPadding(EdgeInsetsGeometry? padding) =>
    padding!.resolve(TextDirection.rtl);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadGoldenFonts();
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('fonts/Rubik-VariableFont_wght.ttf'));
    await roboto.load();
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Jerusalem'));
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  // הצפיפויות נבדקות במחשב; המגע נבדק בחלונות שמסומנים בו.
  void testDesktop(String name, WidgetTesterCallback body) => testWidgets(
    name,
    body,
    variant: TargetPlatformVariant.only(goldenPlatform),
  );

  /// מציג [build] בשתי הצפיפויות באותו חלון, ומחזיר את [measure] מכל אחת.
  Future<(T regular, T compact)> both<T>(
    WidgetTester tester,
    Widget Function(BuildContext) build,
    Future<T> Function() measure, {
    Widget Function(Widget)? wrapApp,
    ResponsiveViewport regular = _regular,
    ResponsiveViewport compact = _compact,
  }) async {
    final results = <T>[];
    for (final viewport in [regular, compact]) {
      final run = await pumpResponsive(
        tester,
        viewport,
        build,
        wrapApp: wrapApp,
      );
      results.add(await measure());
      run.release();
      run.expectClean();
      await tester.pumpWidget(const SizedBox.shrink());
    }
    return (results[0], results[1]);
  }

  // המעבר בין הצפיפויות באותו עץ: כמו כששינוי גודל החלון עובר את הסף.
  Future<void> switchDensity(
    WidgetTester tester,
    Widget Function(BuildContext) build, {
    Widget Function(Widget)? wrapApp,
    required bool compact,
  }) async {
    await tester.pumpWidget(
      buildResponsiveApp(
        compact ? _compact : _regular,
        build,
        wrapApp: wrapApp,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('כרטיסי תוצאה', () {
    testDesktop('ריפוד הכרטיס, הכותרת והרשימה: רגיל כשהיה, מצומצם 8', (
      tester,
    ) async {
      final (regular, compact) = await both(
        tester,
        (_) => AcronymsDictionaryScreen(repository: acronymRepository()),
        () async {
          await tester.enterText(find.byType(TextField).first, 'ר');
          await tester.pumpAndSettle();
          final card = find.byType(ToolResultCardShell).first;
          final frame = tester.getRect(
            find.descendant(of: card, matching: find.byType(InkWell)).first,
          );
          final header = tester.getRect(find.byType(ToolResultsHeader));
          final label = tester.getRect(find.textContaining('תוצאות'));
          return (
            cardTop: tester.getRect(find.text('ר"א')).top - frame.top,
            header: resolvedPadding(
              tester
                  .widget<Padding>(
                    find
                        .descendant(
                          of: find.byType(ToolResultsHeader),
                          matching: find.byType(Padding),
                        )
                        .first,
                  )
                  .padding,
            ),
            labelInset: header.right - label.right,
            listTop: frame.top - header.bottom,
          );
        },
        wrapApp: settingsApp,
      );
      expect(regular.header, const EdgeInsets.fromLTRB(16, 8, 16, 0));
      expect(regular.listTop, 16);
      expect(regular.labelInset, 16);
      expect(compact.header, const EdgeInsets.fromLTRB(8, 4, 8, 0));
      expect(compact.listTop, 8);
      expect(compact.labelInset, 8);
      expect(regular.cardTop - compact.cardTop, 4);
    });

    testDesktop('ארמית: שולי הבורר והרשימה 16 ברגיל, 8 במצומצם', (
      tester,
    ) async {
      final (regular, compact) = await both(
        tester,
        (_) => AramaicDictionaryScreen(repository: aramaicRepository()),
        () async {
          final screen = tester.getRect(find.byType(AramaicDictionaryScreen));
          final card = find.byType(AramaicResultCard).first;
          final frame = tester.getRect(
            find.descendant(of: card, matching: find.byType(InkWell)).first,
          );
          return (
            side: screen.right - frame.right,
            top: frame.top,
            height: tester.getSize(card).height,
          );
        },
        wrapApp: settingsApp,
      );
      // הרשימה ממורכזת ברוחב מרבי, ולכן נמדד ההפרש.
      expect(regular.side - compact.side, 8);
      expect(compact.top, lessThanOrEqualTo(regular.top - 16));
      expect(regular.height - compact.height, greaterThanOrEqualTo(8));
    });

    testResponsive(
      'ביוגרפיות: "הצג עוד" לפי רוחב הטקסט שבכרטיס, גם במצומצם',
      viewports: _textScales,
      wrapApp: settingsApp,
      horizontalScroll: true, // סרגל הצ'יפים של התקופות גולל אופקית בכוונה
      build: (_) => BiographiesScreen(repository: FakeBiographies()),
      verify: (tester, run) async {
        final card = find.byType(BiographyCard).first;
        final summary = tester.renderObject<RenderBox>(
          find.descendant(
            of: card,
            matching: find.textContaining('מגדולי הפוסקים'),
          ),
        );
        // הרוחב שלפיו מחושב אם התקציר נחתך הוא הרוחב שבו הוא מצויר.
        expect(
          summary.constraints.maxWidth,
          tester.getSize(card).width - 16,
        );
      },
    );

    testDesktop('מעבר צפיפות שומר חיפוש, פוקוס, גלילה וכרטיס פתוח', (
      tester,
    ) async {
      await pumpResponsive(
        tester,
        _regular,
        (_) => AcronymsDictionaryScreen(repository: acronymRepository()),
        wrapApp: settingsApp,
      ).then((run) => run.release());
      await tester.enterText(find.byType(TextField).first, 'ר');
      await tester.pumpAndSettle();
      final list = verticalScrollableIn(
        find.byType(AcronymsDictionaryScreen),
      );
      final position = tester
          .state<ScrollableState>(
            find
                .ancestor(
                  of: find.byType(AcronymResultCard).first,
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      position.jumpTo(4 * 80 + 10);
      await tester.pumpAndSettle();
      final top = topItem(tester, find.byType(AcronymResultCard));
      final state = tester.state(find.byType(AcronymsDictionaryScreen));
      await switchDensity(
        tester,
        (_) => AcronymsDictionaryScreen(repository: acronymRepository()),
        wrapApp: settingsApp,
        compact: true,
      );
      expect(list, findsOneWidget);
      expect(tester.state(find.byType(AcronymsDictionaryScreen)), same(state));
      expect(topItem(tester, find.byType(AcronymResultCard)), top);
      final field = tester.widget<EditableText>(
        find.byType(EditableText).first,
      );
      expect(field.controller.text, 'ר');
      expect(field.focusNode.hasFocus, isTrue);
    });
  });

  group('שמור וזכור', () {
    testDesktop('ברגיל כרטיס 264 ורווח 16; במצומצם נמוך יותר ויותר ספרים', (
      tester,
    ) async {
      final (regular, compact) = await both(
        tester,
        (_) => szGrid(),
        () async {
          final cards = find.byType(BookCardWidget);
          final grid = tester.getRect(find.byType(CategoryBooksGrid));
          return (
            cell: tester.getSize(cards.first).height,
            top: tester.getRect(cards.first).top - grid.top,
            gap:
                tester.getRect(cards.at(3)).top -
                tester.getRect(cards.first).bottom,
            count: visibleItems(tester, cards, grid),
          );
        },
        wrapApp: szProviders,
      );
      expect(regular.cell, 264);
      expect(regular.top, 16);
      expect(regular.gap, 16);
      expect(compact.cell, lessThan(regular.cell - 40));
      expect(compact.top, 8);
      expect(compact.gap, 8);
      expect(compact.count, greaterThan(regular.count * 1.2));
    });

    testResponsive(
      'כרטיס מלא (שם ארוך, הושלם, ארבעה מחזורים) נכנס בלי גלילה פנימית',
      viewports: _textScales,
      wrapApp: szProviders,
      build: (_) => szGrid(longTitle: _longBookName),
      verify: (tester, run) async {
        final card = find.byType(BookCardWidget).first;
        final inner = tester
            .state<ScrollableState>(
              find.descendant(of: card, matching: find.byType(Scrollable)),
            )
            .position;
        if (inner.maxScrollExtent > 0) {
          run.add(
            ResponsiveIssue('overflow', 'חסר ${inner.maxScrollExtent}'),
          );
        }
        expectTapTarget(
          tester,
          run,
          find.descendant(of: card, matching: find.byTooltip('הסר ספר')),
          name: 'הסר ספר',
          minSize: 40,
        );
      },
    );

    testDesktop('תת-קטגוריה פתוחה נשארת פתוחה במעבר צפיפות', (tester) async {
      await pumpResponsive(
        tester,
        _regular,
        (_) => szGrid(nested: true),
        wrapApp: szProviders,
      ).then((run) => run.release());
      await tester.tap(find.text('סדר זרעים'));
      await tester.pumpAndSettle();
      expect(find.byType(BookCardWidget), findsWidgets);
      final before = tester.getRect(find.text('סדר זרעים'));
      await switchDensity(
        tester,
        (_) => szGrid(nested: true),
        wrapApp: szProviders,
        compact: true,
      );
      expect(find.byType(BookCardWidget), findsWidgets);
      expect(tester.getRect(find.text('סדר זרעים')).top, lessThan(before.top));
    });
  });

  group('שמור וזכור: המקום במעבר צפיפות', () {
    for (final nested in [false, true]) {
      testDesktop(
        nested ? 'בתת-קטגוריה פתוחה' : 'ברשת אחת',
        (tester) async {
          await pumpResponsive(
            tester,
            _regular,
            (_) => szGrid(nested: nested, count: 60),
            wrapApp: szProviders,
          ).then((run) => run.release());
          if (nested) {
            await tester.tap(find.text('סדר זרעים'));
            await tester.pumpAndSettle();
          }
          final cards = find.byType(BookCardWidget);
          final position = tester
              .state<ScrollableState>(
                find
                    .ancestor(
                      of: cards.first,
                      matching: find.byWidgetPredicate(
                        (w) =>
                            w is Scrollable &&
                            w.physics is! NeverScrollableScrollPhysics,
                      ),
                    )
                    .last,
              )
              .position;
          position.jumpTo(12 * 280);
          await tester.pumpAndSettle();
          final offset = position.pixels;
          final top = topRowOf(tester, cards);
          for (final compact in [true, false]) {
            await switchDensity(
              tester,
              (_) => szGrid(nested: nested, count: 60),
              wrapApp: szProviders,
              compact: compact,
            );
            expect(topRowOf(tester, cards), top, reason: 'compact $compact');
          }
          expect(position.pixels, closeTo(offset, 1));
        },
      );
    }
  });

  group('הוספת ספרים למעקב', () {
    Widget dialog(BuildContext _) =>
        AddBooksToTrackingDialog(dataProvider: ShamorZachorDataProvider());

    testDesktop('הזחה: 24 לרמה ברגיל, 12 במצומצם', (tester) async {
      final (regular, compact) = await both(
        tester,
        dialog,
        () async {
          await expandDeepTree(tester);
          double end(String text) => tester.getRect(find.text(text)).right;
          return (
            category: end('רמה 1') - end('רמה 2'),
            book: end('הלכה') - end('ספר 0'),
          );
        },
        wrapApp: libraryApp,
      );
      expect(regular.category, 24);
      expect(compact.category, 12);
      expect(compact.book, lessThan(regular.book - 40));
    });

    for (final viewport in [
      ..._textScales,
      const ResponsiveViewport(1366, 768, compact: true),
    ]) {
      testWidgets(
        'שורות העץ בשטח לחיצה תקני, והספר העמוק נבחר @ ${viewport.label}',
        (tester) async {
          final run = await pumpResponsive(
            tester,
            viewport,
            dialog,
            wrapApp: libraryApp,
          );
          await expandDeepTree(tester);
          final min = viewport.touch ? 48.0 : 40.0;
          for (final title in ['הלכה', 'רמה 3']) {
            expectTapTarget(
              tester,
              run,
              find.ancestor(
                of: find.text(title),
                matching: find.byType(InkWell),
              ),
              name: title,
              minSize: min,
            );
          }
          final book = find.widgetWithText(CheckboxListTile, 'ספר 0');
          await expectReachable(tester, run, book, name: 'ספר 0');
          expectTapTarget(tester, run, book, name: 'ספר', minSize: min);
          await tester.tap(book);
          await tester.pumpAndSettle();
          expect(find.text('הוסף (1)'), findsOneWidget);
          run.release();
          run.expectClean();
        },
        variant: TargetPlatformVariant.only(
          viewport.touch ? TargetPlatform.android : goldenPlatform,
        ),
      );
    }
  });

  group('לוח השנה: חלוניות', () {
    testDesktop('זמנים: ברגיל 12 ו-8, במצומצם 8 ו-4, והתוכן מתקצר', (
      tester,
    ) async {
      final (regular, compact) = await both(tester, timesPanel, () async {
        final panel = find.byType(CalendarTimesPanel);
        final city = tester.getRect(find.byTooltip('זמנים נוספים'));
        return (
          top: city.top - tester.getRect(panel).top,
          height: contentHeight(tester, verticalScrollableIn(panel)),
        );
      });
      expect(regular.top - compact.top, 4);
      expect(compact.height, lessThan(regular.height * 0.93));
    });

    testResponsive(
      'זמנים: כל התוכן נגיש',
      viewports: _textScales,
      build: timesPanel,
      verify: (tester, run) async {
        final bell = find.byTooltip('הפעל התראה לזמן זה');
        await expectReachable(tester, run, bell.last, name: 'הפעמון האחרון');
        await expectReachable(
          tester,
          run,
          find.textContaining('דף היומי'),
          name: 'דף היומי',
        );
      },
    );

    testDesktop('אירועים: כרטיס נמוך יותר במצומצם, הפעולות בגודלן', (
      tester,
    ) async {
      final sizes = <bool, ({double card, double first, Size edit})>{};
      for (final viewport in [_regular, _compact]) {
        final cubit = eventsCubit();
        final run = await pumpResponsive(
          tester,
          viewport,
          eventsPanel,
          wrapApp: (app) => BlocProvider.value(value: cubit, child: app),
        );
        await addEvents(tester, cubit);
        final edit = find.byTooltip('ערוך אירוע');
        final titles = [
          for (final i in [0, 1]) tester.getRect(find.text('אירוע $i')).top,
        ];
        sizes[viewport.compact] = (
          card: titles[1] - titles[0],
          first:
              titles[0] - tester.getRect(find.byType(CalendarEventsPanel)).top,
          edit: tester.getSize(edit.first),
        );
        run.release();
        run.expectClean();
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(sizes[true]!.card, lessThanOrEqualTo(sizes[false]!.card - 16));
      expect(sizes[true]!.first, lessThanOrEqualTo(sizes[false]!.first - 12));
      expect(sizes[true]!.edit, sizes[false]!.edit);
    });

    for (final viewport in _textScales) {
      testWidgets(
        'אירועים: עריכה ומחיקה נגישות בלי גלישה @ ${viewport.label}',
        (tester) async {
          final cubit = eventsCubit();
          final run = await pumpResponsive(
            tester,
            viewport,
            eventsPanel,
            wrapApp: (app) => BlocProvider.value(value: cubit, child: app),
          );
          await addEvents(tester, cubit);
          for (final tooltip in ['ערוך אירוע', 'מחק אירוע']) {
            await expectReachable(
              tester,
              run,
              find.byTooltip(tooltip).last,
              name: tooltip,
            );
          }
          run.release();
          run.expectClean();
        },
        variant: TargetPlatformVariant.only(
          viewport.touch ? TargetPlatform.android : goldenPlatform,
        ),
      );
    }
  });

  group('המרת מידות', () {
    testDesktop('ברגיל 16 סביב ובין הכרטיסים, במצומצם 8', (tester) async {
      final (regular, compact) = await both(
        tester,
        (_) => const MeasurementConverterScreen(),
        () async {
          final field = tester.getRect(find.text('ערך להמרה'));
          final from = tester.getRect(find.text('המר מ:'));
          return (
            bottom:
                tester.getRect(find.byType(ChoiceChip).last).bottom - field.top,
            units: from.top - field.top,
          );
        },
        wrapApp: settingsApp,
      );
      expect(compact.units, lessThanOrEqualTo(regular.units - 32));
      expect(compact.bottom, lessThanOrEqualTo(regular.bottom - 64));
    });

    testResponsive(
      'כל היחידות נגישות, והערך שהוקלד נשאר',
      viewports: _textScales,
      wrapApp: settingsApp,
      build: (_) => const MeasurementConverterScreen(),
      act: (tester, run) async {
        await tester.enterText(find.byType(EditableText).first, '12');
        await tester.pumpAndSettle();
      },
      verify: (tester, run) async {
        await expectReachable(
          tester,
          run,
          find.byType(ChoiceChip).last,
          name: 'היחידה האחרונה',
        );
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText).first)
              .controller
              .text,
          '12',
        );
      },
    );
  });

  group('חלונית צפה', () {
    Widget panel({EdgeInsetsGeometry? padding, String? title = 'הגדרות'}) =>
        Stack(
          children: [
            const SizedBox.expand(),
            padding == null
                ? ContextOverlayPanel(
                    isOpen: true,
                    onClose: () {},
                    title: title,
                    scrollable: true,
                    child: const SizedBox(height: 40, child: Text('תוכן')),
                  )
                : ContextOverlayPanel(
                    isOpen: true,
                    onClose: () {},
                    contentPadding: padding,
                    child: const Text('תוכן'),
                  ),
          ],
        );
    Finder surface() => find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'FloatingPanel',
    );

    testDesktop('ריפוד 16 וכותרת 28 ברגיל, 8 וכותרת סולם במצומצם', (
      tester,
    ) async {
      final (regular, compact) = await both(tester, (_) => panel(), () async {
        final box = tester.getRect(surface());
        final close = tester.getRect(find.byType(AppIconButton));
        final title = tester.widget<Text>(find.text('הגדרות')).style!;
        final content = tester.getRect(find.text('תוכן'));
        return (
          top: close.top - box.top,
          contentTop: content.top - box.top,
          // כפתור הסגירה בסוף השורה: שמאל ב-RTL.
          side: close.left - box.left,
          font: title.fontSize,
          weight: title.fontWeight,
        );
      });
      expect(regular.top, 16);
      expect(regular.side, 16);
      expect(regular.font, 28);
      expect(regular.contentTop, 16 + 36 + 8);
      expect(compact.top, 8);
      expect(compact.side, 8);
      expect(compact.contentTop, 8 + 32 + 4);
      expect(compact.font, lessThan(28));
      expect(compact.weight, regular.weight);
    });

    testDesktop('ריפוד מפורש של הקורא לא משתנה בצפיפות', (tester) async {
      for (final padding in [
        EdgeInsets.zero,
        const EdgeInsets.all(16),
      ]) {
        final (regular, compact) = await both(
          tester,
          (_) => panel(padding: padding),
          () async =>
              tester.getRect(find.text('תוכן')).top -
              tester.getRect(surface()).top,
        );
        expect(regular, padding.top);
        expect(compact, padding.top);
      }
    });

    testResponsive(
      'כותרת ארוכה לא עולה על כפתור הסגירה',
      viewports: _textScales,
      build: (_) => panel(title: 'הגדרות תצוגת הספרים'),
      verify: (tester, run) async {
        final title = tester.getRect(find.text('הגדרות תצוגת הספרים'));
        final close = tester.getRect(find.byType(AppIconButton));
        expect(title.overlaps(close), isFalse);
        expectVisible(
          tester,
          run,
          find.byType(AppIconButton),
          name: 'סגור',
        );
      },
    );
  });

  group('בחירת זמנים להדפסה', () {
    tearDown(() => CalendarPrintZmanimStore.save(null));

    Widget dialog(BuildContext _) =>
        const CalendarPrintDialog(calendarView: CalendarView.week);

    Future<({Rect list, Rect body})> open(WidgetTester tester) async {
      await CalendarPrintZmanimStore.save({'sunrise', 'sunset'});
      await tester.pumpAndSettle();
      final picker = find.byType(CalendarPrintZmanimPicker);
      final list = verticalScrollableIn(picker);
      final body = find
          .ancestor(of: picker, matching: find.byType(Scrollable))
          .first;
      await tester.ensureVisible(find.textContaining('נבחרו'));
      await tester.pumpAndSettle();
      return (list: tester.getRect(list), body: tester.getRect(body));
    }

    testDesktop('בחלון רגיל הרשימה 240 כמו קודם', (tester) async {
      await CalendarPrintZmanimStore.save({'sunrise', 'sunset'});
      for (final viewport in const [
        ResponsiveViewport(1366, 768),
        ResponsiveViewport(1024, 600),
        ResponsiveViewport(1366, 768, compact: true),
      ]) {
        final run = await pumpResponsive(tester, viewport, dialog);
        final (:list, body: _) = await open(tester);
        expect(list.height, closeTo(240, 2.1), reason: viewport.label);
        run.release();
        run.expectClean();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    for (final viewport in const [
      ResponsiveViewport(1366, 500),
      ResponsiveViewport(1366, 500, compact: true),
      ResponsiveViewport(800, 400),
      ResponsiveViewport(740, 360, touch: true),
      ResponsiveViewport(740, 360, touch: true, compact: true),
      ResponsiveViewport(740, 360, touch: true, textScale: 1.3),
      ResponsiveViewport(1366, 500, textScale: 2.0),
    ]) {
      testWidgets(
        'חלון נמוך: ליד הרשימה נשאר מקום לגלול את הדיאלוג @ ${viewport.label}',
        (tester) async {
          await CalendarPrintZmanimStore.save({'sunrise', 'sunset'});
          final run = await pumpResponsive(tester, viewport, dialog);
          final (:list, :body) = await open(tester);
          run.release();
          expect(
            body.height - list.height,
            greaterThanOrEqualTo(48),
            reason: 'הרשימה ${list.height} מתוך ${body.height}',
          );
          expect(list.height, greaterThanOrEqualTo(80));
          run.expectClean();
        },
        variant: TargetPlatformVariant.only(
          viewport.touch ? TargetPlatform.android : goldenPlatform,
        ),
      );
    }
  });

  test('הצפיפות שבבדיקה היא של ערכת הנושא', () {
    expect(AppDensity.compact.panelPadding, 8);
    expect(AppDensity.regular.panelPadding, 16);
  });
}
