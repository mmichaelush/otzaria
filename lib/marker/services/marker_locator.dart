import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/range_anchor_locator.dart';
import 'package:otzaria/marker/models/marker_highlight.dart';

/// המיקום של [segment] ב-[sourceText], לציור ולניווט. מקטע שהבדיקה מול הספר
/// לא אישרה, או שעוד מחכה לה ([waiting]), נמצא רק בפסקה הזהה לזו שנשמרה.
RangeAnchorLocation locateMarkerSegment(
  MarkerSegment segment,
  String sourceText, {
  bool fullContext = false,
  bool waiting = false,
}) {
  final range = segment.range;
  if ((waiting || segment.status != MarkerAnchorStatus.active) &&
      range.sourceTextHash != RangeAnchorText.of(sourceText).hash) {
    return RangeAnchorLocation.uncertain;
  }
  return locateRangeAnchor(range, sourceText, fullContext: fullContext);
}

/// המצב שהבדיקה היזומה מול הספר כותבת למסד.
MarkerAnchorStatus markerStatusOf(AnchorMatchStatus status) => switch (status) {
  AnchorMatchStatus.found => MarkerAnchorStatus.active,
  AnchorMatchStatus.uncertain => MarkerAnchorStatus.stale,
  AnchorMatchStatus.notFound => MarkerAnchorStatus.failed,
};
