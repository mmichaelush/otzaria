// ראש חלונית ההערות והאריחים שמתחתיו במצומצם, בחלונית ברוחב אמיתי.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/personal_notes/bloc/personal_notes_bloc.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/widgets/note_tile.dart';
import 'package:otzaria/personal_notes/widgets/notes_search_header.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';
import '../../test_helpers/memory_cache_provider.dart';
import '../../test_helpers/stub_personal_notes_bloc.dart';

PersonalNote _note(int i) => PersonalNote(
  id: 'note-$i',
  bookId: 'ספר',
  lineNumber: i,
  displayTitle: 'הערה $i',
  lastKnownLineNumber: i,
  status: PersonalNoteStatus.located,
  content: 'תוכן',
  contentPlain: 'תוכן',
  contentFormat: PersonalNoteContentFormat.plain,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Widget Function(BuildContext) _pane(double width) =>
    (context) => Align(
      alignment: AlignmentDirectional.topStart,
      child: SizedBox(
        width: width,
        child: Column(
          children: [
            const NotesSearchHeader(bookId: 'ספר', visibleLineIndices: [0, 1]),
            Expanded(
              child: ListView(
                children: [
                  for (var i = 1; i <= 3; i++)
                    NoteTile(
                      key: ValueKey(i),
                      note: _note(i),
                      defaultExpanded: false,
                      bookId: 'ספר',
                      linkableNotes: const [],
                      onSave: (_) {},
                      onDelete: () {},
                      onLinkTap: (_) {},
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

typedef _Heights = ({double header, double tile});

Future<_Heights> _measure(
  WidgetTester tester,
  ResponsiveViewport viewport,
  double width,
) async {
  final bloc = StubPersonalNotesBloc();
  addTearDown(bloc.close);
  final run = await pumpResponsive(
    tester,
    viewport,
    _pane(width),
    wrapApp: (app) =>
        BlocProvider<PersonalNotesBloc>.value(value: bloc, child: app),
  );
  final heights = (
    header: tester.getSize(find.byType(NotesSearchHeader)).height,
    tile: tester.getSize(find.byType(NoteTile).first).height,
  );
  final tapHeight = tester
      .getSize(
        find
            .descendant(
              of: find.byType(NoteTile).first,
              matching: find.byType(InkWell),
            )
            .first,
      )
      .height;
  final sizes = [
    for (final name in const ['עריכה', 'מחיקה', 'פתח'])
      tester.getSize(
        find.ancestor(
          of: find.byTooltip(name).first,
          matching: find.byType(IconButton),
        ),
      ),
  ];
  run
    ..release()
    ..expectClean();
  // הכותרת כולה נלחצת (§2.5.6).
  expect(tapHeight, greaterThanOrEqualTo(viewport.touch ? 48 : 40));
  debugPrint('MEASURE pane ${viewport.label} w=$width: $heights $sizes');
  if (viewport.touch) {
    for (final size in sizes) {
      expect(size.shortestSide, greaterThanOrEqualTo(48));
    }
  }
  return heights;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGoldenFonts();
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  for (final touch in const [false, true]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets(
        'במצומצם הראש והאריחים נמוכים יותר, בלי גלישה '
        '@ x$scale${touch ? ' מגע' : ''}',
        (tester) async {
          Future<_Heights> at(bool compact) => _measure(
            tester,
            ResponsiveViewport(
              1366,
              500,
              compact: compact,
              textScale: scale,
              touch: touch,
            ),
            250,
          );
          final regular = await at(false);
          final compact = await at(true);
          expect(regular.header - compact.header, greaterThanOrEqualTo(12));
          expect(regular.tile - compact.tile, greaterThanOrEqualTo(12));
        },
        variant: TargetPlatformVariant.only(
          touch ? TargetPlatform.android : goldenPlatform,
        ),
      );
    }
  }

  testWidgets('ברגיל הריפודים לא השתנו', (tester) async {
    await _measure(tester, const ResponsiveViewport(1366, 768), 250);
    Finder padding(Finder inside, EdgeInsetsGeometry value) => find.descendant(
      of: inside,
      matching: find.byWidgetPredicate(
        (w) => w is Padding && w.padding == value,
      ),
    );
    expect(
      padding(find.byType(NotesSearchHeader), const EdgeInsets.all(8)),
      findsWidgets,
    );
    final tile = find.byType(NoteTile).first;
    expect(
      padding(tile, const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
      findsOneWidget,
    );
    expect(padding(tile, const EdgeInsets.all(8)), findsOneWidget);
  }, variant: TargetPlatformVariant.only(goldenPlatform));
}
