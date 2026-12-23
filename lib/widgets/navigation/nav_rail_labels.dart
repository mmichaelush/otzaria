/// תצוגת שמות הפריטים בעמודת הניווט הצדדית.
enum NavRailLabels {
  /// שם מתחת לכל אייקון.
  shown,

  /// אייקונים בלבד; השם ב-tooltip ובקורא המסך.
  hidden,

  /// שמות כל עוד כל הפריטים נכנסים איתם בגובה הסרגל; אחרת אייקונים בלבד.
  /// נקבע במדידה בזמן ה-layout (`NavRailColumn`).
  whenAllFit,
}

/// מתי שמות הפריטים מוסתרים בצפיפות מצומצמת. בצפיפות רגילה הם מוצגים תמיד,
/// בכל מדיניות.
///
/// אב־טיפוס להכרעת המתחזקים: החלפת [current] היא כל ההבדל בין החלופות.
enum NavRailLabelPolicy {
  /// כמו היום: שמות בכל צפיפות.
  keep,

  /// A: אייקונים בלבד בכל צפיפות מצומצמת, גם כש"אוטומטי" בחר בה.
  anyCompact,

  /// B: אייקונים בלבד רק כשהמשתמש בחר "מצומצם".
  explicitCompact,

  /// C: בכל צפיפות מצומצמת, אייקונים בלבד רק כשהשמות אינם נכנסים.
  overflow,

  /// B+C: "מצומצם" שנבחר — אייקונים בלבד; "אוטומטי" — רק כשאינם נכנסים.
  explicitCompactOrOverflow;

  /// המדיניות בפועל.
  static const NavRailLabelPolicy current = explicitCompactOrOverflow;

  /// [isCompact] — הצפיפות בפועל; [isExplicit] — המשתמש בחר בה, ולא
  /// "אוטומטי" לפי גודל החלון.
  NavRailLabels labelsFor({
    required bool isCompact,
    required bool isExplicit,
  }) {
    if (!isCompact) return NavRailLabels.shown;
    return switch (this) {
      keep => NavRailLabels.shown,
      anyCompact => NavRailLabels.hidden,
      explicitCompact =>
        isExplicit ? NavRailLabels.hidden : NavRailLabels.shown,
      overflow => NavRailLabels.whenAllFit,
      explicitCompactOrOverflow =>
        isExplicit ? NavRailLabels.hidden : NavRailLabels.whenAllFit,
    };
  }
}
