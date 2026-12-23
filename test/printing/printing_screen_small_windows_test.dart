// מסך ההדפסה בחלון נמוך: ההגדרות לצד התצוגה המקדימה ולא מתחתיה, והריפודים לפי
// הצפיפות.
import 'dart:async';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/printing/view/printing_screen.dart';
import 'package:otzaria/printing/view/widgets/printing_widgets.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';

import '../design_system/responsive/responsive_harness.dart';
import '../helpers/memory_settings_cache.dart';
import '../support/golden_fonts.dart';

class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

Future<ResponsiveRun> _pump(
  WidgetTester tester,
  ResponsiveViewport viewport,
) async {
  final bloc = _MockSettingsBloc();
  whenListen(
    bloc,
    const Stream<SettingsState>.empty(),
    initialState: SettingsState.initial(),
  );
  final run = await pumpResponsive(
    tester,
    viewport,
    (_) => PrintingScreen(
      data: Future.value(''),
      // לא מסתיים לעולם: הבדיקה עוסקת בפריסה, בלי עבודה native.
      createPdfOverride: (_) => Completer<Uint8List>().future,
      bookId: 'ספר',
    ),
    wrapApp: (app) => BlocProvider<SettingsBloc>.value(value: bloc, child: app),
    settle: false,
  );
  await tester.pump(const Duration(milliseconds: 100));
  run.release();
  return run;
}

/// חלונית ההגדרות: האזור הגולל שבו כרטיסי ההגדרות.
Finder get _settings => find
    .ancestor(
      of: find.byType(PrintingSectionCard),
      matching: find.byType(SingleChildScrollView),
    )
    .first;

/// אזור התצוגה המקדימה.
Finder get _preview => find
    .descendant(
      of: find.ancestor(of: _settings, matching: find.byType(Flex)).first,
      matching: find.byType(ClipRRect),
    )
    .first;

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => Settings.init(cacheProvider: MemorySettingsCache()));

  for (final (viewport, beside) in const [
    (ResponsiveViewport(640, 360, compact: true, touch: true), true),
    (ResponsiveViewport(640, 360, touch: true), true),
    (ResponsiveViewport(700, 500), true),
    (ResponsiveViewport(560, 500), true),
    (ResponsiveViewport(559, 500), false),
    (ResponsiveViewport(700, 560), false),
    (ResponsiveViewport(360, 800, touch: true), false),
    (ResponsiveViewport(600, 900, compact: true), false),
    (ResponsiveViewport(760, 800), true),
    (ResponsiveViewport(1366, 500, compact: true), true),
    (ResponsiveViewport(1366, 768), true),
    (ResponsiveViewport(700, 500, textScale: 1.3), true),
  ]) {
    testWidgets(
      '$viewport: ההגדרות ${beside ? 'לצד התצוגה' : 'מתחת לתצוגה'}',
      (tester) async {
        final run = await _pump(tester, viewport);
        final settings = tester.getRect(_settings);
        final preview = tester.getRect(_preview);
        debugPrint(
          'MEASURE print | $viewport | settings $settings | preview $preview',
        );
        if (beside) {
          expect(settings.width, 320);
          expect(settings.top, preview.top);
        } else {
          expect(settings.top, greaterThanOrEqualTo(preview.bottom));
        }
        expect(settings.height, greaterThan(100));
        expectVisible(tester, run, find.text('ביטול'), name: 'ביטול');
        expectVisible(tester, run, find.text('הדפסה').last, name: 'הדפסה');
        run.release();
        run.expectClean();
        await _finish(tester);
      },
      variant: TargetPlatformVariant.only(
        viewport.touch ? TargetPlatform.android : goldenPlatform,
      ),
    );
  }

  testWidgets('החלון נעשה נמוך: מקום הגלילה בהגדרות נשמר', (tester) async {
    final run = await _pump(tester, const ResponsiveViewport(700, 700));
    ScrollableState scrollable() => tester.state<ScrollableState>(
      find.descendant(of: _settings, matching: find.byType(Scrollable)).first,
    );
    final state = scrollable();
    state.position.jumpTo(40);
    await tester.pump();

    tester.view.physicalSize = const Size(700, 500);
    await tester.pump();
    expect(tester.getSize(_settings).width, 320);
    expect(scrollable(), same(state));
    expect(state.position.pixels, 40);
    run.release();
    run.expectClean();
    await _finish(tester);
  }, variant: TargetPlatformVariant.only(goldenPlatform));

  testWidgets('הריפודים: ברגיל כמו קודם, ובמצומצם קטנים', (tester) async {
    Future<(double, double)> measure({required bool compact}) async {
      final run = await _pump(
        tester,
        ResponsiveViewport(1366, 768, compact: compact),
      );
      final settings = tester.getRect(_settings);
      final card = tester.getRect(find.byType(PrintingSectionCard).first);
      run.release();
      run.expectClean();
      return (
        card.left - settings.left,
        card.height,
      );
    }

    final regular = await measure(compact: false);
    final compact = await measure(compact: true);
    debugPrint('MEASURE print padding | $regular | $compact');
    expect(regular.$1, 16);
    expect(compact.$1, 8);
    expect(compact.$2, lessThan(regular.$2));
    await _finish(tester);
  }, variant: TargetPlatformVariant.only(goldenPlatform));
}
