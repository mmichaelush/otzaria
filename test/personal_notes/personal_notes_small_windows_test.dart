// מסך ההערות האישיות בחלונות קטנים: קיפול הסרגל לפי הרוחב שלו, צפיפות
// הכרטיסים וחלונית הניווט. כל בדיקה בונה את המסך האמיתי בחלון נתון.
import 'dart:convert';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/library/bloc/library_bloc.dart';
import 'package:otzaria/library/bloc/library_event.dart';
import 'package:otzaria/library/bloc/library_state.dart';
import 'package:otzaria/library/models/library.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/repository/personal_notes_repository.dart';
import 'package:otzaria/personal_notes/search/personal_notes_search.dart';
import 'package:otzaria/personal_notes/view/personal_notes_screen.dart';
import 'package:otzaria/personal_notes/widgets/personal_note_content_view.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/settings/engine/settings_repository.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/layout/app_card.dart';
import 'package:otzaria/widgets/lists/nav_tree_tile.dart';
import 'package:otzaria/widgets/navigation/nav_side_panel.dart';
import 'package:otzaria/widgets/text/otzaria_search_field.dart';

import '../design_system/responsive/responsive_harness.dart';
import '../support/golden_fonts.dart';
import '../test_helpers/memory_cache_provider.dart';
import '../test_helpers/memory_personal_notes_search.dart';

class _LibraryBloc extends MockBloc<LibraryEvent, LibraryState>
    implements LibraryBloc {}

class _Repository extends PersonalNotesRepository {
  _Repository(this.notes);

  final List<PersonalNote> notes;

  @override
  PersonalNotesSearch createSearch() => MemoryPersonalNotesSearch(() => notes);
}

PersonalNote _note(
  int i, {
  String bookId = 'ברכות',
  String? title,
  List<String> tags = const [],
}) {
  final text = List.filled(12, 'תוכן ההערה מספר $i וכל מה שנכתב בה').join(' ');
  return PersonalNote(
    id: '$bookId-$i',
    bookId: bookId,
    lineNumber: i,
    displayTitle: title ?? 'כותרת $i',
    lastKnownLineNumber: null,
    status: PersonalNoteStatus.located,
    content: jsonEncode([
      {'insert': '$text\n'},
    ]),
    contentPlain: text,
    contentFormat: PersonalNoteContentFormat.quillDelta,
    createdAt: DateTime(2025, 1, 1),
    updatedAt: DateTime(2025, 1, 2),
    tags: tags,
  );
}

const _longTitle =
    'כותרת ארוכה מאוד של הערה שנכתבה על ספר ואינה נכנסת בשורה אחת של כרטיס';

final List<PersonalNote> _notes = [
  for (var i = 0; i < 60; i++) _note(i, tags: i == 59 ? const ['תפילה'] : []),
];

/// המסך כמו בחלון האמיתי: עמודת הניווט של האפליקציה לצדו כשהחלון אינו צר.
Widget Function(BuildContext) _screen(
  List<PersonalNote> notes, {
  bool rail = true,
}) => (context) {
  final repository = _Repository(notes);
  return Row(
    children: [
      if (rail)
        SizedBox(
          width: !WindowClass.usesSideNavigationOf(context)
              ? 0
              : AppDensity.of(context).isCompact
              ? LayoutConstraints.navRailWidthCompact
              : LayoutConstraints.navRailWidth,
        ),
      Expanded(child: PersonalNotesManagerScreen(repository: repository)),
    ],
  );
};

Widget _providers(Widget app) {
  final library = _LibraryBloc();
  whenListen(
    library,
    const Stream<LibraryState>.empty(),
    initialState: LibraryState(
      library: Library(categories: []),
      isLoading: false,
      currentCategory: null,
    ),
  );
  return MultiBlocProvider(
    providers: [
      BlocProvider<SettingsBloc>(
        create: (_) => SettingsBloc(repository: SettingsRepository()),
      ),
      BlocProvider<LibraryBloc>.value(value: library),
    ],
    child: app,
  );
}

/// במגע הבדיקה רצה כ-Android, כמו ב-[testResponsive]: מידות שטחי הלחיצה
/// שבערכת הנושא תלויות בפלטפורמה.
TargetPlatformVariant _platform(bool touch) => TargetPlatformVariant.only(
  touch ? TargetPlatform.android : goldenPlatform,
);

ResponsiveRun? _lastRun;

/// כמו [testWidgets]. כשל בגוף הבדיקה מחזיר קודם את מטפל השגיאות המקורי,
/// אחרת flutter_test נתקע במקום לדווח על הכשל.
void _test(
  String description,
  Future<void> Function(WidgetTester) body, {
  bool touch = false,
}) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } on Object {
      _lastRun?.release();
      rethrow;
    }
  }, variant: _platform(touch));
}

Future<ResponsiveRun> _pump(
  WidgetTester tester,
  ResponsiveViewport viewport, {
  List<PersonalNote>? notes,
}) async => _lastRun = await pumpResponsive(
  tester,
  viewport,
  _screen(notes ?? _notes),
  wrapApp: _providers,
);

/// אותו עץ בחלון או בצפיפות אחרים, בלי לבנות את המסך מחדש.
Future<void> _change(WidgetTester tester, ResponsiveViewport viewport) async {
  tester.view.physicalSize = viewport.size;
  await tester.pumpWidget(
    buildResponsiveApp(viewport, _screen(_notes), wrapApp: _providers),
  );
  await tester.pumpAndSettle();
}

final _field = find.byType(OtzariaSearchField);
final _more = find.byTooltip('עוד פעולות');

/// הפעולות שבסרגל. כל אחת חייבת להיות כפתור גלוי או שורה ב"עוד ⋮".
const _actions = [
  'סנן לפי תגית',
  'מיון הערות',
  'סנן לפי תאריך',
  'הערה כללית חדשה',
  'רענן',
  'גיבוי הערות',
  'ייצוא לטקסט',
  'ייצוא לוורד',
  'ייבוא הערות',
];

int _visibleActions(WidgetTester tester) => _actions
    .where((a) => find.byTooltip(a).hitTestable().evaluate().isNotEmpty)
    .length;

double _fieldWidth(WidgetTester tester) => tester.getSize(_field).width;

/// כרטיסי ההערות בלבד, בלי כרטיסי עץ הניווט.
final _cards = find.ancestor(
  of: find.byTooltip('עריכה'),
  matching: find.byType(AppCard),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGoldenFonts();
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  group('הסרגל העליון', () {
    for (final (viewport, minField, minVisible) in const [
      (ResponsiveViewport(1366, 768), 180.0, 9),
      (ResponsiveViewport(1024, 600), 180.0, 9),
      (ResponsiveViewport(960, 1080), 180.0, 9),
      (ResponsiveViewport(800, 600), 180.0, 9),
      (ResponsiveViewport(800, 600, compact: true), 180.0, 9),
      (ResponsiveViewport(600, 900), 180.0, 3),
      (ResponsiveViewport(600, 900, textScale: 1.3), 180.0, 3),
      (ResponsiveViewport(600, 900, textScale: 2), 180.0, 3),
      (ResponsiveViewport(600, 900, touch: true), 180.0, 3),
      (ResponsiveViewport(600, 900, compact: true), 180.0, 5),
      (ResponsiveViewport(360, 800, compact: true), 100.0, 2),
      (ResponsiveViewport(360, 800, touch: true), 100.0, 2),
    ]) {
      _test('שדה רחב וכל הפעולות נגישות @ ${viewport.label}', (
        tester,
      ) async {
        final run = await _pump(tester, viewport);
        final visible = _visibleActions(tester);
        debugPrint(
          'MEASURE bar ${viewport.label}: field '
          '${_fieldWidth(tester).toStringAsFixed(0)}, visible $visible',
        );
        expect(_fieldWidth(tester), greaterThanOrEqualTo(minField));
        expect(visible, greaterThanOrEqualTo(minVisible));
        final missing = [
          for (final a in _actions)
            if (find.byTooltip(a).hitTestable().evaluate().isEmpty) a,
        ];
        if (missing.isNotEmpty) {
          expectVisible(tester, run, _more, name: 'עוד פעולות');
          await tester.tap(_more);
          await tester.pumpAndSettle();
          for (final action in missing) {
            expectVisible(tester, run, find.text(action), name: action);
          }
        }
        run
          ..release()
          ..expectClean();
      }, touch: viewport.touch);
    }

    _test('סינון תגית מתוך "עוד" נפתח בתוך החלון ומסנן', (tester) async {
      final run = await _pump(tester, const ResponsiveViewport(360, 800));
      await tester.tap(_more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('סנן לפי תגית'));
      await tester.pumpAndSettle();
      expectVisible(tester, run, find.text('תפילה'), name: 'תגית בתפריט');
      await tester.tap(find.text('תפילה').first);
      await tester.pumpAndSettle();
      expect(find.text('תגית: תפילה'), findsOneWidget);
      expect(_cards, findsOneWidget);
      run
        ..release()
        ..expectClean();
    });

    _test('הטקסט והפוקוס בשדה נשמרים כשהחלון מצטמצם ומתרחב', (
      tester,
    ) async {
      final run = await _pump(tester, const ResponsiveViewport(1280, 720));
      final input = find.descendant(
        of: _field,
        matching: find.byType(EditableText),
      );
      await tester.enterText(input, 'מספר 1');
      await tester.pumpAndSettle();
      final state = tester.state<EditableTextState>(input);
      for (final (width, height) in const [
        (600.0, 900.0),
        (360.0, 800.0),
        (1280.0, 720.0),
      ]) {
        await _change(
          tester,
          ResponsiveViewport(width, height, compact: width < 600),
        );
        expect(tester.state<EditableTextState>(input), same(state));
        expect(state.textEditingValue.text, 'מספר 1');
        expect(state.widget.focusNode.hasFocus, isTrue);
      }
      run
        ..release()
        ..expectClean();
    });
  });

  group('כרטיסי ההערות', () {
    double firstTop(WidgetTester tester) => tester.getTopLeft(_cards.first).dy;
    double visibleRows(WidgetTester tester, double height) {
      final card = tester.getRect(_cards.first);
      final next = tester.getRect(
        _cards.at(
          List.generate(
            _cards.evaluate().length,
            (i) => i,
          ).firstWhere((i) => tester.getRect(_cards.at(i)).top > card.top),
        ),
      );
      return (height - card.top) / (next.top - card.top);
    }

    for (final (width, height) in const [
      (1366.0, 768.0),
      (1366.0, 500.0),
      (1024.0, 600.0),
      (600.0, 900.0),
    ]) {
      _test('במצומצם נכנסות יותר שורות @ ${width}x$height', (
        tester,
      ) async {
        final run = await _pump(tester, ResponsiveViewport(width, height));
        final regular = visibleRows(tester, height);
        final regularTop = firstTop(tester);
        expect(tester.getSize(_cards.first).height, 170);
        await _change(tester, ResponsiveViewport(width, height, compact: true));
        final compact = visibleRows(tester, height);
        debugPrint(
          'MEASURE cards ${width}x$height: rows '
          '${regular.toStringAsFixed(2)} -> ${compact.toStringAsFixed(2)}, '
          'first card top $regularTop -> ${firstTop(tester)}',
        );
        expect(compact, greaterThan(regular * 1.2));
        run
          ..release()
          ..expectClean();
      });
    }

    for (final compact in const [false, true]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final touch in const [false, true]) {
          final viewport = ResponsiveViewport(
            1024,
            600,
            compact: compact,
            textScale: scale,
            touch: touch,
          );
          _test(
            'כותרת בשתי שורות ותגיות: אין גלישה, התוכן נראה והכפתורים נגישים '
            '@ ${viewport.label}',
            (tester) async {
              final run = await _pump(
                tester,
                viewport,
                notes: [
                  for (var i = 0; i < 3; i++)
                    _note(i, title: _longTitle, tags: ['א']),
                  for (var i = 0; i < 3; i++)
                    _note(i, bookId: 'שבת', title: _longTitle),
                ],
              );
              final card = tester.getRect(_cards.first);
              debugPrint(
                'MEASURE card ${viewport.label}: height ${card.height}',
              );
              for (final name in const ['עריכה', 'פתח ספר בשורה', 'מחיקה']) {
                final button = find.descendant(
                  of: _cards.first,
                  matching: find.byTooltip(name),
                );
                expectVisible(tester, run, button, name: name);
                expectTapTarget(
                  tester,
                  run,
                  find.ancestor(of: button, matching: find.byType(IconButton)),
                  name: name,
                  minSize: touch
                      ? 48
                      : compact
                      ? 28
                      : 32,
                );
                expect(card.contains(tester.getRect(button).topLeft), isTrue);
                expect(
                  tester.getRect(button).bottom,
                  lessThanOrEqualTo(card.bottom),
                );
              }
              final preview = find.descendant(
                of: _cards.first,
                matching: find.byType(ClipRect),
              );
              final previewHeight = preview
                  .evaluate()
                  .map((e) => (e.renderObject! as RenderBox).size.height)
                  .reduce((a, b) => a > b ? a : b);
              debugPrint('MEASURE preview ${viewport.label}: $previewHeight');
              expect(previewHeight, greaterThanOrEqualTo(12 * scale));
              run
                ..release()
                ..expectClean();
            },
            touch: touch,
          );
        }
      }
    }

    for (final scale in const [1.0, 1.3]) {
      _test('במצומצם התוכן נחתך בשורות שלמות, טקסט $scale', (tester) async {
        await _pump(
          tester,
          ResponsiveViewport(1366, 500, compact: true, textScale: scale),
        );
        final content = find
            .descendant(
              of: _cards.first,
              matching: find.byType(PersonalNoteContentView),
            )
            .first;
        final clip = tester.getSize(
          find.ancestor(of: content, matching: find.byType(ClipRect)).first,
        );
        final line = 12 * scale * 1.45;
        expect(clip.height, greaterThanOrEqualTo(line));
        expect(
          clip.height / line,
          moreOrLessEquals(
            (clip.height / line).roundToDouble(),
            epsilon: 0.01,
          ),
        );
      });
    }

    _test('גובה הכרטיס הרגיל במגע לא השתנה', (tester) async {
      final run = await _pump(
        tester,
        const ResponsiveViewport(1024, 600, touch: true),
      );
      expect(tester.getSize(_cards.first).height, 188);
      run
        ..release()
        ..expectClean();
    }, touch: true);

    _test('החלפת צפיפות שומרת את המקום ברשימה ואת מספר הטורים', (
      tester,
    ) async {
      final run = await _pump(tester, const ResponsiveViewport(1366, 700));
      final list = find.ancestor(
        of: _cards.first,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(list.first).position
        ..jumpTo(1900);
      await tester.pumpAndSettle();
      final screen = tester.state(find.byType(PersonalNotesManagerScreen));

      String topNote() {
        final titles = [
          for (final e
              in find.textContaining(RegExp(r'^כותרת \d+$')).evaluate())
            (
              (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
              (e.widget as Text).data!,
            ),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        return titles.firstWhere((t) => t.$1 >= 56).$2;
      }

      int number(String title) => int.parse(title.split(' ').last);
      final before = number(topNote());
      for (final compact in const [true, false]) {
        await _change(tester, ResponsiveViewport(1366, 700, compact: compact));
        final after = number(topNote());
        debugPrint(
          'MEASURE place compact=$compact: note $before -> $after, '
          'offset ${position.pixels}',
        );
        expect(after, closeTo(before, 6));
      }
      expect(
        tester.state(find.byType(PersonalNotesManagerScreen)),
        same(screen),
      );
      run
        ..release()
        ..expectClean();
    });

    _test('עץ הניווט השמור מתעדכן בהחלפת צפיפות', (tester) async {
      final run = await _pump(tester, const ResponsiveViewport(1366, 700));
      EdgeInsetsGeometry? padding() => tester
          .widget<ListView>(
            find.descendant(
              of: find.byType(NavTreeFocusGroup),
              matching: find.byType(ListView),
            ),
          )
          .padding;
      expect(padding(), kNavTreeListPadding);
      await _change(tester, const ResponsiveViewport(1366, 700, compact: true));
      expect(padding(), const EdgeInsets.symmetric(vertical: 4));
      run
        ..release()
        ..expectClean();
    });
  });

  group('חלונית הניווט בפתיחת המסך', () {
    final tree = find.byType(NavTreeFocusGroup);
    final toggle = find.byType(NavPanelToggleButton);
    bool isOpen(WidgetTester tester) =>
        tester.widget<NavSidePanel>(find.byType(NavSidePanel)).isOpen;

    for (final (viewport, open) in const [
      (ResponsiveViewport(1366, 768), true),
      (ResponsiveViewport(800, 600), true),
      (ResponsiveViewport(645, 900), true),
      (ResponsiveViewport(600, 900), false),
      (ResponsiveViewport(600, 900, compact: true), false),
      (ResponsiveViewport(360, 800), false),
      (ResponsiveViewport(360, 800, compact: true), false),
    ]) {
      _test('${open ? 'פתוחה לצד' : 'סגורה, וכל הרוחב להערות'} '
          '@ ${viewport.label}', (tester) async {
        final run = await _pump(tester, viewport);
        expect(isOpen(tester), open);
        final edit = find.byTooltip('עריכה').first;
        // כשאין מקום לצד ההערות החלונית לא מכסה אותן.
        expectVisible(tester, run, edit, name: 'כפתור בכרטיס הראשון');
        expect(edit.hitTestable(), findsOneWidget);
        if (!open) {
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(isOpen(tester), isTrue);
          expect(tree.hitTestable(), findsOneWidget);
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(isOpen(tester), isFalse);
        }
        run
          ..release()
          ..expectClean();
      });
    }

    _test('חלון שנפתח צר והורחב מציג את החלונית, וסגירה ידנית נשמרת', (
      tester,
    ) async {
      final run = await _pump(tester, const ResponsiveViewport(600, 900));
      final screen = tester.state(find.byType(PersonalNotesManagerScreen));
      expect(isOpen(tester), isFalse);
      await _change(tester, const ResponsiveViewport(1366, 768));
      expect(isOpen(tester), isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await _change(tester, const ResponsiveViewport(600, 900));
      await _change(tester, const ResponsiveViewport(1366, 768));
      expect(isOpen(tester), isFalse);
      expect(
        tester.state(find.byType(PersonalNotesManagerScreen)),
        same(screen),
      );
      run
        ..release()
        ..expectClean();
    });
  });
}
