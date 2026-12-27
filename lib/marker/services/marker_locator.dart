import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/range_anchor_locator.dart';
import 'package:otzaria/marker/models/marker_highlight.dart';

/// המיקום של [segment] ב-[sourceText], לציור ולניווט. מקטע שהבדיקה מול הספר
/// לא אישרה אינו נמצא בשום מקום, גם כשמילותיו כתובות שם, עד שיתוקן.
RangeAnchorLocation locateMarkerSegment(
  MarkerSegment segment,
  String sourceText, {
  bool fullContext = false,
}) => segment.status == MarkerAnchorStatus.active
    ? locateRangeAnchor(segment.range, sourceText, fullContext: fullContext)
    : RangeAnchorLocation.uncertain;

/// המצב שהבדיקה היזומה מול הספר כותבת למסד.
MarkerAnchorStatus markerStatusOf(AnchorMatchStatus status) => switch (status) {
  AnchorMatchStatus.found => MarkerAnchorStatus.active,
  AnchorMatchStatus.uncertain => MarkerAnchorStatus.stale,
  AnchorMatchStatus.notFound => MarkerAnchorStatus.failed,
};
