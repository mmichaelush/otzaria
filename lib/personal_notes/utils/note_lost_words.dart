import 'package:otzaria/book_common/selection/selected_text_restore.dart';
import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/anchor_paragraphs.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/utils/note_text_utils.dart';
import 'package:otzaria/personal_notes/utils/personal_note_source_selection.dart';
import 'package:otzaria/utils/text/text_manipulation.dart'
    show HolyNameStyle, stripHtmlIfNeeded;
import 'package:otzaria/widgets/smart_text/render_settings.dart';

/// המילים בשורה [line] (מ-0): [text] ב-[offset] של השורה בלי HTML. [text]
/// null — לא ודאי איפה הן.
typedef LostNoteWords = ({int line, String? text, int offset});

/// הערה שנכתבה על מילים ונשמרה על כל השורה, כי המילים לא אותרו בזמן השמירה.
/// הן נשארו בכותרת שלה, שבהערת שורה היא תחילת השורה. null — הערת שורה.
LostNoteWords? findLostNoteWords(
  PersonalNote note,
  AnchorParagraphs paragraphs, {
  required String bookTitle,
}) {
  final title = note.displayTitle?.trim() ?? '';
  final line = (note.lineNumber ?? note.lastKnownLineNumber ?? 0) - 1;
  if (title.isEmpty ||
      note.isWordAnchored ||
      note.isBookNote ||
      note.pdfAnchor != null ||
      note.endLineNumber != null ||
      line < 0 ||
      line >= paragraphs.length) {
    return null;
  }
  final query = AnchorQuery(
    before: '',
    text: title,
    after: '',
    atStart: true,
    atEnd: true,
  );
  if (query.needle.isEmpty) return null;
  bool isTitleOf(String text) =>
      title == extractDisplayTextFromLine(text) ||
      title == extractDisplayTextFromLine(text, excludeBookTitle: bookTitle);
  bool isNear(int i) => (i - line).abs() <= anchorNearWindow;
  // הערת שורה שהשורה שלה במקומה או זזה מעט.
  for (var i = line - anchorNearWindow; i <= line + anchorNearWindow; i++) {
    if (i >= 0 && i < paragraphs.length && isTitleOf(paragraphs.lines[i])) {
      return null;
    }
  }

  final uncertain = (line: line, text: null, offset: 0);
  LostNoteWords? placeIn(int at) {
    final source = stripHtmlIfNeeded(paragraphs.lines[at]);
    final letters = AnchorLetters.ofHtml(source, plainText: true);
    final found = anchorCandidates(letters, query);
    if (found.isEmpty) return null;
    // כותרת באורך מלא יכולה להיות תחילת השורה מלפני שהטקסט שלפניה השתנה.
    if (found.any(
      (c) =>
          title.split(_spaces).length >= displayTitleWords &&
          isTitleOf(source.substring(letters.starts[c.first])),
    )) {
      return null;
    }
    if (found.length > 1) return uncertain;
    final start = letters.starts[found.single.first];
    return (
      line: at,
      text: source.substring(start, letters.ends[found.single.last - 1]),
      offset: start,
    );
  }

  if (anchorCandidates(paragraphs.letters(line), query).isNotEmpty) {
    return placeIn(line);
  }
  final shown = _withHolyNames(paragraphs.lines[line], query);
  if (shown != null) {
    final words = shown.words;
    return words == null
        ? uncertain
        : (line: line, text: words.text, offset: words.offset);
  }
  // הבחירה הייתה בשורה אחרת של קטע מפרש. בלי הקשר, רק מקום יחיד בספר ודאי.
  final needle = String.fromCharCodes(query.needle);
  final elsewhere = [
    for (final i in paragraphs.linesContaining(needle))
      if (anchorCandidates(paragraphs.letters(i), query).isNotEmpty) i,
  ];
  if (!elsewhere.any(isNear)) return null;
  return elsewhere.length > 1 ? uncertain : placeIn(elsewhere.single);
}

/// המילים כפי שהוצגו עם שם קודש מוחלף. `words` null — הן מוצגות כמה פעמים.
({({String text, int offset})? words})? _withHolyNames(
  String rawLine,
  AnchorQuery query,
) {
  for (final style in HolyNameStyle.values) {
    final settings = RenderSettings(
      removeNikud: true,
      removeTeamim: true,
      replaceHolyNames: true,
      holyNameStyle: style,
    );
    final display = renderSelectionLine(rawText: rawLine, settings: settings);
    final letters = AnchorLetters.ofHtml(display, plainText: true);
    final found = anchorCandidates(letters, query);
    if (found.isEmpty) continue;
    if (found.length > 1) return (words: null);
    final start = letters.starts[found.single.first];
    return (
      words: mapPersonalNoteSourceSelection(
        bookId: '',
        lineIndex: 0,
        rawLine: rawLine,
        settings: settings,
        selectedText: display.substring(
          start,
          letters.ends[found.single.last - 1],
        ),
        startHint: start,
      ),
    );
  }
  return null;
}

final RegExp _spaces = RegExp(r'\s+');
