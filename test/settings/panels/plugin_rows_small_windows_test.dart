// ניהול תוספים בחלון קטן: סרגל הבחירה עובר לאייקונים כשכפתורי הטקסט לא נכנסים
// בשורה, ושורת תוסף נמוכה יותר בצפיפות מצומצמת וגדלה עם הטקסט.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/plugins/bloc/plugin_system_bloc.dart';
import 'package:otzaria/plugins/bloc/plugin_system_event.dart';
import 'package:otzaria/plugins/bloc/plugin_system_state.dart';
import 'package:otzaria/plugins/bloc/plugin_updates_cubit.dart';
import 'package:otzaria/plugins/models/installed_plugin.dart';
import 'package:otzaria/plugins/models/plugin_manifest.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_event.dart';
import 'package:otzaria/settings/engine/settings_state.dart';
import 'package:otzaria/settings/panels/tools_management_panel.dart';
import 'package:otzaria/settings/widgets/settings_tab_scroll_view.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';
import '../../test_helpers/memory_cache_provider.dart';

class _FakeSettingsBloc extends Bloc<SettingsEvent, SettingsState>
    implements SettingsBloc {
  _FakeSettingsBloc() : super(SettingsState.initial()) {
    on<SettingsEvent>((event, emit) {});
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakePluginSystemBloc extends Bloc<PluginSystemEvent, PluginSystemState>
    implements PluginSystemBloc {
  _FakePluginSystemBloc(List<InstalledPlugin> plugins)
    : super(PluginSystemLoaded(plugins)) {
    on<PluginSystemEvent>((event, emit) => dispatched.add(event));
  }

  final List<PluginSystemEvent> dispatched = [];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

InstalledPlugin _plugin(int i) {
  const permissions = ['network.access', 'app.run_on_startup'];
  return InstalledPlugin(
    pluginId: 'p$i',
    name: 'תוסף מספר $i',
    version: '1.0.0',
    installPath: '/x/p$i',
    entrypointPath: 'index.html',
    enabled: true,
    pinned: true,
    manifest: PluginManifest.fromJson({
      'schemaVersion': 1,
      'id': 'p$i',
      'name': 'p$i',
      'version': '1.0.0',
      'entrypoint': 'index.html',
      'permissions': permissions,
      'network': {'enabled': true},
      'contributes': {
        'toolTab': {'title': 'p$i'},
      },
    }),
    installedAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

late _FakePluginSystemBloc _plugins;

Future<ResponsiveRun> _pump(
  WidgetTester tester,
  ResponsiveViewport viewport, {
  required PluginSelection selection,
}) async {
  _plugins = _FakePluginSystemBloc([for (var i = 0; i < 12; i++) _plugin(i)]);
  final run = await pumpResponsive(
    tester,
    viewport,
    (_) => Column(
      children: [
        PluginSelectionBar(selection: selection),
        Expanded(
          child: SettingsTabScrollView(
            child: ToolsManagementPanel(selection: selection),
          ),
        ),
      ],
    ),
    wrapApp: (app) => MultiBlocProvider(
      providers: [
        BlocProvider<SettingsBloc>(create: (_) => _FakeSettingsBloc()),
        BlocProvider<PluginSystemBloc>.value(value: _plugins),
        BlocProvider<PluginUpdatesCubit>(create: (_) => PluginUpdatesCubit()),
      ],
      child: app,
    ),
  );
  // כשל ב-expect לפני השחרור תוקע את הבדיקה.
  run.release();
  return run;
}

const _labels = [
  'הסתר',
  'הצמד לניווט',
  'השבת',
  'גישה לרשת',
  'אישור הפעלה ברקע',
  'מחק',
];

final _bar = find.byType(PluginSelectionBar);

Finder _text(String label) =>
    find.descendant(of: _bar, matching: find.text(label));
Finder _icon(String label) =>
    find.descendant(of: _bar, matching: find.byTooltip(label));

/// אזור הלחיצה, כולל התוספת של MaterialTapTargetSize.
Finder _button(String label) => find
    .ancestor(of: _icon(label), matching: find.byType(IconButton))
    .hitTestable();

Set<double> _lines(WidgetTester tester, Finder Function(String) finder) => {
  for (final label in _labels)
    tester.getCenter(finder(label)).dy.roundToDouble(),
};

TargetPlatformVariant _platform({required bool touch}) =>
    TargetPlatformVariant.only(touch ? TargetPlatform.android : goldenPlatform);

void main() {
  setUpAll(() async {
    await loadGoldenFonts();
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  for (final (viewport, icons) in const [
    (ResponsiveViewport(1366, 768), false),
    (ResponsiveViewport(1366, 768, compact: true), false),
    (ResponsiveViewport(1366, 500, compact: true), false),
    (ResponsiveViewport(1366, 768, textScale: 1.3), true),
    (ResponsiveViewport(600, 600), true),
    (ResponsiveViewport(484, 600, compact: true), true),
    (ResponsiveViewport(360, 800, touch: true), true),
    (ResponsiveViewport(360, 800, compact: true, touch: true), true),
    (ResponsiveViewport(360, 800, textScale: 2, touch: true), true),
  ]) {
    testWidgets(
      'סרגל הבחירה ב-$viewport: ${icons ? 'אייקונים' : 'טקסט'} בשורה אחת',
      (tester) async {
        final selection = PluginSelection()
          ..enter()
          ..toggle('p0', selected: true);
        addTearDown(selection.dispose);
        final run = await _pump(tester, viewport, selection: selection);
        debugPrint(
          'MEASURE bar | $viewport | ${tester.getSize(_bar).height}',
        );
        expect(_text('השבת'), icons ? findsNothing : findsOneWidget);
        expect(_lines(tester, icons ? _icon : _text), hasLength(1));
        for (final label in _labels) {
          final action = icons ? _button(label) : _text(label);
          expectVisible(tester, run, action, name: label);
          if (icons) {
            expectTapTarget(
              tester,
              run,
              action,
              name: label,
              minSize: viewport.touch ? 48 : 40,
            );
          }
        }
        await tester.tap(icons ? _button('השבת') : _text('השבת'));
        await tester.pump();
        expect(
          _plugins.dispatched.whereType<DisablePluginRequested>(),
          hasLength(1),
        );
        run.release();
        run.expectClean();
      },
      variant: _platform(touch: viewport.touch),
    );
  }

  testWidgets('המדידה תואמת לפריסה: טקסט מוצג רק כשהוא בשורה אחת', (
    tester,
  ) async {
    final selection = PluginSelection()..enter();
    addTearDown(selection.dispose);
    final run = await _pump(
      tester,
      const ResponsiveViewport(900, 600),
      selection: selection,
    );
    double? narrowestText;
    for (var width = 900.0; width >= 500; width -= 10) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpAndSettle();
      if (_text('השבת').evaluate().isEmpty) continue;
      narrowestText = width;
      expect(_lines(tester, _text), hasLength(1), reason: 'ברוחב $width');
    }
    // ולא מוותרים על הטקסט מוקדם מדי: נשאר פחות מ-20 פנויים.
    tester.view.physicalSize = Size(narrowestText!, 600);
    await tester.pumpAndSettle();
    final row = tester
        .getSize(find.ancestor(of: _text('מחק'), matching: find.byType(Wrap)))
        .width;
    final last = tester.getRect(
      find.ancestor(of: _text('מחק'), matching: find.byType(TextButton)),
    );
    final first = tester.getRect(
      find.ancestor(
        of: _text('הסתר'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(row - (first.right - last.left), lessThan(20));
    run.release();
    run.expectClean();
  }, variant: _platform(touch: false));

  testWidgets('מעבר מטקסט לאייקונים שומר על הפוקוס של הפעולה', (
    tester,
  ) async {
    final selection = PluginSelection()
      ..enter()
      ..toggle('p0', selected: true);
    addTearDown(selection.dispose);
    final run = await _pump(
      tester,
      const ResponsiveViewport(1024, 600),
      selection: selection,
    );
    final focus = Focus.of(tester.element(_text('השבת')))..requestFocus();
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);

    tester.view.physicalSize = const Size(600, 600);
    await tester.pumpAndSettle();
    expect(_icon('השבת'), findsOneWidget);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(focus.context, isNotNull);
    run.release();
    run.expectClean();
  }, variant: _platform(touch: false));

  double rowHeight(WidgetTester tester, {int i = 0}) => tester
      .getSize(
        find
            .ancestor(
              of: find.text('תוסף מספר $i'),
              matching: find.byType(ListTile),
            )
            .first,
      )
      .height;

  for (final touch in const [false, true]) {
    for (final (compact, scale, expected) in const [
      (false, 1.0, 72.0),
      // במגע שורת התגים גבוהה יותר, והתוכן קובע.
      (true, 1.0, 60.0),
      (false, 1.3, null),
      (true, 1.3, null),
      (false, 2.0, null),
      (true, 2.0, null),
    ]) {
      testWidgets(
        'שורת תוסף ${touch ? 'מגע' : 'עכבר'} '
        '${compact ? 'מצומצם' : 'רגיל'} ×$scale',
        (tester) async {
          final selection = PluginSelection();
          addTearDown(selection.dispose);
          final run = await _pump(
            tester,
            ResponsiveViewport(
              1024,
              600,
              compact: compact,
              textScale: scale,
              touch: touch,
            ),
            selection: selection,
          );
          final height = rowHeight(tester);
          debugPrint(
            'MEASURE row | touch=$touch compact=$compact x$scale | $height',
          );
          if (expected != null) {
            expect(height, closeTo(expected, 2));
            if (!compact || !touch) expect(height, expected);
          } else {
            expect(height, greaterThanOrEqualTo(compact ? 60 : 72));
          }
          // התגים בתוך השורה ולא חתוכים.
          final row = tester.getRect(
            find
                .ancestor(
                  of: find.text('תוסף מספר 0'),
                  matching: find.byType(ListTile),
                )
                .first,
          );
          final version = tester.getRect(find.textContaining('1.0.0').first);
          expect(version.bottom, lessThanOrEqualTo(row.bottom));
          expect(
            tester
                .renderObject<RenderParagraph>(find.text('תוסף מספר 0'))
                .didExceedMaxLines,
            isFalse,
          );
          run.release();
          run.expectClean();
        },
        variant: _platform(touch: touch),
      );
    }
  }
}
