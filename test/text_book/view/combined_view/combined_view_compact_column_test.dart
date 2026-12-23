import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/personal_notes/bloc/personal_notes_bloc.dart';
import 'package:otzaria/personal_notes/bloc/personal_notes_state.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/tabs/models/text_tab.dart';
import 'package:otzaria/text_book/bloc/text_book_bloc.dart';
import 'package:otzaria/text_book/bloc/text_book_state.dart';
import 'package:otzaria/text_book/view/combined_view/combined_book_screen.dart';
import 'package:otzaria/widgets/layout/reading_area_width.dart';
import 'package:otzaria/widgets/smart_text/smart_text_widget.dart';
import 'package:positioned_sliver_list/positioned_list.dart';

import '../../../design_system/density/density_harness.dart';
import '../../../test_helpers/memory_cache_provider.dart';
import '../../../test_helpers/stub_personal_notes_bloc.dart';
import '../../../test_helpers/stub_settings_bloc.dart';
import '../../../test_helpers/stub_text_book_bloc.dart';

/// שולי עמודת הטקסט כשיש הגבלת רוחב והחלון צר ממנה: ברגיל 16 של הפריט ועוד 16
/// של העמודה לכל צד, ובמצומצם 16 פעם אחת. מקום הקריאה נשמר במעבר.
void main() {
  const lineCount = 400;

  setUpAll(() => Settings.init(cacheProvider: MemoryCacheProvider()));

  late TextBookTab tab;

  Widget view({required double textMaxWidth}) {
    final content = [
      for (var i = 0; i < lineCount; i++) List.filled(40, 'מילה$i').join(' '),
    ];
    final book = TextBook(title: 'ספר בדיקה');
    final bloc = StubTextBookBloc(
      TextBookLoaded(
        book: book,
        showLeftPane: false,
        content: content,
        fontSize: 18,
        showSplitView: false,
        showPageShapeView: false,
        activeCommentators: const [],
        commentatorGroups: const [],
        availableCommentators: const [],
        links: const [],
        visibleLinks: const [],
        linksByLine: const {},
        tableOfContents: const [],
        removeNikud: false,
        visibleIndices: const [0],
        selectedIndex: null,
        searchText: '',
      ),
    );
    final notes = StubPersonalNotesBloc(const PersonalNotesState.initial());
    final settings = StubSettingsBloc(
      SettingsState.initial().copyWith(textMaxWidth: textMaxWidth),
    );
    tab = TextBookTab(book: book, index: 0);
    addTearDown(bloc.close);
    addTearDown(notes.close);
    addTearDown(settings.close);
    addTearDown(tab.dispose);
    return MultiBlocProvider(
      providers: [
        BlocProvider<TextBookBloc>.value(value: bloc),
        BlocProvider<PersonalNotesBloc>.value(value: notes),
        BlocProvider<SettingsBloc>.value(value: settings),
      ],
      child: CombinedView(
        data: content,
        openBookCallback: (_) {},
        openLeftPaneTab: (_, {searchText}) {},
        textSize: 18,
        showCommentaryAsExpansionTiles: false,
        tab: tab,
      ),
    );
  }

  Rect line(WidgetTester tester, [int? index]) => tester.getRect(
    index == null
        ? find.byType(SmartTextWidget).first
        : find.byKey(ValueKey('html_ספר בדיקה_$index')),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final width in const [512.0, 360.0]) {
    testWidgets('אזור קריאה ${width.toInt()}: 32 פיקסלים נוספים לשורה', (
      tester,
    ) async {
      final host = DensityHost(tester, size: Size(width, 500));
      await host.pump(view(textMaxWidth: 700), settle: false);
      await settle(tester);
      final regular = line(tester);
      final area = tester.getRect(find.byType(ScrollablePositionedList));
      expect(area.right - regular.right, 2 * kTextColumnMinMargin);

      await host.switchTo(compact: true, settle: false);
      await settle(tester);
      final compact = line(tester);
      expect(compact.width - regular.width, 32);
      expect(area.right - compact.right, kTextColumnMinMargin);
      debugPrint(
        'M1-07 reader $width: column ${regular.width} -> '
        '${compact.width}',
      );
    });
  }

  testWidgets('אין שינוי כשיש מקום לרוחב היעד או כשאין הגבלה', (tester) async {
    for (final setting in const [0.0, 400.0]) {
      final host = DensityHost(tester, size: const Size(700, 500));
      await host.pump(
        KeyedSubtree(
          key: ValueKey(setting),
          child: view(textMaxWidth: setting),
        ),
        settle: false,
      );
      await settle(tester);
      final regular = line(tester);
      await host.switchTo(compact: true, settle: false);
      await settle(tester);
      expect(line(tester).width, regular.width, reason: 'הגבלה $setting');
      expect(line(tester).left, regular.left, reason: 'הגבלה $setting');
    }
  });

  testWidgets('מקום הקריאה נשמר, והערכת הגבהים תואמת לרוחב החדש', (
    tester,
  ) async {
    final host = DensityHost(tester, size: const Size(420, 500));
    await host.pump(view(textMaxWidth: 700), settle: false);
    await settle(tester);
    tab.lines.itemController.jumpTo(index: 250);
    await settle(tester);
    final before = line(tester, 250).top;
    expect(before, inInclusiveRange(-1, 400));

    for (final compact in [true, false, true]) {
      await host.switchTo(compact: compact, settle: false);
      await settle(tester);
      expect(line(tester, 250).top, closeTo(before, 2), reason: '$compact');

      // גובה משוער של שורה מחוץ למסך מול הגובה שנמדד כשמגיעים אליה.
      final list = tab.lines.itemController.listController!;
      final (estimate, isEstimated) = list.extentForIndex(100);
      expect(isEstimated, isTrue);
      final actual = list.extentForIndex(250);
      expect(actual.$2, isFalse);
      expect(estimate, closeTo(actual.$1, actual.$1 * 0.2));
    }
    expect(find.byType(ScrollablePositionedList), findsOneWidget);
  });
}
