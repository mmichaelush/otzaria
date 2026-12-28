import 'dart:convert';

import 'package:equatable/equatable.dart';

/// מה היה בפסקה המעוגנת וסביבה כשהעוגן נשמר. מבדיל בין פסקאות שהטקסט שלהן
/// זהה: המרחק ממספר השורה הישן אינו מלמד איזו מהן היא המקור.
class ParagraphEvidence extends Equatable {
  const ParagraphEvidence({
    required this.lines,
    required this.before,
    required this.after,
    this.repeated = false,
    this.key = '',
  });

  /// טביעות האותיות של הפסקאות המעוגנות, לפי הסדר.
  final List<String> lines;

  /// טביעות הפסקאות שלפניהן ואחריהן, מהקרובה לרחוקה. רשימה קצרה מ-
  /// [anchorNeighbors] — הספר נגמר שם.
  final List<String> before;
  final List<String> after;

  /// כשהעוגן נשמר היה בספר עוד מקום כזה, ולכן מקום יחיד שנשאר אינו בהכרח
  /// המקור.
  final bool repeated;

  /// העוגן שהראיה נשמרה בשבילו. גרסה קודמת שמשנה את העוגן אינה מכירה את
  /// הראיה ומשאירה אותה, ואז היא של מקום אחר.
  final String key;

  static ParagraphEvidence? decode(Object? stored) {
    if (stored is! String || stored.isEmpty) return null;
    try {
      final json = jsonDecode(stored);
      if (json is! Map) return null;
      List<String> list(String key) => [
        for (final item in json[key] as List? ?? const []) item as String,
      ];
      final lines = list('l');
      if (lines.isEmpty) return null;
      return ParagraphEvidence(
        lines: lines,
        before: list('b'),
        after: list('a'),
        repeated: json['r'] == 1,
        key: json['k'] as String? ?? '',
      );
    } on Object {
      return null;
    }
  }

  String encode() => jsonEncode({
    'l': lines,
    'b': before,
    'a': after,
    if (repeated) 'r': 1,
    if (key.isNotEmpty) 'k': key,
  });

  @override
  List<Object?> get props => [lines, before, after, repeated, key];
}

/// כמה פסקאות לכל צד נשמרות כראיה.
const int anchorNeighbors = 3;

/// טביעה קצרה ויציבה של אותיות פסקה. ריק — פסקה בלי אותיות.
String paragraphPrint(String letters) {
  if (letters.isEmpty) return '';
  // FNV-1a: `String.hashCode` אינו מובטח בין גרסאות.
  var hash = 0x811C9DC5;
  for (var i = 0; i < letters.length; i++) {
    hash = ((hash ^ letters.codeUnitAt(i)) * 0x01000193) & 0xFFFFFFFF;
  }
  return '${hash.toRadixString(36)}.${letters.length.toRadixString(36)}';
}
