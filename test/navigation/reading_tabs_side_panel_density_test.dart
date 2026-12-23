import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/navigation/view/reading_tabs_side_panel.dart';
import 'package:otzaria/navigation/view/vertical_reading_tab_strip.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_repository.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/tabs/bloc/tabs_bloc.dart';
import 'package:otzaria/tabs/bloc/tabs_state.dart';
import 'package:otzaria/tabs/models/tab.dart';
import 'package:otzaria/widgets/controls/app_icon_button.dart';

import '../design_system/density/density_harness.dart';
import '../helpers/memory_settings_cache.dart';
import '../test_helpers/stub_settings_bloc.dart';
import '../test_helpers/stub_tabs_bloc.dart';

class _Tab extends OpenedTab {
  _Tab(super.title);
  @override
  OpenedTab clone() => this;
  @override
  Map<String, dynamic> toJson() => {'type': '_Tab', 'title': title};
}

/// עמודת הכרטיסיות שבצד: במצומצם בדסקטופ שורה של 32 וכותרת של 32; במגע וברגיל
/// 38 ו-36.
void main() {
  setUpAll(() => Settings.init(cacheProvider: MemorySettingsCache()));

  Widget panel({bool collapsed = false}) {
    final tabs = StubTabsBloc(
      TabsState(
        tabs: [for (var i = 0; i < 20; i++) _Tab('ספר $i')],
        currentTabIndex: 0,
      ),
    );
    final settings = StubSettingsBloc(
      SettingsState.initial().copyWith(
        readingTabsPlacement: SettingsRepository.readingTabsPlacementSide,
        readingTabsColumnCollapsed: collapsed,
        readingTabsColumnWidth: 220,
      ),
    );
    addTearDown(tabs.close);
    addTearDown(settings.close);
    return MultiBlocProvider(
      providers: [
        BlocProvider<TabsBloc>.value(value: tabs),
        BlocProvider<SettingsBloc>.value(value: settings),
      ],
      child: const ReadingTabsSidePanel(show: true, child: SizedBox.expand()),
    );
  }

  double pitch(WidgetTester tester) =>
      tester.getCenter(find.text('ספר 2')).dy -
      tester.getCenter(find.text('ספר 1')).dy;

  double stripTop(WidgetTester tester) =>
      tester.getRect(find.byType(VerticalReadingTabStrip)).top;

  /// כרטיסיות שנראות במלואן.
  int visible(WidgetTester tester, double rowHeight) {
    final strip = tester.getRect(find.byType(VerticalReadingTabStrip));
    return (strip.height / rowHeight).floor();
  }

  // הגובה הפנוי לעמודה: החלון פחות שורת הכותרת של החלון (40 ברגיל; במצומצם 32, ולכן בפועל
  // נכנסת עוד רבע שורה).
  for (final (window, height) in const [
    (Size(1366, 500), 460.0),
    (Size(1024, 600), 560.0),
  ]) {
    testWidgets('דסקטופ ${window.width.toInt()}x${window.height.toInt()}: '
        'יותר כרטיסיות גלויות', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final host = DensityHost(tester, size: Size(window.width, height));
      await host.pump(panel());
      expect(pitch(tester), 38);
      final regularTop = stripTop(tester);
      final regular = visible(tester, 38);

      await host.switchTo(compact: true);
      expect(pitch(tester), 32);
      expect(regularTop - stripTop(tester), 4);
      final compact = visible(tester, 32);
      expect(compact, greaterThanOrEqualTo(regular + 2));
      debugPrint('M1-20 $window: visible tabs $regular -> $compact');

      // כפתורי הכותרת נכנסים בה, וכל שורה לחיצה ומציגה X בריחוף.
      for (final button in tester.widgetList<AppIconButton>(
        find.byType(AppIconButton),
      )) {
        expect(
          tester.getSize(find.byWidget(button)).height,
          lessThanOrEqualTo(32),
        );
      }
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final row = tester.getCenter(find.text('ספר 3'));
      await mouse.addPointer(location: row);
      addTearDown(mouse.removePointer);
      await tester.pumpAndSettle();
      final close = find.byTooltip('סגור כרטיסייה');
      final closeRects = [
        for (final e in close.evaluate())
          tester.getRect(find.byElementPredicate((x) => x == e)),
      ];
      expect(
        closeRects.any(
          (r) => (r.center.dy - row.dy).abs() < 1 && r.height >= 24,
        ),
        isTrue,
      );
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('במגע השורה לא קטנה במצומצם', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final host = DensityHost(tester, size: const Size(1000, 500));
    await host.pump(panel());
    final top = stripTop(tester);
    expect(pitch(tester), 38);
    await host.switchTo(compact: true);
    expect(pitch(tester), 38);
    expect(stripTop(tester), top);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('הגדלת טקסט: אין גלישה בהחלפת צפיפות', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    for (final scale in const [1.0, 1.3, 2.0]) {
      final host = DensityHost(
        tester,
        size: const Size(1366, 460),
        textScale: scale,
      );
      final errors = await collectErrors(() async {
        await host.pump(KeyedSubtree(key: ValueKey(scale), child: panel()));
        await host.switchTo(compact: true);
      });
      expect(errors, isEmpty, reason: 'הגדלה $scale');
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
