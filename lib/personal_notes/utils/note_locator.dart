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
    if (note.evidence case final evidence? when evidence.key != _keyOf(note)) {
      return locate(note.withoutEvidence());
    }
    final at = saved >= 1 && saved <= paragraphs.length ? saved - 1 : null;
    return note.isWordAnchored ? _words(note, at) : _lines(note, at);
  }

  // --- הערה על מילים ---

  PersonalNote _words(PersonalNote note, int? at) {
    final query = noteWordsQuery(note);
    if (query == null) return _punctuation(note, at);
    final evidence = note.evidence;
    if (evidence != null) {
      final home = _home(note, evidence, at);
      if (home.first case final line?) return _at(note, line);
      if (home.copies) return _missing(note);
    }
    final found = paragraphs.placesOf(query).toList();
    final places = [for (final place in found) place.line];
    PersonalNote to(int? line) =>
        line == null ? _missing(note) : _at(note, line);
    // מופע כפול באותה שורה מאותר בה לפי מקומו, אבל אינו יעד להעברה.
    PersonalNote move(int? line) => to(
      found.any((p) => p.line == line && p.single) &&
              paragraphs.supports(evidence, line!)
          ? line
          : null,
    );

    if (at != null && locateNoteWords(note, paragraphs.lines[at]) != null) {
      if (places.contains(at)) {
        final original = paragraphs.originalOf(places, evidence, at: at);
        return original == at
            ? _withEvidence(note, at, places)
            : move(original);
      }
      if (places.isNotEmpty) {
        return move(paragraphs.originalOf(places, evidence));
      }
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
    if (places.isNotEmpty) {
      if (around.isEmpty) {
        return move(paragraphs.originalOf(places, evidence));
      }
      final original = evidence == null
          ? null
          : paragraphs.originalOf([...places, ...around], evidence);
      return around.contains(original) ? to(original) : move(original);
    }
    if (around.length == 1) return to(around.single);
    if (at != null && anchorSurroundingsIn(paragraphs.letters(at), query)) {
      return _at(note, at);
    }
    return evidence == null ? to(_titledPlace(note, query)) : _missing(note);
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

  /// הפסקה של הערת המילים [note] לפי הראיות שלה, גם כשהמילים עצמן נערכו.
  ({int? first, bool unchanged, bool copies}) _home(
    PersonalNote note,
    ParagraphEvidence evidence,
    int? at,
  ) => paragraphs.home(
    evidence,
    at: at,
    keeps: (line) {
      final stored =
          '${note.anchorPrefix ?? ''}${note.anchorText}'
          '${note.anchorSuffix ?? ''}';
      return AnchorLetters.ofText(stored).length >= anchorContextNeeded &&
              locateNoteWords(note, paragraphs.lines[line]) != null ||
          keepsAnchoredText(stored, _wholeLine(line), normalize: normalizeWord);
    },
  );

  String _wholeLine(int line) =>
      extractDisplayTextFromLine(paragraphs.lines[line], maxWords: 1 << 20);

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
    if (note.evidence case final evidence?) {
      final home = _home(note, evidence, at);
      if (home.first case final line?) return _at(note, line);
      if (home.copies) return _missing(note);
    }
    bool holds(int line) =>
        locateNoteWords(note, paragraphs.lines[line]) != null;
    final around = AnchorQuery(
      before: '',
      text: '${note.anchorPrefix ?? ''} ${note.anchorSuffix ?? ''}',
      after: '',
      atStart: false,
      atEnd: false,
    );
    final places = around.needle.length < anchorContextNeeded
        ? [if (at != null && holds(at)) at]
        : paragraphs
              .linesContaining(String.fromCharCodes(around.needle))
              .where(holds)
              .toList();
    final original = paragraphs.originalOf(places, note.evidence, at: at);
    if (original == null) return _missing(note);
    if (original == at) return _withEvidence(note, original, places);
    return paragraphs.supports(note.evidence, original)
        ? _at(note, original)
        : _missing(note);
  }

  // --- הערה על שורות ---

  PersonalNote _lines(PersonalNote note, int? at) {
    final evidence = note.evidence;
    if (evidence == null) return _linesByTitle(note, at);
    final home = paragraphs.home(
      evidence,
      at: at,
      keeps: (first) => _sameSection(note, evidence, first),
    );
    return home.first == null
        ? _missing(note)
        : _at(note, home.first!, span: evidence.lines.length);
  }

  /// מה שבין השכנות הוא המקטע שנערך, ולא טקסט אחר שבא במקומו.
  bool _sameSection(PersonalNote note, ParagraphEvidence evidence, int first) {
    final lines = evidence.lines;
    var kept = 0;
    for (var i = 0; i < lines.length; i++) {
      if (paragraphs.print(first + i) == lines[i]) {
        kept++;
      } else if (paragraphs.sequences([lines[i]]).isNotEmpty) {
        // השורה עברה למקום אחר, ומה שבמקומה אינו עריכה שלה.
        return false;
      }
    }
    if (kept * 2 >= lines.length) return true;
    return _wordsInOrder(
          note.displayTitle ?? '',
          _wholeLine(first),
        ) >=
        0.5;
  }

  /// הערה שנשמרה לפני שנשמרו ראיות: רק הכותרת, תחילת השורה, מזהה אותה.
  PersonalNote _linesByTitle(PersonalNote note, int? at) {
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
      if (kept || _wordsInOrder(title, _lineTitle(at)) >= 0.8) {
        return _at(note, at);
      }
    }
    // בטווח ישן אין ראיה מה היה באמצע ובסוף, ולכן אינו עובר מקום.
    if (note.endLineNumber != null || needle.needle.isEmpty) {
      return _missing(note);
    }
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

  PersonalNote _at(PersonalNote note, int line, {int? span}) {
    final located = note.status == PersonalNoteStatus.located;
    if (located && note.lineNumber == line + 1) return note;
    return note.copyWith(
      status: PersonalNoteStatus.located,
      lineNumber: line + 1,
      endLineNumber: span == null || span < 2 ? null : line + span,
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
    final prints = [for (var i = first; i <= last; i++) paragraphs.print(i)];
    return paragraphs.evidence(
      first,
      last,
      repeated: paragraphs.sequences(prints).length > 1,
      key: _keyOf(note),
    );
  }

  static String _keyOf(PersonalNote note) => paragraphPrint(
    [note.displayTitle, note.anchorText, note.anchorStart].join('|'),
  );
}

/// [title] היא הכותרת שהערה על כל השורה [line] מקבלת.
bool isLineTitle(String title, String line, String bookTitle) =>
    title == extractDisplayTextFromLine(line) ||
    title == extractDisplayTextFromLine(line, excludeBookTitle: bookTitle);

double _wordsInOrder(String stored, String actual) =>
    wordsKeptInOrder(stored, actual, normalize: normalizeWord);
