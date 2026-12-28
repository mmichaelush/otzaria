import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/book_common/utils/commentary_plugin_menu_entries.dart';
import 'package:otzaria/book_protection/models/book_protection.dart';
import 'package:otzaria/data/data_providers/book_composite_key.dart';
import 'package:otzaria/data/data_providers/library_provider.dart';
import 'package:otzaria/data/data_providers/library_provider_manager.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/models/link_types.dart';
import 'package:otzaria/models/links.dart';
import 'package:otzaria/plugins/models/plugin_context_menu_item.dart';
import 'package:otzaria/plugins/view/plugin_highlight_frame_overlay.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_bloc.dart';
import 'package:otzaria/text_book/repository/book_notes_repository.dart';
import 'package:otzaria/text_display/models/text_display_profile.dart';
import 'package:otzaria/widgets/commentary/commentary_content.dart';

import '../../helpers/memory_settings_cache.dart';
import '../../test_helpers/plugin_highlight_helpers.dart';
import '../../test_helpers/stub_settings_bloc.dart';

const _lines = {11: 'פירוש ראשון על הפסוק', 12: 'ועוד אמר רבא דבר חשוב'};

class _Provider extends Fake implements LibraryProvider {
  @override
  Future<String> getLinkContent(Link link) async => _lines[link.index2]!;
}

String _painted(WidgetTester tester) {
  final overlay = tester.widget<PluginHighlightFrameOverlay>(
    find.byType(PluginHighlightFrameOverlay),
  );
  final range = overlay.ranges.single;
  return overlay.rangeText!.characters
      .toList()
      .sublist(range.start, range.end)
      .join();
}

void main() {
  final manager = LibraryProviderManager.instance;

  setUpAll(() => Settings.init(cacheProvider: MemorySettingsCache()));

  setUp(() {
    Link.clearContentCache();
    BookNotesRepository.instance
      ..clear()
      ..debugIsDatabaseBook = (title, {categoryId, fileType}) async => false;
    manager.seedMappingsForTesting(
      mapping: <BookCompositeKey, LibraryProvider>{},
      providers: <LibraryProvider>[_Provider()],
    );
  });

  tearDown(() {
    manager.resetForTesting();
    clearTestHighlights();
    Link.clearContentCache();
    BookNotesRepository.instance
      ..debugIsDatabaseBook = null
      ..clear();
  });

  final itemKey = GlobalKey();

  Future<Link> show(WidgetTester tester) async {
    final link = Link(
      heRef: 'רש"י על סוכה, מד., א-ב',
      index1: 1,
      path2: 'רש"י על סוכה',
      index2: 11,
      index2End: 12,
      connectionType: LinkTypes.commentary,
    );
    await tester.runAsync(() => link.content);
    final settings = StubSettingsBloc();
    addTearDown(settings.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<SettingsBloc>.value(
          value: settings,
          child: Scaffold(
            body: SingleChildScrollView(
              child: CommentaryContent(
                key: itemKey,
                link: link,
                fontSize: 18,
                openBookCallback: (_) {},
                displayProfile: TextDisplayProfile.defaults,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return link;
  }

  testWidgets('הדגשה בשורה השנייה של קטע מפרש מצוירת שם', (
    tester,
  ) async {
    setTestHighlight(
      _lines[12]!,
      'אמר רבא',
      bookId: 'רש"י על סוכה',
      section: 11,
    );
    await show(tester);
    expect(_painted(tester), 'אמר רבא');
  });

  testWidgets('הדגשה שנוספה לקטע של כמה שורות מופיעה מיד', (
    tester,
  ) async {
    await show(tester);
    expect(find.byType(PluginHighlightFrameOverlay), findsNothing);

    setTestHighlight(
      _lines[11]!,
      'ראשון',
      bookId: 'רש"י על סוכה',
      section: 10,
    );
    await tester.pump();

    expect(_painted(tester), 'ראשון');
  });

  CommentaryMenuPlace placeOf(
    Link link, {
    String selected = '',
    Offset tapPosition = Offset.zero,
  }) => commentaryListPlace(
    link: link,
    selectedText: selected,
    itemKeys: {'item': itemKey},
    linkKey: (_) => 'item',
    displayProfile: TextDisplayProfile.defaults,
    fontSize: 18,
    tapPosition: tapPosition,
  )!;

  testWidgets('בחירה בקטע נותנת טווח בכל שורה שלו שהיא עוברת בה', (
    tester,
  ) async {
    final link = await show(tester);
    final ranges = placeOf(
      link,
      selected: 'על הפסוק ועוד אמר',
    ).ranges('על הפסוק ועוד אמר')!;
    expect(ranges.map((r) => (r.section, r.range.exactText)), [
      (10, 'על הפסוק'),
      (11, 'ועוד אמר'),
    ]);
  });

  testWidgets('לחיצה על הדגשה בקטע מזהה את השורה ואת ההדגשה', (tester) async {
    setTestHighlight(
      _lines[12]!,
      'אמר רבא',
      bookId: 'רש"י על סוכה',
      section: 11,
    );
    final link = await show(tester);
    final overlay = tester.renderObject<RenderBox>(
      find.byType(PluginHighlightFrameOverlay),
    );
    // השורה השנייה: בתוך ההדגשה, ומתחתה מילים שאינן מודגשות.
    final clicked = <int, List<String>>{};
    for (var x = 2.0; x < overlay.size.width; x += 4) {
      final at = overlay.localToGlobal(Offset(x, overlay.size.height * 0.75));
      placeOf(link, tapPosition: at).clicked().forEach((section, highlights) {
        clicked[section] = [for (final h in highlights) h.highlightId];
      });
    }
    expect(clicked, {
      11: ['h1'],
    });
    final above = overlay.localToGlobal(
      Offset(overlay.size.width - 10, overlay.size.height * 0.25),
    );
    expect(placeOf(link, tapPosition: above).clicked(), isEmpty);
  });

  testWidgets('התוסף מקבל את הטווחים בלחיצה, ורק כשכל הטקסט מותר בהעתקה', (
    tester,
  ) async {
    final link = await show(tester);
    const text = 'אמר רבא';
    Future<Map<String, dynamic>> click(BookProtection protection) async {
      final clicks = <Map<String, dynamic>>[];
      final entries = buildCommentaryPluginMenuEntries(
        target: commentaryTargetForLink(link),
        mainBook: (
          book: TextBook(title: 'סוכה', id: 7),
          currentRef: null,
          sectionIndex: 0,
          pageNumber: null,
        ),
        selectedText: text,
        copyGuard: () async => (protection: protection, segmentCount: 1000),
        menuContext: tester.element(find.byType(CommentaryContent)),
        place: placeOf(link, selected: text),
        records: const [
          (
            'plugin',
            PluginContextMenuItem(
              id: 'mark',
              label: 'סמן',
              contexts: ['reader-commentary-selection'],
              action: {'type': 'storage.set', 'args': <String, Object?>{}},
            ),
          ),
        ],
        selectionActionDispatcher: (_, _, payload) async => clicks.add(payload),
      );
      await tester.runAsync(() async {
        entries.last.onTap!();
        await Future<void>.delayed(Duration.zero);
      });
      return clicks.single['selection'] as Map<String, dynamic>;
    }

    final open = await click(BookProtection.none);
    expect(open['text'], text);
    expect(open['sectionIndex'], 11);
    expect((open['sourceRange'] as Map)['exactText'], text);

    final limited = await click(const BookProtection(level: 1));
    expect(limited['text'], isEmpty);
    expect(limited.containsKey('sourceRange'), isFalse);
    expect(limited.containsKey('sections'), isFalse);
  });
}
