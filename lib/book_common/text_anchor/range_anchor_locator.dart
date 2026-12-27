import 'dart:collection';
import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';
import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/plugins/models/plugin_reader_selection.dart';
import 'package:otzaria/plugins/services/reader_selection_service.dart';

/// תוצאת [locateRangeAnchor]. [range] — המיקום בטקסט שנבדק, רק כשנמצא.
class RangeAnchorLocation {
  const RangeAnchorLocation(this.status, [this.range]);

  static const RangeAnchorLocation notFound = RangeAnchorLocation(
    AnchorMatchStatus.notFound,
  );
  static const RangeAnchorLocation uncertain = RangeAnchorLocation(
    AnchorMatchStatus.uncertain,
  );

  final AnchorMatchStatus status;
  final PluginTextRangeAnchor? range;

  bool get found => status == AnchorMatchStatus.found;
}

/// המיקום של [anchor] ב-[sourceText]. העוגן אינו משתנה: הוא הראיה, והמיקום
/// נגזר ממנו לכל טקסט בנפרד. [fullContext] — כמו ב-[matchAnchor].
RangeAnchorLocation locateRangeAnchor(
  PluginTextRangeAnchor anchor,
  String sourceText, {
  bool fullContext = false,
}) {
  if (sourceText.isEmpty) return RangeAnchorLocation.notFound;
  final text = RangeAnchorText.of(sourceText);
  if (!fullContext && _unchangedAt(anchor, text)) {
    return RangeAnchorLocation(AnchorMatchStatus.found, anchor);
  }
  final query = rangeAnchorQuery(anchor);
  // בלי הקשר שנשמר אין ראיה שזו אותה פסקה, אלא אם כולה זהה.
  if (fullContext && query.contextLength == 0) {
    return anchor.sourceTextHash == text.hash
        ? RangeAnchorLocation(AnchorMatchStatus.found, anchor)
        : RangeAnchorLocation.uncertain;
  }
  if (_unchangedAt(anchor, text)) {
    return RangeAnchorLocation(AnchorMatchStatus.found, anchor);
  }
  if (query.needle.isEmpty) return _locatePunctuation(anchor, query, text);
  final candidates = anchorCandidates(text.letters, query);
  // עוגן בלי הקשר (שיובא מתוכנה אחרת) נמצא רק במופע יחיד, באותו מקום.
  if (query.contextLength == 0 && candidates.length == 1) {
    final only = candidates.single;
    if (text.letters.starts[only.first] != anchor.start.grapheme) {
      return RangeAnchorLocation.uncertain;
    }
  }
  final result = matchAnchor(
    text.letters,
    query,
    fullContext: fullContext,
    candidates: candidates,
  );
  final match = result.match;
  if (match == null) return RangeAnchorLocation(result.status);
  final bounds = _withEdges(
    anchor.exactText,
    text.graphemes,
    text.letters.starts[match.first],
    text.letters.ends[match.last - 1],
  );
  return _at(anchor, text, bounds.start, bounds.end);
}

/// [anchor] כחיפוש לפי אותיות.
AnchorQuery rangeAnchorQuery(PluginTextRangeAnchor anchor) => AnchorQuery(
  before: _contextText(anchor.beforeText),
  text: anchor.exactText,
  after: _contextText(anchor.afterText),
  atStart: anchor.start.grapheme == 0,
  atEnd:
      anchor.afterText.truncatedAtBoundary &&
      anchor.afterText.maxGraphemes > 0 &&
      _contextText(anchor.afterText).isEmpty,
);

/// סימון של פיסוק בלבד: אותם תווים בדיוק, ולפי ההקשר שסביבם.
RangeAnchorLocation _locatePunctuation(
  PluginTextRangeAnchor anchor,
  AnchorQuery query,
  RangeAnchorText text,
) {
  final exact = anchor.exactText.characters.toList();
  final graphemes = text.graphemes;
  final places = <int>[];
  final candidates = <AnchorCandidate>[];
  for (var i = 0; i + exact.length <= graphemes.length; i++) {
    var j = 0;
    while (j < exact.length && graphemes[i + j] == exact[j]) {
      j++;
    }
    if (j < exact.length) continue;
    final at = text.letters.indexAt(i);
    places.add(i);
    candidates.add(anchorContextAt(text.letters, query, at, at));
  }
  final result = matchAnchor(text.letters, query, candidates: candidates);
  final match = result.match;
  if (match == null || query.contextLength == 0) {
    return candidates.isEmpty
        ? RangeAnchorLocation.notFound
        : RangeAnchorLocation.uncertain;
  }
  final start = places[candidates.indexOf(match)];
  return _at(anchor, text, start, start + exact.length);
}

RangeAnchorLocation _at(
  PluginTextRangeAnchor anchor,
  RangeAnchorText text,
  int start,
  int end,
) {
  final range = const ReaderSelectionService().buildRangeAnchor(
    text: text.source,
    startGrapheme: start,
    endGrapheme: end,
    layer: 'source',
    sourceTextHash: anchor.sourceTextHash == null ? null : text.hash,
    normalizationProfile: anchor.normalizationProfile,
  );
  return range == null
      ? RangeAnchorLocation.uncertain
      : RangeAnchorLocation(AnchorMatchStatus.found, range);
}

/// פיסוק וגרשיים שבקצות הטקסט המעוגן נשארים בטווח כשהם עדיין שם, כדי שהמקום
/// שנמצא יהיה הבחירה עצמה ולא רק האותיות שבה.
({int start, int end}) _withEdges(
  String exactText,
  List<String> graphemes,
  int start,
  int end,
) {
  final exact = exactText.characters.toList();
  final letters = AnchorLetters.ofGraphemes(exact);
  final head = exact.sublist(0, letters.starts.first);
  final tail = exact.sublist(letters.ends.last);
  bool matches(List<String> edge, int from) {
    if (from < 0 || from + edge.length > graphemes.length) return false;
    for (var i = 0; i < edge.length; i++) {
      if (graphemes[from + i] != edge[i]) return false;
    }
    return true;
  }

  return (
    start: head.isNotEmpty && matches(head, start - head.length)
        ? start - head.length
        : start,
    end: tail.isNotEmpty && matches(tail, end) ? end + tail.length : end,
  );
}

/// הקשר שנשמר: הטקסט כפי שהיה; עוגנים ישנים שבהם רק הנרמול נשמר נקראים ממנו.
String _contextText(PluginAnchorContext context) =>
    context.raw.isNotEmpty ? context.raw : context.normalized;

/// הטקסט במקום השמור זהה לעוגן, וההקשר השמור זהה למה שסביבו: אותו טקסט.
bool _unchangedAt(PluginTextRangeAnchor anchor, RangeAnchorText text) {
  final graphemes = text.graphemes;
  final start = anchor.start.grapheme;
  final end = anchor.end.grapheme;
  if (start < 0 || end > graphemes.length || start >= end) return false;
  final hash = anchor.sourceTextHash;
  if (hash != null && hash == text.hash) return true;
  if (graphemes.sublist(start, end).join() != anchor.exactText) return false;
  final before = anchor.beforeText;
  final after = anchor.afterText;
  final beforeCount = before.raw.characters.length;
  final afterCount = after.raw.characters.length;
  if (start - beforeCount < 0 || end + afterCount > graphemes.length) {
    return false;
  }
  if (graphemes.sublist(start - beforeCount, start).join() != before.raw ||
      graphemes.sublist(end, end + afterCount).join() != after.raw) {
    return false;
  }
  // הקשר שנקטע בקצה הפסקה תואם רק אם עדיין בקצה.
  if (before.truncatedAtBoundary &&
      beforeCount < before.maxGraphemes &&
      start - beforeCount != 0) {
    return false;
  }
  if (after.truncatedAtBoundary &&
      afterCount < after.maxGraphemes &&
      end + afterCount != graphemes.length) {
    return false;
  }
  return true;
}

/// ניתוח טקסט פסקה לאיתור, נשמר לטקסטים האחרונים: כל העוגנים בפסקה, ובשתי
/// תצוגות, מאותרים מול אותו ניתוח.
class RangeAnchorText {
  RangeAnchorText._(this.source)
    : graphemes = source.characters.toList(growable: false);

  static final LinkedHashMap<String, RangeAnchorText> _recent = LinkedHashMap();
  static const int _maxRecent = 16;

  static RangeAnchorText of(String text) {
    final result = _recent.remove(text) ?? RangeAnchorText._(text);
    _recent[text] = result;
    if (_recent.length > _maxRecent) _recent.remove(_recent.keys.first);
    return result;
  }

  final String source;
  final List<String> graphemes;

  late final AnchorLetters letters = AnchorLetters.ofGraphemes(graphemes);

  late final String hash = hashOf(source);

  /// ה-`sourceTextHash` של עוגן ב-[text].
  static String hashOf(String text) =>
      sha256.convert(utf8.encode(text)).toString();
}
