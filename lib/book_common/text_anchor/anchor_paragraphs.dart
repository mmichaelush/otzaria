import 'dart:math';

import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/paragraph_evidence.dart';

/// פסקאות ספר לחיפוש עוגן שזז. האותיות של כל פסקה, ושל כל הספר ברצף, נבנות
/// רק כשהן נדרשות.
class AnchorParagraphs {
  /// [lines] — שורות הספר כפי שנשמרו (HTML).
  AnchorParagraphs(this.lines)
    : _letters = List.filled(lines.length, null),
      _joined = List.filled(lines.length, null);

  final List<String> lines;
  final List<AnchorLetters?> _letters;
  final List<String?> _joined;

  int get length => lines.length;

  AnchorLetters letters(int index) =>
      _letters[index] ??= AnchorLetters.ofHtml(lines[index]);

  /// האותיות של השורה ברצף, לסינון מהיר.
  String joined(int index) => _joined[index] ??=
      _letters[index]?.joined ?? AnchorLetters.joinedOfHtml(lines[index]);

  late final ({String text, List<int> starts}) _book = () {
    final text = StringBuffer();
    final starts = <int>[];
    for (var i = 0; i < length; i++) {
      starts.add(text.length);
      // מפריד שאינו אות: טקסט אינו נמצא על גבול של שתי שורות.
      text
        ..write(joined(i))
        ..write('\n');
    }
    return (text: text.toString(), starts: starts);
  }();

  /// השורות שיש בהן את האותיות [needle], בסדר עולה.
  Iterable<int> linesContaining(String needle) sync* {
    if (needle.isEmpty) return;
    final book = _book;
    var last = -1;
    for (
      var at = book.text.indexOf(needle);
      at >= 0;
      at = book.text.indexOf(needle, at + 1)
    ) {
      final line = _lineAt(book.starts, at);
      if (line != last) yield last = line;
    }
  }

  static int _lineAt(List<int> starts, int offset) {
    var low = 0;
    var high = starts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (starts[mid] <= offset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  /// כמה אותיות מההקשר של [query] תואמות בשורה [line], במקום הטוב ביותר שבה;
  /// -1 כשהטקסט עצמו אינו שם.
  int contextIn(int line, AnchorQuery query) => anchorCandidates(
    letters(line),
    query,
  ).fold(-1, (best, c) => max(best, c.before + c.after));

  /// השורות, מלבד [except], שבהן [query] כתוב עם [context] אותיות הקשר לפחות.
  Iterable<int> linesFitting(
    AnchorQuery query, {
    required int context,
    int? except,
  }) => linesContaining(
    // כל ההקשר הוא רצף אחד, וחיפוש שלו חוסך את בניית השורות שיש בהן רק המילה.
    String.fromCharCodes([
      if (context >= query.contextLength) ...query.before,
      ...query.needle,
      if (context >= query.contextLength) ...query.after,
    ]),
  ).where((line) => line != except && contextIn(line, query) >= context);

  /// השורות שבהן [query] כתוב עם כל ההקשר ([anchorFitsWhole]), בסדר עולה.
  /// `single` — רק במקום אחד בשורה.
  Iterable<({int line, bool single})> placesOf(AnchorQuery query) sync* {
    for (final line in linesContaining(String.fromCharCodes(query.needle))) {
      final text = letters(line);
      final fitting = anchorCandidates(
        text,
        query,
      ).where((c) => anchorFitsWhole(text, query, c)).take(2).length;
      if (fitting > 0) yield (line: line, single: fitting == 1);
    }
  }

  /// השורות שבהן ההקשר של [query] כתוב כולו, והטקסט עצמו נערך או נמחק.
  Iterable<int> linesAround(AnchorQuery query) {
    if (query.contextLength < anchorContextNeeded) return const [];
    final longer = query.before.length >= query.after.length
        ? query.before
        : query.after;
    return linesContaining(String.fromCharCodes(longer)).where(
      (line) =>
          contextIn(line, query) < query.contextLength &&
          anchorSurroundingsIn(letters(line), query, whole: true),
    );
  }

  // --- זיהוי פסקה לפי שכנותיה ---

  final Map<int, String> _prints = {};

  String print(int line) => _prints[line] ??= paragraphPrint(joined(line));

  /// איזה חלק ממילות המקטע שב-[whole] נשאר, באותו סדר, במקטע שב-[now].
  double _kept(int whole, int now, int span) {
    if (now < 0 || now + span > length) return 0;
    String text(int first) => [
      for (var i = first; i < first + span; i++) letters(i).words().join(' '),
    ].join(' ');
    return wordsKeptInOrder(text(whole), text(now), normalize: (word) => word);
  }

  /// הפסקאות הסמוכות שיש בהן טקסט, מ-[from] בכיוון [step].
  Iterable<int> _neighbors(int from, int step) sync* {
    for (var i = from + step; i >= 0 && i < length; i += step) {
      if (joined(i).isNotEmpty) yield i;
    }
  }

  List<String> _around(int from, int step, int count) => [
    for (final line in _neighbors(from, step).take(count)) print(line),
  ];

  /// הראיה לפסקאות [first] עד [last]. [repeated] — יש בספר עוד מקום כזה.
  ParagraphEvidence evidence(
    int first,
    int last, {
    required bool repeated,
    String key = '',
  }) => ParagraphEvidence(
    lines: [for (var i = first; i <= last; i++) print(i)],
    before: _around(first, -1, anchorNeighbors),
    after: _around(last, 1, anchorNeighbors),
    repeated: repeated,
    key: key,
  );

  /// כמה מהשכנות שב-[evidence] נמצאות עדיין סביב [first] עד [last]. שכנה אחת
  /// שנוספה או נמחקה אינה מסתירה את האחרות.
  int _score(ParagraphEvidence evidence, int first, int last) {
    int shared(List<String> stored, int from, int step) {
      final now = _around(from, step, anchorNeighbors + 1);
      return stored.where(now.remove).length;
    }

    return shared(evidence.before, first, -1) + shared(evidence.after, last, 1);
  }

  /// אחת השכנות שנשמרו עדיין צמודה.
  bool _touches(ParagraphEvidence evidence, int first, int last) {
    final before = evidence.before.firstOrNull;
    final after = evidence.after.firstOrNull;
    return before != null && _around(first, -1, 1).firstOrNull == before ||
        after != null && _around(last, 1, 1).firstOrNull == after;
  }

  /// הטקסט זז לשורה [line] והפסקה שלו נערכה: ההקשר לבדו יכול להיות ציטוט, ולכן
  /// נדרשת גם שכנה מוכרת בסביבה. בלי ראיות אין מה לדרוש.
  bool supports(ParagraphEvidence? evidence, int line) =>
      evidence == null || _score(evidence, line, line) > 0;

  /// הפסקה שלפני [first] והפסקה שאחרי [last] הן השכנות שנשמרו: זה המקטע עצמו,
  /// גם אם הטקסט שבו נערך.
  bool between(ParagraphEvidence evidence, int first, int last) =>
      _around(first, -1, 1).firstOrNull == evidence.before.firstOrNull &&
      _around(last, 1, 1).firstOrNull == evidence.after.firstOrNull;

  /// המקום היחיד שהוא המקור מבין [places] (תחילת מקטע של [span] פסקאות),
  /// שבכולם אותו טקסט. [at] — המקום השמור. null — אין ראיה שמבדילה ביניהם.
  int? originalOf(
    List<int> places,
    ParagraphEvidence? evidence, {
    int? at,
    int span = 1,
  }) {
    if (places.isEmpty) return null;
    final here = at != null && places.contains(at);
    if (evidence == null) {
      return here
          ? at
          : places.length == 1
          ? places.single
          : null;
    }
    bool isBetween(int first) => between(evidence, first, first + span - 1);
    if (here && isBetween(at)) return at;
    // מקום יחיד, כשגם בעת השמירה היה יחיד; פסקה כמעט זהה שצמודה אליו יכולה
    // להיות המקור שנערך, והוא העותק.
    if (places.length == 1 && !evidence.repeated) {
      final place = places.single;
      return _editedTwinBeside(place, span, evidence) ? null : place;
    }
    final exact = places.where(isBetween).take(2).toList();
    if (exact.isNotEmpty) return exact.length == 1 ? exact.single : null;
    // לא נשאר מקום בין אותן שתי שכנות: רק אחד מהם עדיין צמוד לאחת מהן, ורוב
    // השכנות סביבו.
    final beside = [
      for (final place in places)
        if (_touches(evidence, place, place + span - 1)) place,
    ];
    if (beside.length != 1 ||
        _editedTwinBeside(beside.single, span, evidence)) {
      return null;
    }
    final known = evidence.before.length + evidence.after.length;
    final kept = _score(evidence, beside.single, beside.single + span - 1);
    // כשהיו עוד כאלה בעת השמירה, גם שכנותיהם דומות.
    final needed = evidence.repeated ? known - 1 : known ~/ 2 + 1;
    return kept >= max(2, needed) ? beside.single : null;
  }

  bool _editedTwinBeside(int place, int span, ParagraphEvidence evidence) {
    if (between(evidence, place, place + span - 1)) return false;
    final before = _neighbors(place, -1).firstOrNull;
    final after = _neighbors(place + span - 1, 1).firstOrNull;
    return [
      if (before != null) (line: before, first: before - span + 1),
      if (after != null) (line: after, first: after),
    ].any(
      (twin) =>
          !evidence.before.contains(print(twin.line)) &&
          !evidence.after.contains(print(twin.line)) &&
          _kept(place, twin.first, span) >= 0.5,
    );
  }

  /// איפה המקטע שהראיה נשמרה בשבילו. `unchanged` — אותן אותיות; אחרת הוא נערך,
  /// והוא מזוהה לפי שכנותיו ולפי [keeps]: פסקה אחרת יכולה לבוא במקומו. מקטע
  /// שנערך במקומו קודם לעותק שלם במקום אחר, שהוא ציטוט. null ב-`first` — אין
  /// לדעת; `copies` — יש בספר מקטע כזה, ואין ראיה שהוא המקור.
  ({int? first, bool unchanged, bool copies}) home(
    ParagraphEvidence evidence, {
    int? at,
    required bool Function(int first) keeps,
  }) {
    final span = evidence.lines.length;
    final places = sequences(evidence.lines);
    // מקטע שלם שנשאר בין אותן שכנות קודם למקטע שנערך.
    final spot = places.any((p) => between(evidence, p, p + span - 1))
        ? null
        : at != null &&
              at + span <= length &&
              between(evidence, at, at + span - 1)
        ? at
        : betweenNeighbors(evidence, span);
    if (spot != null) {
      // כשיש עותק שלם ידוע כל מה שהיה במקטע, ולא רק מה שסביב הסימון.
      final kept = places.isEmpty ? null : _kept(places.first, spot, span);
      if (kept == null ? keeps(spot) : kept >= 0.5) {
        return (first: spot, unchanged: false, copies: places.isNotEmpty);
      }
      // חלק מהמילים נשאר במקומו, והמקטע השלם במקום אחר: העברה או ציטוט.
      if (kept != null && kept >= 0.3) {
        return (first: null, unchanged: false, copies: true);
      }
    }
    final first = originalOf(places, evidence, at: at, span: span);
    return (first: first, unchanged: first != null, copies: places.isNotEmpty);
  }

  /// המקום היחיד של [count] פסקאות שבין השכנות שב-[evidence].
  int? betweenNeighbors(ParagraphEvidence evidence, int count) {
    final before = evidence.before.firstOrNull;
    final after = evidence.after.firstOrNull;
    // בלי שכנה אף אחת, כל ספר באורך הזה מתאים; רק ספר שכולו המקטע.
    if (before == null && after == null) {
      return length == count ? 0 : null;
    }
    // המקטע מתחיל בפסקה הראשונה שיש בה טקסט אחרי השכנה, או אחרי תחילת הספר.
    final starts = before == null
        ? [-1]
        : _linesByPrint[before] ?? const <int>[];
    int? found;
    for (final line in starts) {
      final first = _neighbors(line, 1).firstOrNull;
      if (first == null ||
          first + count > length ||
          joined(first + count - 1).isEmpty ||
          !between(evidence, first, first + count - 1)) {
        continue;
      }
      if (found != null) return null;
      found = first;
    }
    return found;
  }

  late final Map<String, List<int>> _linesByPrint = () {
    final lines = <String, List<int>>{};
    for (var i = 0; i < length; i++) {
      (lines[print(i)] ??= []).add(i);
    }
    return lines;
  }();

  /// המקומות שבהם כתובות ברצף הפסקאות [prints].
  List<int> sequences(List<String> prints) => [
    for (final first in _linesByPrint[prints.first] ?? const <int>[])
      if (first + prints.length <= length &&
          prints.indexed.every((p) => print(first + p.$1) == p.$2))
        first,
  ];
}

/// המקום היחיד ש-[placeAt] מאשר, מלבד [from], מבין השורות [containing]. שני
/// מקומות הם ספק ולכן null, גם כשאחד מהם קרוב: מרחק אינו ראיה.
T? uniqueAnchorPlace<T extends Object>({
  required int from,
  required int length,
  required T? Function(int line) placeAt,
  required Iterable<int> Function() containing,
}) {
  T? found;
  for (final line in containing()) {
    if (line == from || line < 0 || line >= length) continue;
    final place = placeAt(line);
    if (place == null) continue;
    if (found != null) return null;
    found = place;
  }
  return found;
}

/// איזה חלק ממילות [stored] כתוב ב-[actual], באותו סדר. [normalize] — הצורה
/// שמשווים.
double wordsKeptInOrder(
  String stored,
  String actual, {
  required String Function(String word) normalize,
}) {
  List<String> words(String text) => [
    for (final word in text.split(_spaces))
      if (word.isNotEmpty) normalize(word),
  ];
  final mine = words(stored), theirs = words(actual);
  if (mine.isEmpty) return 0;
  // הרצף המשותף הארוך ביותר.
  var row = List.filled(theirs.length + 1, 0);
  for (final word in mine) {
    final next = List.filled(theirs.length + 1, 0);
    for (var j = 1; j <= theirs.length; j++) {
      next[j] = word == theirs[j - 1]
          ? row[j - 1] + 1
          : max(row[j], next[j - 1]);
    }
    row = next;
  }
  return row.last / mine.length;
}

/// האם [actual] היא הפסקה ש-[stored] נשמר ממנה, אחרי עריכה: רוב המילים נשארו.
/// פסקה קצרה נשמרה כולה, ומילה שלה בתוך פסקה אחרת אינה הפסקה.
bool keepsAnchoredText(
  String stored,
  String actual, {
  required String Function(String word) normalize,
}) =>
    wordsKeptInOrder(stored, actual, normalize: normalize) >= 0.5 &&
    (AnchorLetters.ofText(stored).length >= anchorContextNeeded ||
        wordsKeptInOrder(actual, stored, normalize: normalize) >= 0.5);

final RegExp _spaces = RegExp(r'\s+');
