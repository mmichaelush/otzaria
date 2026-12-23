// שורת קיצור בחלון צר: השדה נשאר לצד הכותרת עד 440 ולא עד 620, והריפוד לפי
// הצפיפות. מ-620 ומעלה ברגיל — בלי שינוי.
import 'package:bloc_test/bloc_test.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/shortcuts/view/shortcut_dropdown_tile.dart';
import 'package:otzaria/widgets/misc/app_menu_exports.dart';

import '../design_system/responsive/responsive_harness.dart';
import '../helpers/memory_settings_cache.dart';
import '../support/golden_fonts.dart';

class _MockSettingsBloc extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

const _title = 'פתיחת חלון חיפוש בספרייה';

Finder get _tile => find.byType(ShortcutDropDownTile);
Finder get _field => find.byType(AppDropdownField<String>);

Future<ResponsiveRun> _pump(
  WidgetTester tester,
  ResponsiveViewport viewport, {
  required double width,
}) async {
  final bloc = _MockSettingsBloc();
  whenListen(
    bloc,
    const Stream<SettingsState>.empty(),
    initialState: SettingsState.initial(),
  );
  final run = await pumpResponsive(
    tester,
    viewport,
    (_) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: width,
        child: const SingleChildScrollView(
          child: ShortcutDropDownTile(
            settingKey: 'key-shortcut-search-current-window',
            title: _title,
            selected: 'ctrl+f',
            leading: Icon(FluentIcons.search_24_regular),
            allShortcuts: {'ctrl+f': 'Ctrl+F'},
          ),
        ),
      ),
    ),
    wrapApp: (app) => BlocProvider<SettingsBloc>.value(value: bloc, child: app),
  );
  // כשל ב-expect לפני השחרור תוקע את הבדיקה.
  run.release();
  return run;
}

bool _oneRow(WidgetTester tester) =>
    tester.getRect(_field).top < tester.getRect(find.text(_title)).bottom;

void main() {
  setUpAll(loadGoldenFonts);
  setUp(() => Settings.init(cacheProvider: MemorySettingsCache()));

  for (final (width, scale, touch, oneRow) in const [
    (700.0, 1.0, false, true),
    (484.0, 1.0, false, true),
    (484.0, 1.0, true, true),
    (440.0, 1.0, false, true),
    (439.0, 1.0, false, false),
    (358.0, 1.0, true, false),
    (500.0, 1.3, false, false),
    (600.0, 1.3, false, true),
    (700.0, 2.0, false, true),
    (358.0, 2.0, true, false),
  ]) {
    for (final compact in const [false, true]) {
      // המקום הפנימי: בלי ריפוד השורה (16 או 12 מכל צד).
      final tileWidth = width + (compact ? 24 : 32);
      testWidgets(
        '$width ×$scale ${touch ? 'מגע' : 'עכבר'} '
        '${compact ? 'מצומצם' : 'רגיל'}: ${oneRow ? 'שורה' : 'זה מתחת לזה'}',
        (tester) async {
          final run = await _pump(
            tester,
            ResponsiveViewport(
              800,
              600,
              textScale: scale,
              compact: compact,
              touch: touch,
            ),
            width: tileWidth,
          );
          final height = tester.getSize(_tile).height;
          debugPrint(
            'MEASURE shortcut | $width x$scale touch=$touch '
            'compact=$compact | $height | ${tester.getRect(_field)}',
          );
          expect(_oneRow(tester), oneRow);
          expect(height, greaterThanOrEqualTo(touch ? 48 : 40));
          expectVisible(tester, run, _field, name: 'שדה הקיצור');
          expectNoClippedText(tester, run, within: find.text(_title));
          // הכותרת לא נדחסת לטור צר ליד השדה.
          if (scale == 1) {
            expect(
              tester.getSize(find.text(_title)).height,
              lessThan(50),
              reason: 'לא יותר משתי שורות',
            );
          }
          run.release();
          run.expectClean();
        },
        variant: TargetPlatformVariant.only(
          touch ? TargetPlatform.android : goldenPlatform,
        ),
      );
    }
  }

  testWidgets('מעבר הסף שומר על השדה ועל הפוקוס שלו', (tester) async {
    Future<void> at(double width) async {
      final run = await _pump(
        tester,
        const ResponsiveViewport(800, 600),
        width: width,
      );
      run.release();
      run.expectClean();
    }

    await at(600);
    final state = tester.state(_field);
    final focus = Focus.of(
      tester.element(
        find.descendant(of: _field, matching: find.byType(Text)).first,
      ),
    )..requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(_oneRow(tester), isTrue);

    await at(400);
    expect(_oneRow(tester), isFalse);
    expect(tester.state(_field), same(state));
    expect(focus.hasFocus, isTrue);
  }, variant: TargetPlatformVariant.only(goldenPlatform));
}
