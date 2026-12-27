import 'dart:convert';
import 'dart:math';

import 'package:otzaria/book_common/text_anchor/anchor_letters.dart';
import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/anchor_paragraphs.dart';
import 'package:otzaria/book_common/text_anchor/range_anchor_locator.dart';
import 'package:otzaria/marker/models/marker_highlight.dart';
import 'package:otzaria/marker/services/marker_text_format.dart';
import 'package:otzaria/plugins/models/plugin_reader_selection.dart';
import 'package:otzaria/plugins/services/text_source_map_service.dart';
import 'package:otzaria/widgets/smart_text/render_settings.dart';
import 'package:otzaria/widgets/smart_text/text_renderer_service.dart';

/// סימון לבדיקה, כנתונים פשוטים שעוברים ל-isolate.
typedef MarkerRelocateInput = ({
  String id,
  int version,
  List<Map<String, dynamic>> segments,
});

/// סימון שהבדיקה שינתה: המקטעים החדשים, לשמירה אם [version] לא השתנה.
typedef MarkerRelocated = ({
  String id,
  int version,
  List<MarkerSegment> segments,
});

/// בודק את [marks] מול [content] (כל הספר) ב-isolate, ומחזיר רק מה שהשתנה.
/// [relink] — מוחזרים כשכל טקסטם נמצא, ורק אז; [settings] — עיצוב לרשימות.
List<MarkerRelocated> relocateMarkerBook(
  List<MarkerRelocateInput> marks,
  String content, {
  Set<String> relink = const {},
  RenderSettings? settings,
  String bookId = '',
}) {
  final paragraphs = MarkerParagraphs(
    content.isEmpty ? const [] : content.split('\n'),
  );
  final result = <MarkerRelocated>[];
  for (final mark in marks) {
    final segments = [
      for (final json in mark.segments) MarkerSegment.fromJson(json),
    ];
    final next = relocateMarkerSegments(segments, paragraphs);
    final linking = relink.contains(mark.id);
    final checked = next ?? segments;
    // סימון שאינו נמצא כולו נשאר בספרו: אולי הוא שייך לספר אחר.
    if (linking && checked.any((s) => s.status != MarkerAnchorStatus.active)) {
      continue;
    }
    final formatted = settings == null
        ? null
        : _withHtml(checked, paragraphs, settings, bookId);
    if (next == null && formatted == null && !linking) continue;
    result.add((
      id: mark.id,
      version: mark.version,
      segments: formatted ?? checked,
    ));
  }
  return result;
}

/// [segments] עם עיצוב לרשימות למקטע שנמצא ואין לו; null כשלא נוסף דבר.
List<MarkerSegment>? _withHtml(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
  RenderSettings settings,
  String bookId,
) {
  List<MarkerSegment>? formatted;
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment.html != null ||
        segment.status != MarkerAnchorStatus.active ||
        segment.sectionIndex >= paragraphs.length) {
      continue;
    }
    final raw = paragraphs.lines[segment.sectionIndex];
    final html = markerSegmentHtml(
      bookId: bookId,
      sectionIndex: segment.sectionIndex,
      rawText: raw,
      processedHtml: TextRendererService.processText(raw, settings),
      range: segment.range,
      holyNames: TextSourceMapService.holyNamesFor(raw, settings),
    );
    if (html == null) continue;
    (formatted ??= [...segments])[i] = segment.copyWith(html: html);
  }
  return formatted;
}

/// שורות הספר כפי שהקורא מחלק אותן, עם טקסט המקור של כל אחת לפי בקשה.
class MarkerParagraphs extends AnchorParagraphs {
  MarkerParagraphs(super.lines) : _sources = List.filled(lines.length, null);

  final List<String?> _sources;
  final Map<int, String> _hashes = {};

  /// הטקסט שהקורא מאתר בו סימונים: `stripHtml` של השורה.
  String source(int index) =>
      _sources[index] ??= TextRendererService.stripHtml(lines[index]);

  /// כמו `sourceTextHash` של עוגן בשורה.
  String hash(int index) =>
      _hashes[index] ??= RangeAnchorText.hashOf(source(index));

  /// השורות שיכול להיות בהן [text]; סימון של פיסוק בלבד יכול להיות בכולן.
  Iterable<int> holding(String text) {
    final needle = AnchorLetters.ofText(text).joined;
    return needle.isEmpty ? Iterable.generate(length) : linesContaining(needle);
  }
}

/// המקטעים אחרי בדיקה מול [paragraphs] (null — לא השתנה דבר). פסקה שהטקסט
/// שלה זהה לזו שסומנה היא הפסקה, ובלעדיה רק מקום יחיד בספר, עם הקשר מלא.
List<MarkerSegment>? relocateMarkerSegments(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  final next =
      _samePlace(segments, paragraphs) ??
      _sameLettersInPlace(segments, paragraphs) ??
      _sameParagraphs(segments, paragraphs) ??
      _byText(segments, paragraphs);
  return _sameJson(segments, next) ? null : next;
}

/// המקטעים במקומם כשהטקסט שסביבם לא השתנה: אין מה לחפש.
List<MarkerSegment>? _samePlace(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) =>
    segments.every((segment) {
      if (segment.sectionIndex >= paragraphs.length) return false;
      final hash = segment.range.sourceTextHash;
      return hash != null
          ? hash == paragraphs.hash(segment.sectionIndex)
          : identical(
              locateRangeAnchor(
                segment.range,
                paragraphs.source(segment.sectionIndex),
              ).range,
              segment.range,
            );
    })
    ? [for (final segment in segments) _active(segment)]
    : null;

/// המקטעים במקומם כשרק הניקוד או הפיסוק של הפסקה תוקנו. האותיות שהיו בה
/// ידועות מעותק זהה שלה בספר, ובלעדיו אין מה להשוות.
List<MarkerSegment>? _sameLettersInPlace(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  final next = <MarkerSegment>[];
  for (final segment in segments) {
    final at = segment.sectionIndex;
    final hash = segment.range.sourceTextHash;
    if (hash == null || at >= paragraphs.length) return null;
    final copy = paragraphs
        .holding(segment.range.exactText)
        .where((line) => paragraphs.hash(line) == hash)
        .firstOrNull;
    if (copy == null || paragraphs.joined(copy) != paragraphs.joined(at)) {
      return null;
    }
    final location = locateRangeAnchor(segment.range, paragraphs.source(at));
    if (!location.found) return null;
    next.add(_foundAt(segment, at, location.range!));
  }
  return next;
}

/// המקטעים כשהפסקאות שלהם עצמן, בלי שינוי, נמצאות במקום אחר בספר. כמה
/// עותקים זהים הם ספק, חוץ מאחד יחיד בסביבה.
List<MarkerSegment>? _sameParagraphs(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  List<MarkerSegment>? find(List<MarkerSegment> from) {
    if (from.any((segment) => segment.range.sourceTextHash == null)) {
      return null;
    }
    final base = from.first.sectionIndex;
    final first = uniqueAnchorPlace<int>(
      from: segments.first.sectionIndex,
      length: paragraphs.length,
      containing: () => paragraphs.holding(from.first.range.exactText),
      placeAt: (line) =>
          from.every((segment) {
            final at = line + segment.sectionIndex - base;
            return at < paragraphs.length &&
                paragraphs.hash(at) == segment.range.sourceTextHash;
          })
          ? line
          : null,
    );
    if (first == null) return null;
    return [
      for (var i = 0; i < segments.length; i++)
        _foundAt(
          segments[i],
          first + from[i].sectionIndex - base,
          from[i].range,
        ),
    ];
  }

  return find(segments) ??
      (segments.any((segment) => segment.moved != null)
          ? find([for (final segment in segments) segment.original])
          : null);
}

/// המקטעים לפי מילותיהם וההקשר, כשהפסקה עצמה נערכה. נמצא במקום, וגם במקום
/// אחר עם כל ההקשר: ספק אינו ניחוש — דורש תיקון, והעוגן נשמר.
List<MarkerSegment> _byText(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  final inPlace = [
    for (final segment in segments)
      segment.sectionIndex < paragraphs.length
          ? locateRangeAnchor(
              segment.range,
              paragraphs.source(segment.sectionIndex),
            )
          : RangeAnchorLocation.notFound,
  ];
  final elsewhere = _placesElsewhere(segments, paragraphs);
  final located = inPlace.every((location) => location.found);
  if (!located && elsewhere.length == 1) return elsewhere.single;
  final doubtful =
      located && (elsewhere.isNotEmpty || _fitsElsewhere(segments, paragraphs));
  return [
    for (var i = 0; i < segments.length; i++)
      inPlace[i].found && !doubtful
          ? _foundAt(segments[i], segments[i].sectionIndex, inPlace[i].range!)
          : segments[i].copyWith(status: MarkerAnchorStatus.stale),
  ];
}

/// האם פסקה אחרת מתאימה להקשר השמור לפחות כמו הפסקה שבמקום, כשגם בה הוא חלקי:
/// פתיחה נוסחאית שנוספה מעל הפסקה, שגם היא נערכה.
bool _fitsElsewhere(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  final queries = [
    for (final segment in segments) rangeAnchorQuery(segment.range),
  ];
  if (queries.any((query) => query.needle.isEmpty)) return false;
  int? scoreAt(int first) {
    var score = 0;
    for (final (i, segment) in segments.indexed) {
      final at = first + segment.sectionIndex - segments.first.sectionIndex;
      if (at >= paragraphs.length) return null;
      final best = anchorCandidates(
        paragraphs.letters(at),
        queries[i],
      ).map((c) => c.before + c.after).fold(-1, max);
      if (best < 0) return null;
      score += best;
    }
    return score;
  }

  final now = segments.first.sectionIndex;
  final here = scoreAt(now) ?? 0;
  final whole = queries.fold(0, (sum, query) => sum + query.contextLength);
  if (here == whole || whole < anchorContextNeeded) return false;
  return paragraphs
      .linesContaining(String.fromCharCodes(queries.first.needle))
      .any((line) => line != now && (scoreAt(line) ?? -1) >= here);
}

/// המיקום שנמצא זהה למיקום השמור.
bool _unchanged(MarkerSegment segment, PluginTextRangeAnchor range) =>
    segment.range.start.grapheme == range.start.grapheme &&
    segment.range.end.grapheme == range.end.grapheme;

/// המקטע כשנמצא ב-[range] של פסקה [section]: מיקום שזז, גם בתוך אותה פסקה,
/// נשמר לצד העוגן המקורי, כדי שהמקום השמור יתאים למקום שנצבע.
MarkerSegment _foundAt(
  MarkerSegment segment,
  int section,
  PluginTextRangeAnchor range,
) {
  if (section == segment.sectionIndex && _unchanged(segment, range)) {
    return _active(segment);
  }
  final home =
      section == segment.originalSection &&
      segment.originalRange.start.grapheme == range.start.grapheme &&
      segment.originalRange.end.grapheme == range.end.grapheme;
  return MarkerSegment(
    sectionIndex: segment.originalSection,
    range: segment.originalRange,
    moved: home ? null : (sectionIndex: section, range: range),
    legacyId: segment.legacyId,
    html: segment.html,
  );
}

MarkerSegment _active(MarkerSegment segment) =>
    segment.status == MarkerAnchorStatus.active
    ? segment
    : segment.copyWith(status: MarkerAnchorStatus.active);

/// עד שני מקומות אחרים שבהם הסימון כולו נמצא, בפריסה שלו ועם כל ההקשר.
List<List<MarkerSegment>> _placesElsewhere(
  List<MarkerSegment> segments,
  MarkerParagraphs paragraphs,
) {
  final base = segments.first.originalSection;
  final now = segments.first.sectionIndex;
  final queries = [
    for (final segment in segments) rangeAnchorQuery(segment.originalRange),
  ];
  if (queries.any((query) => query.needle.isEmpty)) return const [];
  final needles = [
    for (final query in queries) String.fromCharCodes(query.needle),
  ];

  List<MarkerSegment>? placeAt(int first) {
    final placed = <MarkerSegment>[];
    for (final (i, segment) in segments.indexed) {
      final at = first + segment.originalSection - base;
      if (at >= paragraphs.length ||
          !paragraphs.joined(at).contains(needles[i]) ||
          matchAnchor(
                paragraphs.letters(at),
                queries[i],
                fullContext: true,
              ).status !=
              AnchorMatchStatus.found) {
        return null;
      }
      final location = locateRangeAnchor(
        segment.originalRange,
        paragraphs.source(at),
        fullContext: true,
      );
      if (!location.found) return null;
      placed.add(_foundAt(segment, at, location.range!));
    }
    return placed;
  }

  return paragraphs
      .linesContaining(needles.first)
      .where((line) => line != now)
      .map(placeAt)
      .nonNulls
      .take(2)
      .toList();
}

bool _sameJson(List<MarkerSegment> a, List<MarkerSegment> b) =>
    jsonEncode([for (final s in a) s.toJson()]) ==
    jsonEncode([for (final s in b) s.toJson()]);
