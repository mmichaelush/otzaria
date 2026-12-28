import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/anchor_paragraphs.dart';
import 'package:otzaria/book_common/text_anchor/paragraph_evidence.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/utils/note_anchor_utils.dart';
import 'package:otzaria/personal_notes/utils/note_text_utils.dart';

/// מיקום הערות מול טקסט הספר. חישוב בלבד: העוגן שנשמר אינו משתנה, ורק המיקום
/// נגזר ממנו. מקום שאינו ודאי אינו מיקום, וההערה נשארת ברשימה.
class NoteLocator {
  NoteLocator(this.paragraphs, {required this.bookTitle});

  final AnchorParagraphs paragraphs;

  /// מילות שם הספר אינן נכללות בכותרת של הערת שורה.
  final String bookTitle;

  /// [note] במקומה בספר, או בלי מיקום. ספר בלי טקסט (PDF), הערת ספר ונקודה
  /// ב-PDF אינם תלויים בשורות.
  PersonalNote locate(PersonalNote note) {
    if (paragraphs.length == 0 || note.pdfAnchor != null || note.isBookNote) {
      return note;
    }
    final saved = note.lineNumber ?? note.lastKnownLineNumber;
    if (saved == null) return note;
    final at = saved >= 1 && saved <= paragraphs.length ? saved - 1 : null;
    if (note.evidence case final evidence?) {
      final span = (note.endLineNumber ?? saved) - saved + 1;
      // ראיה של עוגן אחר, או של מספר שורות אחר, אינה מעידה על ההערה.
      if (evidence.key != _keyOf(note) ||
          note.hasLocation && evidence.span != span) {
        return locate(note.withoutEvidence());
      }
      final place = paragraphs.placeOf(
        evidence,
        at: at,
        byText: () => _linesByText(note, at),
      );
      return place == null ||
              !note.isWordAnchored && paragraphs.isReshaped(evidence, place)
          ? _missing(note)
          : _at(note, place);
    }
    return note.isWordAnchored ? _words(note, at) : _lines(note, at);
  }

  /// הפסקאות שהטקסט של [note] כתוב בהן עם ההקשר שלו: גם פסקה שנערכה במקום אחר.
  Iterable<int> _linesByText(PersonalNote note, int? at) {
    final query = noteWordsQuery(note);
    if (query != null) {
      final here =
          at != null &&
          query.needle.length + query.contextLength >= anchorContextNeeded &&
          locateNoteWords(note, paragraphs.lines[at]) != null;
      return {
        if (here) at,
        for (final place in paragraphs.placesOf(query)) place.line,
        ...paragraphs.linesAround(query),
      };
    }
    if (note.isWordAnchored) return _punctuationPlaces(note, at);
    final title = AnchorLetters.ofText(note.displayTitle ?? '').joined;
    return note.endLineNumber != null || title.length < anchorContextNeeded
        ? const []
        : paragraphs.linesContaining(title);
  }

  // --- הערה על מילים, שנשמרה בלי ראיות ---

  PersonalNote _words(PersonalNote note, int? at) {
    final query = noteWordsQuery(note);
    if (query == null) return _punctuation(note, at);
    final found = paragraphs.placesOf(query).toList();
    final places = [for (final place in found) place.line];
    PersonalNote to(int? line) =>
        line == null ? _missing(note) : _at(note, line);
    // מקום יחיד, ומופע יחיד בו.
    final PersonalNote moved = to(
      found.length == 1 && found.single.single ? found.single.line : null,
    );

    if (at != null && locateNoteWords(note, paragraphs.lines[at]) != null) {
      if (places.contains(at)) return _withEvidence(note, at, places);
      if (places.isNotEmpty) return moved;
      // רק חלק מההקשר כאן, ושורה אחרת מתאימה כמעט כמוה: אולי הפסקה עצמה זזה.
      // מעט אותיות שנשארו בפסקה שנערכה אינן ראיה שזו הפסקה.
      final short =
          query.needle.length + query.contextLength < anchorContextNeeded;
      return short || _fitsElsewhere(query, at)
          ? _missing(note)
          : _at(note, at);
    }

    // המילים אינן בשורה. טקסט שההקשר שלו שלם והמילים נמחקו ממנו הוא המקור,
    // ולא ציטוט שלו במקום אחר.
    final around = paragraphs.linesAround(query).toList();
    if (at != null && around.contains(at)) return _at(note, at);
    if (places.isNotEmpty) return around.isEmpty ? moved : _missing(note);
    if (around.length == 1) return to(around.single);
    if (at != null && anchorSurroundingsIn(paragraphs.letters(at), query)) {
      return _at(note, at);
    }
    return to(_titledPlace(note, query));
  }

  /// בהערה שנשמרה בלי ראיות ועם הקשר קצר: השורה היחידה שפותחת בכותרת שנשמרה,
  /// וכל ההקשר כתוב בה סביב המילים.
  int? _titledPlace(PersonalNote note, AnchorQuery query) {
    final title = AnchorLetters.ofText(note.displayTitle ?? '').joined;
    if (query.before.isEmpty ||
        query.after.isEmpty ||
        title.isEmpty ||
        title == String.fromCharCodes(query.needle)) {
      return null;
    }
    final places = paragraphs
        .linesFitting(query, context: query.contextLength)
        .where((line) => paragraphs.joined(line).startsWith(title))
        .take(2)
        .toList();
    return places.length == 1 ? places.single : null;
  }

  bool _fitsElsewhere(AnchorQuery query, int at) {
    if (query.contextLength < anchorContextNeeded) return false;
    final here = paragraphs.contextIn(at, query) - anchorContextMargin;
    return paragraphs
        .linesFitting(
          query,
          context: here < anchorContextNeeded ? anchorContextNeeded : here,
          except: at,
        )
        .isNotEmpty;
  }

  /// סימן פיסוק מאותר לפי הסימן עצמו וההקשר המלא שלו.
  PersonalNote _punctuation(PersonalNote note, int? at) {
    final places = _punctuationPlaces(note, at);
    if (at != null && places.contains(at)) {
      return _withEvidence(note, at, places);
    }
    return places.length == 1 ? _at(note, places.single) : _missing(note);
  }

  List<int> _punctuationPlaces(PersonalNote note, int? at) {
    bool holds(int line) =>
        locateNoteWords(note, paragraphs.lines[line]) != null;
    final around = AnchorQuery(
      before: '',
      text: '${note.anchorPrefix ?? ''} ${note.anchorSuffix ?? ''}',
      after: '',
      atStart: false,
      atEnd: false,
    );
    return around.needle.length < anchorContextNeeded
        ? [if (at != null && holds(at)) at]
        : paragraphs
              .linesContaining(String.fromCharCodes(around.needle))
              .where(holds)
              .toList();
  }

  // --- הערה על שורות, שנשמרה בלי ראיות ---

  /// רק הכותרת, תחילת השורה, מזהה אותה. בטווח היא אינה מעידה על שאר השורות,
  /// ולכן הוא מחכה למשתמש, עם השורות שנשמרו לו.
  PersonalNote _lines(PersonalNote note, int? at) {
    if (note.endLineNumber != null) return _missing(note);
    final title = note.displayTitle?.trim() ?? '';
    if (title.isEmpty) return at == null ? _missing(note) : _at(note, at);
    final needle = AnchorQuery(
      before: '',
      text: title,
      after: '',
      atStart: true,
      atEnd: true,
    );
    if (at != null) {
      if (isLineTitle(title, paragraphs.lines[at], bookTitle)) {
        return _withEvidence(note, at, null);
      }
      final kept = anchorCandidates(paragraphs.letters(at), needle).isNotEmpty;
      if (kept || _keepsTitle(title, _lineTitle(at))) return _at(note, at);
    }
    if (needle.needle.isEmpty) return _missing(note);
    final holding = paragraphs
        .linesContaining(String.fromCharCodes(needle.needle))
        .toList();
    final places = holding
        .where((line) => isLineTitle(title, paragraphs.lines[line], bookTitle))
        .take(2)
        .toList();
    if (places.length == 1) return _at(note, places.single);
    // הערה שמילותיה לא אותרו כשנשמרה: הן בתוך השורה, ולא בתחילתה.
    return places.isEmpty &&
            holding.length == 1 &&
            needle.needle.length >= anchorContextNeeded
        ? _at(note, holding.single)
        : _missing(note);
  }

  String _lineTitle(int line) => extractDisplayTextFromLine(
    paragraphs.lines[line],
    excludeBookTitle: bookTitle,
  );

  // --- התוצאה ---

  PersonalNote _at(PersonalNote note, int line) {
    final span = note.evidence?.span ?? 1;
    final located = note.status == PersonalNoteStatus.located;
    if (located && note.lineNumber == line + 1) return note;
    return note.copyWith(
      status: PersonalNoteStatus.located,
      lineNumber: line + 1,
      endLineNumber: span > 1 ? line + span : null,
      clearEndLineNumber: span == 1,
      lastKnownLineNumber: located ? note.lineNumber : null,
    );
  }

  PersonalNote _missing(PersonalNote note) =>
      note.status == PersonalNoteStatus.missing
      ? note
      : note.copyWith(
          status: PersonalNoteStatus.missing,
          lastKnownLineNumber: note.lineNumber,
          clearLineNumber: true,
        );

  /// הראיות להערה שממוקמת בוודאות ב-[line] ונשמרה בלעדיהן.
  PersonalNote _withEvidence(PersonalNote note, int line, List<int>? places) {
    final located = _at(note, line);
    return located.evidence != null
        ? located
        : located.copyWith(
            evidence: evidenceFor(located, places: places),
          );
  }

  /// הראיות להערה הממוקמת [note]. [places] — השורות שבהן אותו טקסט.
  ParagraphEvidence evidenceFor(PersonalNote note, {List<int>? places}) {
    final first = note.lineNumber! - 1;
    final last = (note.endLineNumber ?? note.lineNumber!) - 1;
    if (note.isWordAnchored) {
      final query = noteWordsQuery(note);
      final others =
          places ??
          (query == null
              ? const <int>[]
              : [for (final place in paragraphs.placesOf(query)) place.line]);
      return paragraphs.evidence(
        first,
        last,
        repeated: others.any((line) => line != first),
        key: _keyOf(note),
      );
    }
    return paragraphs.evidence(first, last, key: _keyOf(note));
  }

  static String _keyOf(PersonalNote note) => paragraphPrint(
    [note.displayTitle, note.anchorText, note.anchorStart].join('|'),
  );
}

/// [title] היא הכותרת שהערה על כל השורה [line] מקבלת.
bool isLineTitle(String title, String line, String bookTitle) =>
    title == extractDisplayTextFromLine(line) ||
    title == extractDisplayTextFromLine(line, excludeBookTitle: bookTitle);

/// רוב מילות הכותרת [title] פותחות עדיין את השורה, לפי הסדר.
bool _keepsTitle(String title, String now) {
  List<String> words(String text) => AnchorLetters.ofText(text).words();
  return ParagraphWords(words(title)).comparedWith(words(now)).kept >= 0.8;
}
