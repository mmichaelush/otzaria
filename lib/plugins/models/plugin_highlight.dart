import 'dart:ui' show Color;

import 'package:otzaria/plugins/models/plugin_reader_selection.dart';

class PluginHighlightStyle {
  final String backgroundColor;
  final String? foregroundColor;
  final double opacity;
  final bool underline;
  final String? underlineColor;
  final double borderRadius;
  final String markerMode;
  final int priority;

  const PluginHighlightStyle({
    required this.backgroundColor,
    this.foregroundColor,
    this.opacity = 1,
    this.underline = false,
    this.underlineColor,
    this.borderRadius = 0,
    this.markerMode = 'text-background',
    this.priority = 0,
  });

  /// `#RRGGBB` או `#RRGGBBAA` (האלפא בסוף) באטימות [opacity].
  static Color colorOf(String hex, {double opacity = 1}) {
    final value = hex.substring(1);
    final alpha = value.length == 8
        ? int.parse(value.substring(6, 8), radix: 16)
        : 0xFF;
    return Color(
      ((alpha * opacity.clamp(0, 1)).round() << 24) |
          int.parse(value.substring(0, 6), radix: 16),
    );
  }

  Map<String, dynamic> toJson() => {
    'backgroundColor': backgroundColor,
    if (foregroundColor != null) 'foregroundColor': foregroundColor,
    'opacity': opacity,
    'underline': underline,
    if (underlineColor != null) 'underlineColor': underlineColor,
    'borderRadius': borderRadius,
    'markerMode': markerMode,
    'priority': priority,
  };
}

class PluginHighlightMetadata {
  final String? note;
  final List<String> tags;
  final String? source;

  const PluginHighlightMetadata({this.note, this.tags = const [], this.source});

  Map<String, dynamic> toJson() => {
    if (note != null) 'note': note,
    if (tags.isNotEmpty) 'tags': tags,
    if (source != null) 'source': source,
  };
}

class PluginHighlight {
  final String highlightId;
  final String ownerPluginId;
  final String bookId;

  /// מזהה ספר יציב (אופציונלי). קיים בהדגשות שנשמרו לאחר תמיכת ה-SDK בו;
  /// הדגשות ישנות נושאות רק [bookId] (כותרת) ונמצאות דרך מפתח הכותרת.
  final String? bookUid;

  /// השורה בספר טקסט (מ-0), או מספר העמוד בספר PDF.
  final int sectionIndex;

  /// העמוד (מ-1) כשההדגשה בספר PDF. ספר טקסט ו-PDF שלו חולקים כותרת ולעתים
  /// גם מזהה, ורק השדה הזה מבדיל בין שורה לעמוד.
  final int? pageNumber;
  final String? currentRef;

  /// המקום בטקסט הנוכחי.
  final PluginTextRangeAnchor range;

  /// העוגן שהתוסף שמר, כשהמקום הנוכחי חושב ממנו לטקסט אחר.
  final PluginTextRangeAnchor? savedRange;
  final PluginHighlightStyle style;
  final PluginHighlightMetadata metadata;
  final String status;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PluginHighlight({
    required this.highlightId,
    required this.ownerPluginId,
    required this.bookId,
    this.bookUid,
    required this.sectionIndex,
    this.pageNumber,
    this.currentRef,
    required this.range,
    this.savedRange,
    required this.style,
    this.metadata = const PluginHighlightMetadata(),
    this.status = 'active',
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  /// אותה רשומה כשהיא ממוקמת ב-[range], לציור בלבד.
  PluginHighlight withRange(PluginTextRangeAnchor range) => PluginHighlight(
    highlightId: highlightId,
    ownerPluginId: ownerPluginId,
    bookId: bookId,
    bookUid: bookUid,
    sectionIndex: sectionIndex,
    pageNumber: pageNumber,
    currentRef: currentRef,
    range: range,
    style: style,
    metadata: metadata,
    status: status,
    version: version,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  String get etag => '"$highlightId-v$version"';

  /// הראשונה בסדר היא העליונה בציור. סדר קבוע גם כשהעדיפות והזמן שווים, ולא
  /// לפי סדר הטעינה.
  static int paintOrder(PluginHighlight a, PluginHighlight b) {
    for (final order in [
      b.style.priority.compareTo(a.style.priority),
      a.createdAt.compareTo(b.createdAt),
      a.ownerPluginId.compareTo(b.ownerPluginId),
    ]) {
      if (order != 0) return order;
    }
    return a.highlightId.compareTo(b.highlightId);
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'highlightId': highlightId,
    'ownerPluginId': ownerPluginId,
    'pluginId': ownerPluginId,
    'bookId': bookId,
    if (bookUid != null) 'bookUid': bookUid,
    'sectionIndex': sectionIndex,
    'index': sectionIndex,
    if (pageNumber != null) 'pageNumber': pageNumber,
    'color': style.backgroundColor,
    if (metadata.note != null) 'label': metadata.note,
    'currentRef': currentRef,
    'range': range.toJson(),
    'style': style.toJson(),
    'metadata': metadata.toJson(),
    'status': status,
    'version': version,
    'etag': etag,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };
}
