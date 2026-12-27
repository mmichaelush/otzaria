import 'dart:math';

import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';

/// כמה פסקאות לכל צד נבדקות לפני כל הספר.
const int anchorNearWindow = 5;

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

  /// השורה היחידה, מלבד [from], ש-[query] נמצא בה עם כל ההקשר: קודם בסביבה
  /// ואז, בלי [nearOnly], בכל הספר. null כשאין, או כשיש יותר מאחת.
  int? movedTo(AnchorQuery query, int from, {bool nearOnly = false}) {
    final needle = String.fromCharCodes(query.needle);
    if (needle.isEmpty) return null;
    return uniqueAnchorPlace(
      from: from,
      length: length,
      containing: nearOnly ? null : () => linesContaining(needle),
      placeAt: (line) {
        if (!joined(line).contains(needle)) return null;
        final found = matchAnchor(letters(line), query, fullContext: true);
        return found.status == AnchorMatchStatus.found ? line : null;
      },
    );
  }
}

/// המקום היחיד ש-[placeAt] מאשר, מלבד [from]: קודם בחלון שסביבו ואז בשורות
/// [containing]. שני מקומות הם ספק, ולכן null.
T? uniqueAnchorPlace<T extends Object>({
  required int from,
  required int length,
  required T? Function(int line) placeAt,
  Iterable<int> Function()? containing,
}) {
  ({T? place, bool several}) unique(Iterable<int> lines) {
    T? found;
    for (final line in lines) {
      if (line < 0 || line >= length) continue;
      final place = placeAt(line);
      if (place == null) continue;
      if (found != null) return (place: null, several: true);
      found = place;
    }
    return (place: found, several: false);
  }

  final near = unique([
    for (var d = 1; d <= anchorNearWindow; d++) ...[from - d, from + d],
  ]);
  if (near.place != null || near.several || containing == null) {
    return near.place;
  }
  return unique(
    containing().where((line) => (line - from).abs() > anchorNearWindow),
  ).place;
}
