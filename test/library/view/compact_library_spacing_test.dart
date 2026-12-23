import 'package:bloc_test/bloc_test.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/core/focus_repository.dart';
import 'package:otzaria/library/bloc/library_bloc.dart';
import 'package:otzaria/library/bloc/library_event.dart';
import 'package:otzaria/library/bloc/library_state.dart';
import 'package:otzaria/library/models/library.dart';
import 'package:otzaria/library/models/library_navigation_history.dart';
import 'package:otzaria/library/models/shelf_order.dart';
import 'package:otzaria/library/view/category_preview_panel.dart';
import 'package:otzaria/library/view/library_browser.dart';
import 'package:otzaria/library/view/library_daf_yomi.dart';
import 'package:otzaria/library_update/bloc/library_update_bloc.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/navigation/bloc/navigation_bloc.dart';
import 'package:otzaria/navigation/bloc/navigation_event.dart';
import 'package:otzaria/navigation/bloc/navigation_state.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/settings/services/custom_folders/bloc/custom_folders_bloc.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/tools/calendar/bloc/calendar_cubit.dart';
import 'package:otzaria/widgets/controls/action_buttons.dart';
import 'package:otzaria/widgets/controls/bar_button.dart';
import 'package:otzaria/widgets/lists/filter_chips_widget.dart';
import 'package:otzaria/widgets/lists/nav_tree_tile.dart';
import 'package:otzaria/widgets/navigation/app_top_bar.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/memory_cache_provider.dart';

/// ריווחי הספרייה לפי הצפיפות: ברגיל בדיוק כמו תמיד, ובמצומצם צפופים יותר,
/// בלי להקטין שטחי לחיצה במגע.
class _MockLibraryBloc extends MockBloc<LibraryEvent, LibraryState>
    implements LibraryBloc {
  @override
  final navigationHistory = LibraryNavigationHistory();

  final events = <LibraryEvent>[];

  @override
  void add(LibraryEvent event) => events.add(event);
}

class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class _MockNavigationBloc extends MockBloc<NavigationEvent, NavigationState>
    implements NavigationBloc {}

class _MockLibraryUpdateBloc
    extends MockBloc<LibraryUpdateEvent, LibraryUpdateState>
    implements LibraryUpdateBloc {}

class _StubCalendarCubit extends Cubit<CalendarState> implements CalendarCubit {
  _StubCalendarCubit(super.initialState);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ThemeData _theme({required bool compact, required bool touch}) =>
    AppThemeData.light(
      AppThemeData.createColorScheme(
        AppSeedColors.defaultLight,
        Brightness.light,
      ),
      compactMenuMode: compact,
    ).copyWith(
      materialTapTargetSize: touch
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
    );

Widget _app(
  ValueNotifier<bool> density,
  Widget home, {
  bool touch = false,
  double textScale = 1,
}) => ValueListenableBuilder<bool>(
  valueListenable: density,
  builder: (context, compact, _) => MaterialApp(
    themeAnimationDuration: Duration.zero,
    theme: _theme(compact: compact, touch: touch),
    locale: const Locale('he', 'IL'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: home,
  ),
);

Future<({_MockLibraryBloc library, ValueNotifier<bool> density})> _pumpBrowser(
  WidgetTester tester, {
  required bool compact,
  bool touch = false,
  double width = 800,
  double textScale = 1,
  LibraryState? state,
}) async {
  final empty = Library(categories: []);
  final libraryBloc = _MockLibraryBloc();
  final settingsBloc = _MockSettingsBloc();
  final navigationBloc = _MockNavigationBloc();
  final updateBloc = _MockLibraryUpdateBloc();
  final calendar = _StubCalendarCubit(
    CalendarState.initial().copyWith(
      todayGregorianDate: DateTime(2026, 12, 23),
    ),
  );
  final density = ValueNotifier(compact);
  whenListen(
    libraryBloc,
    const Stream<LibraryState>.empty(),
    initialState: state ?? LibraryState(library: empty, currentCategory: empty),
  );
  whenListen(
    settingsBloc,
    const Stream<SettingsState>.empty(),
    initialState: SettingsState.initial().copyWith(libraryShowPreview: false),
  );
  whenListen(
    navigationBloc,
    const Stream<NavigationState>.empty(),
    initialState: const NavigationState(currentScreen: Screen.library),
  );
  whenListen(
    updateBloc,
    const Stream<LibraryUpdateState>.empty(),
    initialState: const LibraryUpdateState(),
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.reset();
    density.dispose();
    await libraryBloc.close();
    await settingsBloc.close();
    await navigationBloc.close();
    await updateBloc.close();
    await calendar.close();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<FocusRepository>.value(value: FocusRepository()),
        BlocProvider<LibraryBloc>.value(value: libraryBloc),
        BlocProvider<SettingsBloc>.value(value: settingsBloc),
        BlocProvider<NavigationBloc>.value(value: navigationBloc),
        BlocProvider<LibraryUpdateBloc>.value(value: updateBloc),
        BlocProvider<CalendarCubit>.value(value: calendar),
        BlocProvider<CustomFoldersBloc>(
          create: (_) => CustomFoldersBloc(addLibraryEvent: (_) {}),
        ),
      ],
      child: _app(
        density,
        const LibraryBrowser(),
        touch: touch,
        textScale: textScale,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return (library: libraryBloc, density: density);
}

LibraryState _results() {
  final library = Library(categories: []);
  return LibraryState(
    library: library,
    currentCategory: library,
    searchResults: [
      TextBook(
        title: 'ספר',
        topics:
            'תנך, מדרש, משנה, תוספתא, תלמוד בבלי, תלמוד ירושלמי, הלכה, שות, '
            'קבלה, חסידות, ספרי מוסר, גאונים, ראשונים, אחרונים, מחברי זמננו',
      ),
    ],
    searchQuery: 'ספר',
  );
}

Category _category(String title, {String description = ''}) => Category(
  title: title,
  description: description,
  shortDescription: '',
  order: 0,
  subCategories: [],
  books: [],
  parent: null,
);

void main() {
  setUpAll(() async {
    await Settings.init(cacheProvider: MemoryCacheProvider());
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('fonts/Rubik-VariableFont_wght.ttf'))).load();
  });

  group('הדף היומי בסרגל', () {
    final buttons = find.descendant(
      of: find.byType(LibraryDafYomi),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    );
    double barHeight(WidgetTester tester) =>
        tester.getSize(find.byType(AppTopBar)).height;

    testWidgets('שורה שנייה: 40 ועוד 6 מכל צד ברגיל, 36 ועוד 2 במצומצם', (
      tester,
    ) async {
      final harness = await _pumpBrowser(tester, compact: false);
      final pad = find
          .ancestor(
            of: find.byType(LibraryDafYomi),
            matching: find.byType(Padding),
          )
          .first;
      final regularBar = barHeight(tester);
      expect(tester.getSize(buttons.first).height, 40);
      expect(tester.getSize(pad).height, 52);

      harness.density.value = true;
      await tester.pumpAndSettle();
      debugPrint(
        'DAF row 52->${tester.getSize(pad).height} '
        'bar $regularBar->${barHeight(tester)}',
      );
      expect(tester.getSize(buttons.first).height, 36);
      expect(tester.getSize(pad).height, 40);
      expect(tester.takeException(), isNull);
    });

    testWidgets('במגע הכפתורים לא קטנים במצומצם', (tester) async {
      final harness = await _pumpBrowser(tester, compact: false, touch: true);
      final regular = tester.getSize(buttons.first);
      harness.density.value = true;
      await tester.pumpAndSettle();
      expect(tester.getSize(buttons.first), regular);
    });

    for (final width in const [360.0, 819.0, 820.0, 1200.0]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets('מצומצם ברוחב $width וטקסט $textScale: שני הכפתורים '
            'נגישים בלי גלישה', (tester) async {
          await _pumpBrowser(
            tester,
            compact: true,
            width: width,
            textScale: textScale,
          );
          expect(buttons, findsNWidgets(2));
          for (var i = 0; i < 2; i++) {
            final rect = tester.getRect(buttons.at(i));
            expect(buttons.at(i).hitTestable(), findsOneWidget);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(width));
          }
          expect(
            tester
                .widgetList<BarButton>(
                  find.descendant(
                    of: find.byType(LibraryDafYomi),
                    matching: find.byType(BarButton),
                  ),
                )
                .every((button) => button.compact),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('צ\'יפי הסינון', () {
    final selector = find.byType(FilterChipsSelector<String>);
    final chips = find.descendant(of: selector, matching: find.byType(Chip));
    final targets = find.descendant(
      of: selector,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is InkWell && widget.customBorder == AppTokens.roundedShape,
      ),
    );

    testWidgets('בדסקטופ: כל שורת צ\'יפים נמוכה ב-4 במצומצם', (tester) async {
      final harness = await _pumpBrowser(
        tester,
        compact: false,
        state: _results(),
      );
      expect(chips, findsAtLeastNWidgets(12));
      final regular = tester.getSize(selector).height;
      final regularTarget = tester.getSize(targets.first).height;
      final font = DefaultTextStyle.of(
        tester.element(find.text('הלכה').first),
      ).style.fontSize;

      harness.density.value = true;
      await tester.pumpAndSettle();
      debugPrint(
        'CHIPS 800 $regular->${tester.getSize(selector).height} target '
        '$regularTarget->${tester.getSize(targets.first).height}',
      );
      expect(tester.getSize(targets.first).height, regularTarget - 4);
      // שתי שורות (8) וריפוד הקבוצה (4).
      expect(tester.getSize(selector).height, regular - 12);
      expect(
        DefaultTextStyle.of(
          tester.element(find.text('הלכה').first),
        ).style.fontSize,
        font,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('במגע הצ\'יפ לא קטן', (tester) async {
      final harness = await _pumpBrowser(
        tester,
        compact: false,
        touch: true,
        state: _results(),
      );
      final regular = tester.getSize(targets.first);
      expect(regular.height, greaterThanOrEqualTo(48));
      harness.density.value = true;
      await tester.pumpAndSettle();
      expect(tester.getSize(targets.first), regular);
    });

    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('מצומצם בטקסט $textScale: התווית בתוך הצ\'יפ, והמקלדת '
          'מסננת', (tester) async {
        final harness = await _pumpBrowser(
          tester,
          compact: true,
          textScale: textScale,
          state: _results(),
        );
        final chip = chips.first;
        final label = find.descendant(of: chip, matching: find.byType(Text));
        final chipRect = tester.getRect(chip);
        final labelRect = tester.getRect(label);
        expect(labelRect.top, greaterThanOrEqualTo(chipRect.top));
        expect(labelRect.bottom, lessThanOrEqualTo(chipRect.bottom));

        Focus.of(tester.element(chip)).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(harness.library.events.whereType<SelectTopics>(), hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('כותרת התצוגה המקדימה של תיקייה', () {
    Future<ValueNotifier<bool>> pumpPanel(
      WidgetTester tester, {
      required bool compact,
      double width = 400,
      double textScale = 1,
    }) async {
      final density = ValueNotifier(compact);
      addTearDown(density.dispose);
      await tester.pumpWidget(
        _app(
          density,
          Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: SizedBox(
                width: width,
                height: 500,
                child: CategoryPreviewPanel(
                  category: _category('רש״י', description: 'פירוש על התורה'),
                  parentPath: 'תנ״ך, ראשונים',
                  content: ShelfOrder(
                    leadingBooks: const [],
                    subCategories: [_category('תורה')],
                    trailingBooks: [
                      for (var i = 0; i < 30; i++) TextBook(title: 'ספר $i'),
                    ],
                  ),
                  onOpen: () {},
                  onOpenSubCategory: (_) {},
                ),
              ),
            ),
          ),
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
      return density;
    }

    Finder badge() => find
        .ancestor(
          of: find.byIcon(FluentIcons.folder_24_regular).first,
          matching: find.byType(Container),
        )
        .first;
    double listTop(WidgetTester tester) =>
        tester.getRect(find.byType(NavTreeTile).first).top;
    final open = find.byType(ActionButton);

    testWidgets('ברגיל ריפוד 20 ותג 44; במצומצם 8 ותג 32, והרשימה עולה', (
      tester,
    ) async {
      final density = await pumpPanel(tester, compact: false);
      final regularTop = listTop(tester);
      final regularOpen = tester.getSize(open);
      // המרחק מקצה כרטיס השורות: השוליים עצמם נקבעים בעץ, ולא בכותרת.
      double badgeInset() =>
          tester
              .getRect(
                find
                    .descendant(
                      of: find.byType(NavTreeTile).first,
                      matching: find.byType(InkWell),
                    )
                    .first,
              )
              .right -
          tester.getRect(badge()).right;
      final regularInset = badgeInset();
      expect(tester.getSize(badge()), const Size.square(44));

      density.value = true;
      await tester.pumpAndSettle();
      debugPrint('CATEGORY list top $regularTop->${listTop(tester)}');
      expect(tester.getSize(badge()), const Size.square(32));
      // היישור לכרטיס השורות לא השתנה, וגם לא כפתור הפתיחה.
      expect(badgeInset(), regularInset);
      expect(tester.getSize(open), regularOpen);
      expect(listTop(tester), lessThanOrEqualTo(regularTop - 32));
    });

    for (final textScale in const [1.0, 1.3, 2.0]) {
      testWidgets('מצומצם ברוחב 280 וטקסט $textScale: אין גלישה', (
        tester,
      ) async {
        await pumpPanel(
          tester,
          compact: true,
          width: 280,
          textScale: textScale,
        );
        expect(open.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
