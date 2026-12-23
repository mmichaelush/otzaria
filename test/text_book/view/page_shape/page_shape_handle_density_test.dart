import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/book_common/models/commentator_group.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/navigation/bloc/navigation_bloc.dart';
import 'package:otzaria/navigation/bloc/navigation_state.dart';
import 'package:otzaria/personal_notes/bloc/personal_notes_bloc.dart';
import 'package:otzaria/personal_notes/bloc/personal_notes_state.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/tabs/bloc/tabs_bloc.dart';
import 'package:otzaria/tabs/bloc/tabs_state.dart';
import 'package:otzaria/tabs/models/text_tab.dart';
import 'package:otzaria/text_book/bloc/text_book_bloc.dart';
import 'package:otzaria/text_book/bloc/text_book_state.dart';
import 'package:otzaria/text_book/models/book_notes.dart';
import 'package:otzaria/text_book/view/page_shape/page_shape_screen.dart';
import 'package:otzaria/text_book/view/page_shape/simple_text_viewer.dart';
import 'package:otzaria/text_book/view/page_shape/utils/page_shape_settings_manager.dart';

import '../../../design_system/density/density_harness.dart';
import '../../../test_helpers/memory_cache_provider.dart';
import '../../../test_helpers/stub_navigation_bloc.dart';
import '../../../test_helpers/stub_personal_notes_bloc.dart';
import '../../../test_helpers/stub_settings_bloc.dart';
import '../../../test_helpers/stub_tabs_bloc.dart';
import '../../../test_helpers/stub_text_book_bloc.dart';

const _columns = ['left', 'right', 'bottom', 'bottomRight'];

/// הידית שמעל הטורים התחתונים בצורת הדף: 16 ברגיל; במצומצם 8 בין הטורים,
/// ושטח הגרירה נשאר 16.
void main() {
  const title = 'ספר בדיקה';

  setUp(() async {
    await Settings.init(cacheProvider: MemoryCacheProvider());
    await PageShapeSettingsManager.saveConfiguration(
      title,
      {
        for (final c in _columns)
          c: c == 'bottom' ? kNotesCommentatorTitle : null,
      },
      columnVisibility: {for (final c in _columns) c: c == 'bottom'},
    );
  });

  Widget screen() {
    final book = TextBook(title: title);
    final bloc = StubTextBookBloc(
      TextBookLoaded(
        book: book,
        showLeftPane: false,
        content: const ['שורה א', 'שורה ב'],
        fontSize: 18,
        showSplitView: false,
        showPageShapeView: true,
        activeCommentators: const [kNotesCommentatorTitle],
        commentatorGroups: const [],
        availableCommentators: const [kNotesCommentatorTitle],
        commentatorsLoaded: true,
        links: const [],
        visibleLinks: const [],
        linksByLine: const {},
        tableOfContents: const [],
        removeNikud: false,
        visibleIndices: const [0],
        selectedIndex: null,
        searchText: '',
        // בלי הערות הטור נסגר, והידית איתו.
        bookNotes: (BookNotesBuilder()..add(0, 0, 'א', 'הערה')).build(),
      ),
    );
    final notes = StubPersonalNotesBloc(const PersonalNotesState.initial());
    final settings = StubSettingsBloc(SettingsState.initial());
    final tab = TextBookTab(book: book, index: 0, blocOverride: bloc);
    final navigation = StubNavigationBloc(
      const NavigationState(currentScreen: Screen.reading),
    );
    final tabs = StubTabsBloc(TabsState(tabs: [tab], currentTabIndex: 0));
    addTearDown(() async {
      await bloc.close();
      await notes.close();
      await settings.close();
      await navigation.close();
      await tabs.close();
      tab.dispose();
    });
    return MultiBlocProvider(
      providers: [
        BlocProvider<TextBookBloc>.value(value: bloc),
        BlocProvider<PersonalNotesBloc>.value(value: notes),
        BlocProvider<SettingsBloc>.value(value: settings),
        BlocProvider<NavigationBloc>.value(value: navigation),
        BlocProvider<TabsBloc>.value(value: tabs),
      ],
      child: PageShapeScreen(
        openBookCallback: (_) {},
        tab: tab,
        defaultsLoader: (book, available) async => (
          commentators: <String, String?>{for (final c in _columns) c: null},
          visibility: <String, bool>{for (final c in _columns) c: true},
        ),
      ),
    );
  }

  final handle = find.byWidgetPredicate(
    (w) => w is MouseRegion && w.cursor == SystemMouseCursors.resizeRow,
  );

  for (final size in const [Size(1024, 516), Size(1366, 416)]) {
    testWidgets('הידית בגובה ${size.height.toInt()}', (tester) async {
      final host = DensityHost(tester, size: size);
      await host.pump(screen(), settle: false);
      // ההגדרות נטענות מחוץ לשעון המדומה.
      for (var i = 0; i < 40 && handle.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(handle, findsOneWidget);
      final main = find.byType(SimpleTextViewer).first;
      final mainState = tester.state(main);
      final regular = tester.getRect(handle);
      final regularMain = tester.getRect(main);
      expect(regular.height, 16);
      // ברגיל הידית מתחילה בדיוק בסוף הטקסט.
      expect(regular.top, regularMain.bottom);

      await host.switchTo(compact: true, settle: false);
      final compact = tester.getRect(handle);
      final compactMain = tester.getRect(main);
      expect(compact.height, 16);
      expect(compactMain.height - regularMain.height, 8);
      expect(compact.top, compactMain.bottom - 4);
      expect(tester.state(main), same(mainState));
      debugPrint(
        'M1-19 ${size.height}: main text ${regularMain.height} -> '
        '${compactMain.height}',
      );

      // גרירה משני קצות שטח הגרירה, גם מעל הטורים.
      for (final y in [compact.top + 1, compact.bottom - 1]) {
        final before = tester.getRect(handle).center.dy;
        final gesture = await tester.startGesture(
          Offset(compact.center.dx, y + before - compact.center.dy),
        );
        for (var i = 0; i < 5; i++) {
          await gesture.moveBy(const Offset(0, -10));
          await tester.pump();
        }
        await gesture.up();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.getRect(handle).center.dy, lessThan(before - 15));
      }

      await host.switchTo(compact: false, settle: false);
      expect(tester.getRect(handle).top, tester.getRect(main).bottom);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
