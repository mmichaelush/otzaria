import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/data/repository/data_repository.dart';
import 'package:otzaria/history/bloc/history_bloc.dart';
import 'package:otzaria/history/bloc/history_event.dart';
import 'package:otzaria/history/bloc/history_state.dart';
import 'package:otzaria/indexing/bloc/indexing_bloc.dart';
import 'package:otzaria/indexing/bloc/indexing_event.dart';
import 'package:otzaria/indexing/bloc/indexing_state.dart';
import 'package:otzaria/library/bloc/library_bloc.dart';
import 'package:otzaria/library/bloc/library_event.dart';
import 'package:otzaria/library/bloc/library_state.dart';
import 'package:otzaria/library/models/library.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/navigation/bloc/navigation_bloc.dart';
import 'package:otzaria/navigation/bloc/navigation_event.dart';
import 'package:otzaria/navigation/bloc/navigation_state.dart';
import 'package:otzaria/plugins/services/plugin_search_dialog_registry.dart';
import 'package:otzaria/search/active_lexical_searches.dart';
import 'package:otzaria/search/bloc/search_bloc.dart';
import 'package:otzaria/search/bloc/search_event.dart';
import 'package:otzaria/search/bloc/search_state.dart';
import 'package:otzaria/search/models/search_configuration.dart';
import 'package:otzaria/search/view/search_dialog.dart';
import 'package:otzaria/search/view/tantivy_full_text_search.dart';
import 'package:otzaria/search/view/tantivy_search_results.dart';
import 'package:otzaria/semantic_search/models/semantic_availability.dart';
import 'package:otzaria/semantic_search/models/semantic_result_item.dart';
import 'package:otzaria/semantic_search/repository/semantic_search_repository.dart';
import 'package:otzaria/semantic_search/view/semantic_search_results_screen.dart';
import 'package:otzaria/semantic_search/view/widgets/semantic_result_card.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/tabs/bloc/tabs_bloc.dart';
import 'package:otzaria/tabs/bloc/tabs_event.dart';
import 'package:otzaria/tabs/bloc/tabs_state.dart';
import 'package:otzaria/tabs/models/searching_tab.dart';
import 'package:otzaria/tabs/models/semantic_search_tab.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/dialogs/app_dialog_frame.dart';
import 'package:otzaria/widgets/feedback/app_info_banner.dart';
import 'package:positioned_sliver_list/positioned_sliver_list.dart'
    show SuperListView;

import '../semantic_search/semantic_test_support.dart'
    show FakeBackend, FakeSettingsStore;
import '../semantic_search/semantic_ui_test_support.dart';
import '../support/golden_fonts.dart';
import '../support/search_engine_test_init.dart';
import '../test_helpers/memory_cache_provider.dart';

/// ריווחי החיפוש לפי הצפיפות: ברגיל בדיוק כמו תמיד, ובמצומצם צעד אחד למטה,
/// בלי לגעת בשטחי הלחיצה, במגע ובגופן.
class _MockHistory extends MockBloc<HistoryEvent, HistoryState>
    implements HistoryBloc {}

class _MockIndexing extends MockBloc<IndexingEvent, IndexingState>
    implements IndexingBloc {}

class _MockNavigation extends MockBloc<NavigationEvent, NavigationState>
    implements NavigationBloc {}

class _MockLibrary extends MockBloc<LibraryEvent, LibraryState>
    implements LibraryBloc {}

class _MockTabs extends MockBloc<TabsEvent, TabsState> implements TabsBloc {}

class _MockSettings extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class _StaticSearchBloc extends SearchBloc {
  _StaticSearchBloc(SearchState state) {
    emit(state);
  }

  @override
  void add(SearchEvent event) {}
}

class _FakeSemanticRepository extends SemanticSearchRepository {
  _FakeSemanticRepository(this.current)
    : super(
        backend: FakeBackend(),
        consent: () => FakeConsentStore(),
        settings: FakeSettingsStore(),
      );

  final SemanticAvailability current;

  @override
  SemanticAvailability get availability => current;

  @override
  Stream<SemanticAvailability> get availabilityChanges => const Stream.empty();

  @override
  Future<SemanticAvailability> refresh() async => current;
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

Future<void> main() async {
  final engineReady = await tryInitSearchEngine();

  setUpAll(() async {
    await loadGoldenFonts();
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('fonts/Rubik-VariableFont_wght.ttf'));
    await roboto.load();
  });

  setUp(() async {
    await Settings.init(cacheProvider: MemoryCacheProvider());
    ActiveLexicalSearches.instance = ActiveLexicalSearches(
      stallThreshold: null,
    );
  });

  /// [density] מתחלף בזמן ריצה, כמו כשהמשתמש משנה את ההגדרה.
  Future<ValueNotifier<bool>> pump(
    WidgetTester tester,
    Widget child, {
    required bool compact,
    bool touch = false,
    Size size = const Size(1000, 700),
    double textScale = 1,
    SearchingTab? tab,
  }) async {
    EditableText.debugDeterministicCursor = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    final density = ValueNotifier(compact);
    final history = _MockHistory();
    final indexing = _MockIndexing();
    final navigation = _MockNavigation();
    final library = _MockLibrary();
    final tabs = _MockTabs();
    final settings = _MockSettings();
    whenListen(
      history,
      const Stream<HistoryState>.empty(),
      initialState: HistoryLoaded([]),
    );
    whenListen(
      indexing,
      const Stream<IndexingState>.empty(),
      initialState: IndexingInitial(),
    );
    whenListen(
      navigation,
      const Stream<NavigationState>.empty(),
      initialState: const NavigationState(currentScreen: Screen.search),
    );
    whenListen(
      library,
      const Stream<LibraryState>.empty(),
      initialState: const LibraryState(),
    );
    whenListen(
      tabs,
      const Stream<TabsState>.empty(),
      initialState: tab == null
          ? const TabsState(tabs: [], currentTabIndex: 0)
          : TabsState(tabs: [tab], currentTabIndex: 0, rawActivePane: tab),
    );
    whenListen(
      settings,
      const Stream<SettingsState>.empty(),
      initialState: SettingsState.initial().copyWith(searchShowPreview: false),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      EditableText.debugDeterministicCursor = false;
      tester.view.reset();
      density.dispose();
      await history.close();
      await indexing.close();
      await navigation.close();
      await library.close();
      await tabs.close();
      await settings.close();
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<HistoryBloc>.value(value: history),
          BlocProvider<IndexingBloc>.value(value: indexing),
          BlocProvider<NavigationBloc>.value(value: navigation),
          BlocProvider<LibraryBloc>.value(value: library),
          BlocProvider<TabsBloc>.value(value: tabs),
          BlocProvider<SettingsBloc>.value(value: settings),
        ],
        child: ValueListenableBuilder<bool>(
          valueListenable: density,
          builder: (context, compact, _) => MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: _theme(compact: compact, touch: touch),
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
            ),
            home: Scaffold(body: child),
          ),
        ),
      ),
    );
    await tester.pump();
    return density;
  }

  // ── תוצאות החיפוש החכם (M2-17) ובאנרים (M2-16) ─────────────────────────

  Future<ValueNotifier<bool>> pumpSemantic(
    WidgetTester tester, {
    required bool compact,
    bool touch = false,
    Size size = const Size(700, 700),
    double textScale = 1,
  }) async {
    final library = Library(categories: const []);
    for (var i = 1; i <= 60; i++) {
      library.books.add(TextBook(id: i, title: 'ספר $i'));
    }
    DataRepository.instance.library = Future.value(library);
    final tab = SemanticSearchTab(
      runOnFirstShow: true,
      options: const SemanticQueryOptions(query: 'כבוד אב'),
      createResultsBloc: (_) => buildResultsBloc(
        source: FakeResultsSource(total: 60),
        recorder: RecordingRecorder(),
      ),
    );
    addTearDown(tab.dispose);
    tab.isLeftPaneOpen.value = false;
    final density = await pump(
      tester,
      SemanticSearchResultsScreen(tab: tab, platformSupported: true),
      compact: compact,
      touch: touch,
      size: size,
      textScale: textScale,
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return density;
  }

  int visibleCards(WidgetTester tester) => find
      .byType(SemanticResultCard)
      .evaluate()
      .where(
        (element) =>
            tester.getRect(find.byElementPredicate((e) => e == element)).top <
            tester.view.physicalSize.height,
      )
      .length;

  group('תוצאות החיפוש החכם', () {
    for (final (compact, inset) in const [(false, 16.0), (true, 8.0)]) {
      testWidgets('שולי הרשימה $inset (מצומצם: $compact)', (tester) async {
        await pumpSemantic(tester, compact: compact);
        final list = tester.getRect(find.byType(SuperListView));
        final card = tester.getRect(find.byType(SemanticResultCard).first);
        expect(card.top - list.top, inset);
        expect(card.left - list.left, inset);
        expect(list.right - card.right, inset);
        debugPrint(
          'SEM compact=$compact list.top=${list.top} card.top=${card.top} '
          'card.width=${card.width} visible=${visibleCards(tester)}',
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('שינוי הצפיפות שומר על הרשימה ועל מקום הגלילה', (tester) async {
      final density = await pumpSemantic(tester, compact: false);
      final list = find.byType(SuperListView);
      await tester.drag(list, const Offset(0, -1500));
      await tester.pumpAndSettle();
      final state = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)).first,
      );
      expect(state.position.pixels, greaterThan(0));

      density.value = true;
      await tester.pumpAndSettle();
      expect(
        tester.state(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        ),
        same(state),
      );
      expect(state.position.pixels, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  });

  group('באנרים מעל התוצאות', () {
    final narrow = find.byKey(const ValueKey('semantic-narrow-scope-banner'));

    for (final (compact, gap) in const [(false, 8.0), (true, 4.0)]) {
      testWidgets('חיפוש חכם: המרווח סביב הבאנר $gap (מצומצם: $compact)', (
        tester,
      ) async {
        await pumpSemantic(tester, compact: compact);
        final outer = tester.getRect(narrow);
        final inner = tester.getRect(
          find.descendant(of: narrow, matching: find.byType(AppInfoBanner)),
        );
        expect(inner.top - outer.top, gap);
        expect(inner.left - outer.left, gap);
        expect(outer.right - inner.right, gap);
        expect(inner.bottom, outer.bottom);
      });
    }

    SearchState scoped() => const SearchState(
      searchQuery: 'בדיקה',
      totalResults: 0,
      configuration: SearchConfiguration(searchScopeFacets: ['/תנ"ך']),
    );

    Future<void> pumpScoped(
      WidgetTester tester, {
      required bool compact,
      bool touch = false,
      double textScale = 1,
      Size size = const Size(1000, 700),
    }) async {
      final bloc = _StaticSearchBloc(scoped());
      final tab = SearchingTab('חיפוש', 'בדיקה', searchBloc: bloc);
      tab.isLeftPaneOpen.value = false;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        tab.dispose();
        await bloc.close();
      });
      await pump(
        tester,
        BlocProvider<SearchBloc>.value(
          value: bloc,
          child: TantivyFullTextSearch(tab: tab),
        ),
        compact: compact,
        touch: touch,
        textScale: textScale,
        size: size,
        tab: tab,
      );
    }

    final dismiss = find.byTooltip('הסתר הודעה זו');
    Rect banner(WidgetTester tester) => tester.getRect(
      find
          .ancestor(
            of: find.text('החיפוש הוגבל לקטגוריות מסוימות'),
            matching: find.byType(Container),
          )
          .first,
    );

    for (final touch in const [false, true]) {
      testWidgets(
        'הגבלת קטגוריות: נמוך ב-8 במצומצם, הסגירה באותו גודל (מגע: $touch)',
        (tester) async {
          await pumpScoped(tester, compact: false, touch: touch);
          final regular = banner(tester).height;
          final regularButton = tester.getSize(
            find.ancestor(of: dismiss, matching: find.byType(IconButton)),
          );
          // תוכן השורה + 6 מכל צד, כמו תמיד.
          expect(regular, regularButton.height + 12);

          await pumpScoped(tester, compact: true, touch: touch);
          final compact = banner(tester).height;
          debugPrint('FACET touch=$touch regular=$regular compact=$compact');
          expect(
            tester.getSize(
              find.ancestor(of: dismiss, matching: find.byType(IconButton)),
            ),
            regularButton,
          );
          expect(compact, regular - 8);
          expect(
            tester.getRect(find.byType(TantivySearchResults)).top,
            closeTo(banner(tester).bottom, 1),
          );

          await tester.tap(dismiss);
          await tester.pump();
          expect(find.text('החיפוש הוגבל לקטגוריות מסוימות'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  // ── דיאלוג החיפוש (M2-25) ──────────────────────────────────────────────

  group('דיאלוג החיפוש', skip: engineReady ? false : 'אין מנוע נייטיבי', () {
    final submit = find.byKey(const ValueKey('search-dialog-submit'));

    Future<ValueNotifier<bool>> pumpDialog(
      WidgetTester tester, {
      required bool compact,
      bool touch = false,
      Size size = const Size(1024, 768),
      double textScale = 1,
      SemanticAvailability availability = SemanticAvailability.initial,
    }) async {
      final registry = PluginSearchDialogRegistry.forTesting();
      addTearDown(registry.dispose);
      final density = await pump(
        tester,
        SearchDialog(
          initialSearchMode: SearchMode.exact,
          pluginSearchDialogRegistry: registry,
          semanticRepository: _FakeSemanticRepository(availability),
          semanticConsent: FakeConsentStore(),
        ),
        compact: compact,
        touch: touch,
        size: size,
        textScale: textScale,
      );
      await tester.pumpAndSettle();
      return density;
    }

    double bodyHeight(WidgetTester tester) => tester
        .getSize(
          find
              .descendant(
                of: find.byType(SearchDialog),
                matching: find.byType(SingleChildScrollView),
              )
              .last,
        )
        .height;

    testWidgets('התחתית: ברגיל 10/14, ובמצומצם 4/8', (tester) async {
      double buttonTopGap() {
        final divider = tester.getRect(
          find
              .descendant(
                of: find.byType(SearchDialog),
                matching: find.byType(Divider),
              )
              .last,
        );
        return tester.getRect(submit).top - divider.bottom;
      }

      double buttonBottomGap() =>
          tester.getRect(find.byType(AppDialogFrame)).bottom -
          tester.getRect(submit).bottom;

      final density = await pumpDialog(tester, compact: false);
      final regularGap = buttonTopGap();
      final regularBottom = buttonBottomGap();
      final regularBody = bodyHeight(tester);
      final regularButton = tester.getSize(submit);
      expect(regularGap, greaterThanOrEqualTo(10));

      density.value = true;
      await tester.pumpAndSettle();
      debugPrint(
        'FOOTER gap $regularGap->${buttonTopGap()} '
        'body $regularBody->${bodyHeight(tester)} button $regularButton->'
        '${tester.getSize(submit)}',
      );
      expect(tester.getSize(submit), regularButton);
      expect(regularGap - buttonTopGap(), 6);
      expect(regularBottom - buttonBottomGap(), 6);
      // 12 מהתחתית, והשאר מכותרת הדיאלוג שכבר מגיבה לצפיפות.
      expect(bodyHeight(tester) - regularBody, greaterThanOrEqualTo(12));
    });

    testWidgets('מעבר סף הגובה והצפיפות שומר טקסט ופוקוס', (tester) async {
      final density = await pumpDialog(
        tester,
        compact: false,
        size: const Size(1024, 600),
      );
      final field = find.byType(EditableText).first;
      await tester.enterText(field, 'בראשית ברא');
      await tester.pump();
      final state = tester.state<EditableTextState>(field);
      expect(state.widget.focusNode.hasFocus, isTrue);

      tester.view.physicalSize = const Size(1024, 500);
      await tester.pumpAndSettle();
      density.value = true;
      await tester.pumpAndSettle();
      expect(tester.state<EditableTextState>(field), same(state));
      expect(state.widget.focusNode.hasFocus, isTrue);
      expect(state.textEditingValue.text, 'בראשית ברא');
      expect(tester.takeException(), isNull);
    });

    for (final touch in const [false, true]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'מצומצם, חלון נמוך וצר, מגע=$touch טקסט $textScale: אין גלישה',
          (tester) async {
            for (final size in const [Size(1366, 500), Size(360, 480)]) {
              await pumpDialog(
                tester,
                compact: true,
                touch: touch,
                size: size,
                textScale: textScale,
              );
              expect(submit.hitTestable(), findsOneWidget, reason: '$size');
              expect(tester.takeException(), isNull, reason: '$size');
            }
          },
        );
      }
    }

    group('לוח החיפוש החכם', () {
      final mode = find.byKey(const ValueKey('search-dialog-semantic-mode'));

      Future<ValueNotifier<bool>> open(
        WidgetTester tester,
        SemanticAvailability availability, {
        bool compact = false,
      }) async {
        final density = await pumpDialog(
          tester,
          compact: compact,
          availability: availability,
        );
        await tester.ensureVisible(mode);
        await tester.tap(mode);
        await tester.pumpAndSettle();
        return density;
      }

      testWidgets('כרטיס המצב: ריפוד 16 ברגיל ו-8 במצומצם', (tester) async {
        final card = find.byKey(const ValueKey('semantic-status-card'));
        final density = await open(
          tester,
          const SemanticAvailability(
            phase: SemanticAvailabilityPhase.needsDownload,
            consentGranted: true,
          ),
        );
        EdgeInsets padding() =>
            tester.widget<Container>(card).padding! as EdgeInsets;
        final button = find.byKey(const ValueKey('semantic-status-download'));
        final regular = tester.getSize(card).height;
        final regularButton = tester.getSize(button);
        expect(padding(), const EdgeInsets.all(16));

        density.value = true;
        await tester.pumpAndSettle();
        debugPrint('CARD $regular->${tester.getSize(card).height}');
        expect(padding(), const EdgeInsets.all(8));
        expect(tester.getSize(card).height, lessThanOrEqualTo(regular - 16));
        expect(tester.getSize(button), regularButton);
      });

      testWidgets('הטופס נמוך יותר במצומצם, והצ\'יפים באותו גובה', (
        tester,
      ) async {
        final form = find.byKey(const ValueKey('semantic-search-form'));
        final chip = find.byKey(const ValueKey('semantic-include-lexical'));
        final density = await open(
          tester,
          const SemanticAvailability(
            phase: SemanticAvailabilityPhase.ready,
            consentGranted: true,
          ),
        );
        final field = find.byKey(const ValueKey('semantic-query-field'));
        double gap() => tester.getRect(chip).top - tester.getRect(field).bottom;
        final regular = tester.getSize(form).height;
        final regularGap = gap();
        final regularChip = tester.getSize(chip).height;

        density.value = true;
        await tester.pumpAndSettle();
        debugPrint(
          'FORM $regular->${tester.getSize(form).height} '
          'gap $regularGap->${gap()}',
        );
        expect(tester.getSize(form).height, lessThan(regular));
        expect(tester.getSize(chip).height, regularChip);
        expect(tester.takeException(), isNull);
      });
    });
  });
}
