import 'package:bloc_test/bloc_test.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/search/bloc/search_bloc.dart';
import 'package:otzaria/search/bloc/search_event.dart';
import 'package:otzaria/search/bloc/search_state.dart';
import 'package:otzaria/search/view/search_results_layout.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/tabs/models/searching_tab.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/controls/bar_button.dart';
import 'package:otzaria/widgets/navigation/app_top_bar.dart';

import '../support/golden_fonts.dart';
import '../test_helpers/memory_cache_provider.dart';

/// לחצן העין קיים בכל רוחב שבו חלונית התצוגה המקדימה נפתחת
/// ([searchPreviewAvailable]), גם כשאזור התוצאות צר מ-800: בלעדיו לחיצה על
/// תוצאה פותחת חלונית שאי אפשר לכבות מהסרגל.
class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {
  final events = <SettingsEvent>[];

  @override
  void add(SettingsEvent event) => events.add(event);
}

class _StaticSearchBloc extends SearchBloc {
  _StaticSearchBloc(SearchState state) {
    emit(state);
  }

  @override
  void add(SearchEvent event) {}
}

final _hide = find.byTooltip('הסתר תצוגה מקדימה');
final _show = find.byTooltip('הצג תצוגה מקדימה');

void main() {
  setUpAll(() async {
    await Settings.init(cacheProvider: MemoryCacheProvider());
    await loadGoldenFonts();
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('fonts/Rubik-VariableFont_wght.ttf'));
    await roboto.load();
  });

  Future<({SearchingTab tab, _MockSettingsBloc settings, List<int> closed})>
  pump(
    WidgetTester tester, {
    required double screen,
    double? area,
    bool showPreview = true,
    bool compact = false,
    bool touch = false,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(screen, 700);
    final searchBloc = _StaticSearchBloc(
      const SearchState(searchQuery: 'תדע זרעך', totalResults: 12),
    );
    final settings = _MockSettingsBloc();
    whenListen(
      settings,
      const Stream<SettingsState>.empty(),
      initialState: SettingsState.initial().copyWith(
        searchShowPreview: showPreview,
      ),
    );
    final tab = SearchingTab('חיפוש', 'תדע זרעך', searchBloc: searchBloc);
    tab.isLeftPaneOpen.value = false;
    final closed = <int>[];
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.reset();
      tab.dispose();
      await searchBloc.close();
      await settings.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme:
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
            ),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
        home: MultiBlocProvider(
          providers: [
            BlocProvider<SearchBloc>.value(value: searchBloc),
            BlocProvider<SettingsBloc>.value(value: settings),
          ],
          child: Scaffold(
            body: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox(
                width: area,
                child: SearchResultsLayout(
                  tab: tab,
                  hasQuery: true,
                  onEditSearch: () {},
                  onClosePreview: () => closed.add(1),
                  countsBuilder: (context, collapsed) => const Text(
                    '12/12 תוצאות',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  extraTrailingItems: (collapsed) => [
                    AppTopBarItem(
                      widget: BarButton.icon(
                        tooltip: 'מיון',
                        icon: Icons.sort,
                        onPressed: () {},
                      ),
                    ),
                  ],
                  results: const SizedBox.expand(),
                  facetPane: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return (tab: tab, settings: settings, closed: closed);
  }

  for (final screen in const [600.0, 726.0, 799.0, 800.0, 1280.0]) {
    testWidgets('מסך ברוחב $screen: לחצן העין בסרגל ומכבה את התצוגה', (
      tester,
    ) async {
      final harness = await pump(tester, screen: screen);
      expect(_hide.hitTestable(), findsOneWidget);
      final rect = tester.getRect(_hide);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(screen));

      await tester.tap(_hide);
      expect(harness.closed, hasLength(1));
      expect(
        harness.settings.events,
        contains(const UpdateSearchShowPreview(false)),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('תצוגה כבויה בחלון צר: הלחצן מציע להציג אותה', (tester) async {
    final harness = await pump(tester, screen: 726, showPreview: false);
    await tester.tap(_show);
    expect(harness.closed, isEmpty);
    expect(
      harness.settings.events,
      contains(const UpdateSearchShowPreview(true)),
    );
  });

  // רשימת הכרטיסיות וחלונית הניווט מצמצמות את האזור במסך רחב, והתצוגה עדיין
  // נפתחת מעליו (issue #6080).
  for (final area in const [320.0, 360.0, 480.0, 599.0, 700.0]) {
    testWidgets('אזור ברוחב $area במסך רחב: הלחצן נגיש ובתוך האזור', (
      tester,
    ) async {
      await pump(tester, screen: 1400, area: area);
      expect(_hide.hitTestable(), findsOneWidget);
      final bar = tester.getRect(find.byType(AppTopBar));
      final rect = tester.getRect(_hide);
      expect(rect.left, greaterThanOrEqualTo(bar.left));
      expect(rect.right, lessThanOrEqualTo(bar.right));
      expect(tester.takeException(), isNull);
    });
  }

  for (final screen in const [360.0, 599.0]) {
    testWidgets('טלפון ברוחב $screen: אין תצוגה מקדימה ואין לחצן', (
      tester,
    ) async {
      await pump(tester, screen: screen);
      expect(_hide, findsNothing);
      expect(_show, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final compact in const [false, true]) {
    for (final touch in const [false, true]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'רוחב 600, מצומצם=$compact מגע=$touch טקסט $textScale: הסרגל לא גולש',
          (tester) async {
            await pump(
              tester,
              screen: 600,
              compact: compact,
              touch: touch,
              textScale: textScale,
            );
            expect(_hide.hitTestable(), findsOneWidget);
            expect(find.byTooltip('מיון').hitTestable(), findsOneWidget);
            expect(find.byTooltip('ערוך חיפוש'), findsOneWidget);
            final size = tester.getSize(
              find.ancestor(of: _hide, matching: find.byType(IconButton)).first,
            );
            // במגע במצומצם הגובה הוא גובה הסרגל (44), כמו בכל כפתורי הסרגל.
            expect(size.width, greaterThanOrEqualTo(touch ? 48 : 36));
            expect(
              size.height,
              greaterThanOrEqualTo(
                touch ? (compact ? 44 : 48) : 36,
              ),
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('הלחצן מופעל מהמקלדת גם בחלון צר', (tester) async {
    final harness = await pump(tester, screen: 726);
    final button = tester.element(
      find.descendant(
        of: find.ancestor(of: _hide, matching: find.byType(BarButton)),
        matching: find.byIcon(FluentIcons.eye_24_filled),
      ),
    );
    Focus.of(button).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(
      harness.settings.events,
      contains(const UpdateSearchShowPreview(false)),
    );
  });
}
