// A synthetic book with ground truth kept outside the text. Every
// grapheme and paragraph has an identity that the code under test never sees.
import 'dart:math';

import 'package:characters/characters.dart';
import 'package:flutter/painting.dart';
import 'package:otzaria/book_common/text_anchor/range_anchor_locator.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/services/personal_notes_service.dart';
import 'package:otzaria/personal_notes/storage/personal_notes_database.dart';
import 'package:otzaria/plugins/models/plugin_reader_selection.dart';
import 'package:otzaria/plugins/services/plugin_highlight_registry.dart';
import 'package:otzaria/plugins/services/reader_selection_service.dart';
import 'package:otzaria/text_book/utils/note_inline_render.dart';

int _nextId = 0;

class G {
  G(this.c) : id = _nextId++;
  G.same(this.id, this.c);
  final int id;
  final String c;
}

class Para {
  Para(this.g) : id = _nextId++;
  Para.same(this.id, this.g);
  factory Para.of(String text) => Para([for (final c in text.characters) G(c)]);
  final int id;
  final List<G> g;
  String get text => g.map((x) => x.c).join();

  /// the same text with new identities
  Para twin() => Para.of(text);
}

class Doc {
  Doc(this.paras);
  factory Doc.of(List<String> lines) =>
      Doc([for (final l in lines) Para.of(l)]);
  final List<Para> paras;
  Doc copy() => Doc([...paras]);
  List<String> get lines => [for (final p in paras) p.text];
  String get text => lines.join('\n');
  int indexOf(int paraId) => paras.indexWhere((p) => p.id == paraId);
}

/// What the user marked: identities only.
class Target {
  Target.words(Para para, int from, int to)
    : ids = [for (final x in para.g.sublist(from, to)) x.id],
      paraIds = [para.id];
  Target.lines(List<Para> paras)
    : ids = [
        for (final p in paras)
          for (final x in p.g) x.id,
      ],
      paraIds = [for (final p in paras) p.id],
      lines = true;
  final List<int> ids;
  final List<int> paraIds;
  bool lines = false;
}

class FakeNotesDb implements PersonalNotesDatabase {
  final rows = <String, PersonalNote>{};
  int writes = 0;

  @override
  Future<List<PersonalNote>> loadNotes(String bookId) async =>
      rows.values.where((n) => n.bookId == bookId).toList();
  @override
  Future<void> insertNote(PersonalNote n) async => rows[n.id] = n;
  @override
  Future<void> updateNoteContent(PersonalNote note) => updateNote(note);

  @override
  Future<void> updateNotePlace(PersonalNote note) => updateNote(note);

  @override
  Future<void> updateNote(PersonalNote n) async => rows[n.id] = n;
  @override
  Future<PersonalNote?> getNote(String id) async => rows[id];

  @override
  Future<Set<String>> updateNoteLocations(
    List<({PersonalNote was, PersonalNote now})> located,
  ) async {
    for (final (was: _, :now) in located) {
      rows[now.id] = now;
      writes++;
    }
    return const {};
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// What the user sees after an update.
class Seen {
  const Seen({
    required this.painted,
    this.clicked = const {},
    this.navigatesTo,
    this.located = false,
    this.status = '',
  });

  /// identities of the painted graphemes
  final Set<int> painted;

  /// record ids a click on the painted text opens
  final Set<String> clicked;

  /// identity of the paragraph that opening the record from the list goes to
  final int? navigatesTo;
  final bool located;
  final String status;
}

abstract class Consumer {
  String get name;

  /// false when the consumer cannot represent [target]
  Future<bool> create(Doc doc, Target target);
  Future<Seen> see(Doc doc);

  /// nothing kept in memory survives
  Future<void> restart() async {}
  void dispose() {}
}

PluginTextRangeAnchor sourceAnchor(String line, int from, int to) =>
    const ReaderSelectionService().buildRangeAnchor(
      text: line,
      startGrapheme: from,
      endGrapheme: to,
      layer: 'source',
      sourceTextHash: RangeAnchorText.hashOf(line),
    )!;

final _noteLink = RegExp(
  r'<a href="otzaria://note\?([^"]*)"[^>]*>(.*?)</a>',
  dotAll: true,
);

class NoteConsumer extends Consumer {
  @override
  String get name => 'note';
  final db = FakeNotesDb();
  late PersonalNotesService service = PersonalNotesService(
    database: db,
    random: Random(1),
  );
  static const book = 'ספר בדיקה';

  @override
  Future<void> restart() async =>
      service = PersonalNotesService(database: db, random: Random(2));

  @override
  Future<bool> create(Doc doc, Target t) async {
    final first = doc.indexOf(t.paraIds.first);
    final last = doc.indexOf(t.paraIds.last);
    final para = doc.paras[first];
    if (t.lines) {
      await service.createNote(
        bookId: book,
        bookContent: doc.text,
        lineNumber: first + 1,
        endLineNumber: last > first ? last + 1 : null,
        content: 'תוכן',
        contentPlain: 'תוכן',
        contentFormat: PersonalNoteContentFormat.plain,
        tags: const ['תג'],
      );
      return true;
    }
    final from = para.g.indexWhere((x) => x.id == t.ids.first);
    final before = para.g.take(from).map((x) => x.c).join();
    final text = para.g.skip(from).take(t.ids.length).map((x) => x.c).join();
    try {
      await service.createNote(
        bookId: book,
        bookContent: doc.text,
        lineNumber: first + 1,
        content: 'תוכן',
        contentPlain: 'תוכן',
        contentFormat: PersonalNoteContentFormat.plain,
        tags: const ['תג'],
        selectedText: text,
        requireWordAnchor: true,
        sourceSelectedText: text,
        sourceSelectionOffset: before.length,
      );
      return true;
    } on ArgumentError {
      return false;
    }
  }

  PersonalNote get note => db.rows.values.single;

  @override
  Future<Seen> see(Doc doc) async {
    final notes = await service.loadNotes(bookId: book, bookContent: doc.text);
    final note = notes.single;
    final painted = <int>{};
    final clicked = <String>{};
    final lines = doc.lines;
    for (var i = 0; i < lines.length; i++) {
      if (!note.coversLine(i + 1)) continue;
      final html = buildAnnotatedLineHtml(
        rawLine: lines[i],
        sourceLine: lines[i],
        sourceLines: [lines[i]],
        notesForLine: [note],
        lineIndex0: i,
        underlineColor: const Color(0xff000000),
      );
      // plain lines: everything outside the note link is the text itself
      final parts = html.splitMapJoin(
        _noteLink,
        onMatch: (m) {
          for (final id in Uri.splitQueryString(m[1]!).entries) {
            if (id.key == 'id') clicked.add(id.value);
          }
          return '\u0001${m[2]}\u0002';
        },
      );
      var on = false;
      var at = 0;
      for (final c in parts.characters) {
        if (c.startsWith('\u0001') || c.startsWith('\u0002')) {
          on = c.startsWith('\u0001');
          continue;
        }
        if (on) painted.add(doc.paras[i].g[at].id);
        at++;
      }
    }
    return Seen(
      painted: painted,
      clicked: clicked,
      navigatesTo: note.hasLocation && note.lineNumber! <= doc.paras.length
          ? doc.paras[note.lineNumber! - 1].id
          : null,
      located: note.hasLocation,
      status: note.status.name,
    );
  }
}

class PluginConsumer extends Consumer {
  @override
  String get name => 'plugin';
  static int _n = 0;
  final owner = 'qa.plugin.${_n++}';
  final registry = PluginHighlightRegistry.instance;
  static const book = 'ספר תוסף';
  int section = 0;
  Map<String, dynamic>? stored;

  @override
  void dispose() => registry.removePlugin(owner);

  @override
  Future<void> restart() async {
    // the plugin keeps its own record and registers it again
    registry.removePlugin(owner);
    _register();
  }

  void _register() => registry.setHighlight(
    ownerPluginId: owner,
    payload: {
      'highlightId': 'h1',
      'bookId': book,
      'sectionIndex': section,
      'range': stored,
      'style': {'backgroundColor': '#ffff00'},
    },
  );

  @override
  Future<bool> create(Doc doc, Target t) async {
    if (t.paraIds.length > 1) return false;
    section = doc.indexOf(t.paraIds.single);
    final para = doc.paras[section];
    if (para.g.isEmpty) return false;
    final from = para.g.indexWhere((x) => x.id == t.ids.first);
    stored = sourceAnchor(para.text, from, from + t.ids.length).toJson();
    _register();
    return true;
  }

  @override
  Future<Seen> see(Doc doc) async {
    if (section < doc.paras.length) {
      registry.reanchorSection(
        bookId: book,
        sectionIndex: section,
        sourceText: doc.paras[section].text,
      );
    }
    final all = registry.getHighlights(
      ownerPluginId: owner,
      includeStale: true,
    );
    final painted = <int>{};
    final active = registry.getAllHighlights(
      bookId: book,
      sectionIndex: section,
    );
    if (section < doc.paras.length) {
      for (final h in active.where((h) => h.ownerPluginId == owner)) {
        final g = doc.paras[section].g;
        for (var i = h.range.start.grapheme; i < h.range.end.grapheme; i++) {
          if (i < g.length) painted.add(g[i].id);
        }
      }
    }
    return Seen(
      painted: painted,
      clicked: {
        for (final h in active)
          if (h.ownerPluginId == owner) h.highlightId,
      },
      navigatesTo: all.single.status == 'active' && section < doc.paras.length
          ? doc.paras[section].id
          : null,
      located: all.single.status == 'active',
      status: all.single.status,
    );
  }
}

/// How what is seen compares with what was marked.
enum Verdict {
  exact,

  /// nothing painted, and the text alone does not say where the mark belongs
  hiddenJustified,

  /// nothing painted although unchanged evidence points to one place
  missed,
  wrongTarget,
  tooWide,
  tooNarrow,

  /// painted on a copy that nothing in the text tells from the original: the
  /// same paragraph between the same neighbours, as if the book had not changed
  indistinguishable,

  /// painted on a full letter-for-letter copy of the marked paragraph, while
  /// the original itself was edited, moved away or emptied
  wrongCopy,

  /// not painted, but the list points to a paragraph that is not the original
  wrongLine,

  /// the consumer has no way to represent this (a plugin mark lives in one
  /// section of the book)
  unsupported,
}

const int kContext = 24;

/// The text around the target, with the paragraph's edges visible.
String? _signature(Doc doc, Target t) {
  if (t.lines) {
    final at = [for (final id in t.paraIds) doc.indexOf(id)];
    if (at.any((i) => i < 0)) return null;
    for (var k = 1; k < at.length; k++) {
      if (at[k] != at[k - 1] + 1) return null;
    }
    // every marked grapheme is there and nothing was added
    final now = [
      for (final i in at)
        for (final x in doc.paras[i].g) x.id,
    ];
    if (now.length != t.ids.length) return null;
    for (var k = 0; k < now.length; k++) {
      if (now[k] != t.ids[k]) return null;
    }
    return '\n${[for (final i in at) doc.paras[i].text].join('\n')}\n';
  }
  for (final p in doc.paras) {
    final from = p.g.indexWhere((x) => x.id == t.ids.first);
    if (from < 0) continue;
    if (from + t.ids.length > p.g.length) return null;
    for (var k = 0; k < t.ids.length; k++) {
      if (p.g[from + k].id != t.ids[k]) return null;
    }
    final to = from + t.ids.length;
    final a = max(0, from - kContext), b = min(p.g.length, to + kContext);
    return '${a == 0 ? '\n' : ''}'
        '${p.g.sublist(a, b).map((x) => x.c).join()}'
        '${b == p.g.length ? '\n' : ''}';
  }
  return null;
}

int _count(String text, String part) {
  var n = 0;
  for (var at = text.indexOf(part); at >= 0; at = text.indexOf(part, at + 1)) {
    n++;
  }
  return n;
}

int? homeOf(Doc doc, Target t) {
  for (var i = 0; i < doc.paras.length; i++) {
    if (doc.paras[i].g.any((x) => x.id == t.ids.first)) return i;
  }
  return null;
}

/// Whether unchanged evidence singles out the original place: decided from the
/// identities, not from the code under test.
bool recoverable(Doc was, Doc now, Target t, {required bool plugin}) {
  final before = _signature(was, t), after = _signature(now, t);
  if (before == null || before != after) return false;
  final home = homeOf(was, t)!, here = homeOf(now, t)!;
  if (plugin) {
    return home == here && _count('\n${now.paras[here].text}\n', after!) == 1;
  }
  // the paragraph itself was edited and nothing around it is left: the sentence
  // alone can be a quotation, and the report asks to hold back (T16)
  final near = <String>{
    for (var i = max(0, home - 3); i < min(was.paras.length, home + 4); i++)
      if (i != home) was.paras[i].text,
  }..remove('');
  final around3 = [
    for (var i = max(0, here - 3); i < min(now.paras.length, here + 4); i++)
      if (i != here) now.paras[i].text,
  ];
  if (!t.lines &&
      now.paras[here].text != was.paras[home].text &&
      !around3.any(near.contains)) {
    return false;
  }
  final wasBook = '\n${was.text}\n', nowBook = '\n${now.text}\n';
  if (_count(wasBook, before) == 1 && _count(nowBook, after!) == 1) return true;
  // several alike: only the neighbours can tell, and only when the nearest
  // ones are still there and no other copy sits between the same ones
  final span = t.lines ? t.paraIds.length : 1;
  String around(Doc d, int first) => neighbours(d, first, span);
  final mine = around(was, home);
  if (around(now, here) != mine) return false;
  var alike = 0;
  for (var i = 0; i + span <= now.paras.length; i++) {
    final block =
        '\n${[
          for (var k = i; k < i + span; k++) now.paras[k].text,
        ].join('\n')}\n';
    if (block.contains(after!) && around(now, i) == mine) alike++;
  }
  return alike == 1 &&
      _count('\n${now.paras[here].text}\n', t.lines ? after! : after!) <= 1;
}

Verdict judge(Doc was, Doc now, Target t, Seen seen, {required bool plugin}) {
  final verdict = _judge(was, now, t, seen, plugin: plugin);
  if (verdict != Verdict.wrongTarget) return verdict;
  // the painted text in the place where the unchanged book had the mark
  final home = homeOf(was, t)!;
  final span = t.paraIds.length;
  for (var i = 0; i + span <= now.paras.length; i++) {
    final painted = [
      for (var k = 0; k < span; k++)
        for (final (at, x) in now.paras[i + k].g.indexed)
          if (seen.painted.contains(x.id)) (k, at),
    ];
    if (painted.length != seen.painted.length) continue;
    final marked = [
      for (var k = 0; k < span; k++)
        for (final (at, x) in was.paras[home + k].g.indexed)
          if (t.ids.contains(x.id)) (k, at),
    ];
    final same =
        painted.length == marked.length &&
        painted.indexed.every((p) => p.$2 == marked[p.$1]) &&
        [
          for (var k = 0; k < span; k++)
            now.paras[i + k].text == was.paras[home + k].text ||
                homeOf(now, t) != null &&
                    homeOf(now, t)! + k < now.paras.length &&
                    now.paras[i + k].text ==
                        now.paras[homeOf(now, t)! + k].text,
        ].every((x) => x) &&
        (plugin || neighbours(now, i, span) == neighbours(was, home, span));
    if (same) return Verdict.indistinguishable;
    final whole = [
      for (var k = 0; k < span; k++)
        now.paras[i + k].text == was.paras[home + k].text,
    ].every((x) => x);
    if (!whole) continue;
    // two identical neighbours, one of which moved; or a line that was emptied
    // while its copy appeared elsewhere: the text is that of a plain move
    final beside = neighbours(was, home, span).split('\n\n');
    final here = homeOf(now, t);
    final emptied =
        here == null &&
        !now.paras.any(
          (p) => t.paraIds.contains(p.id) && p.text.trim().isNotEmpty,
        );
    return beside.contains(was.paras[home].text) || emptied
        ? Verdict.indistinguishable
        : Verdict.wrongCopy;
  }
  return verdict;
}

/// The nearest paragraphs with text on both sides.
String neighbours(Doc d, int first, int span) {
  String near(int from, int step) {
    for (var i = from; i >= 0 && i < d.paras.length; i += step) {
      if (d.paras[i].text.trim().isNotEmpty) return d.paras[i].text;
    }
    return '\u0000';
  }

  return '${near(first - 1, -1)}\n\n${near(first + span, 1)}';
}

Verdict _judge(Doc was, Doc now, Target t, Seen seen, {required bool plugin}) {
  final marked = t.ids.toSet();
  final home = homeOf(now, t);
  if (seen.painted.isEmpty) {
    if (plugin && homeOf(was, t) != home) return Verdict.unsupported;
    if (recoverable(was, now, t, plugin: plugin)) return Verdict.missed;
    final to = seen.navigatesTo;
    if (to != null && !t.paraIds.contains(to)) {
      // a split leaves part of the paragraph under a new identity
      final p = now.paras[now.indexOf(to)];
      if (!p.g.any((x) => marked.contains(x.id)) &&
          !was.paras[homeOf(was, t)!].g.any(
            (x) => p.g.any((y) => y.id == x.id),
          )) {
        return Verdict.wrongLine;
      }
    }
    return Verdict.hiddenJustified;
  }
  if (t.lines) {
    // a line note follows the paragraph, with whatever was added inside it
    final foreign = seen.painted.difference(marked);
    final other = foreign.where(
      (id) => !now.paras.any(
        (p) => t.paraIds.contains(p.id) && p.g.any((x) => x.id == id),
      ),
    );
    if (other.isNotEmpty) {
      return seen.painted.intersection(marked).isEmpty
          ? Verdict.wrongTarget
          : Verdict.tooWide;
    }
    final present = {
      for (final p in now.paras)
        for (final x in p.g)
          if (marked.contains(x.id)) x.id,
    };
    return seen.painted.containsAll(present)
        ? Verdict.exact
        : Verdict.tooNarrow;
  }
  if (seen.painted.intersection(marked).isEmpty) return Verdict.wrongTarget;
  if (seen.painted.difference(marked).isNotEmpty) return Verdict.tooWide;
  final left = {
    for (final p in now.paras)
      for (final x in p.g)
        if (marked.contains(x.id)) x.id,
  };
  return seen.painted.length == left.length ? Verdict.exact : Verdict.tooNarrow;
}
