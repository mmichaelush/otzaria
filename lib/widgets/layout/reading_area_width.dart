import 'dart:math' as math;

/// שוליים מזעריים לכל צד כשרוחב הטקסט מוגבל והחלון צר מהיעד.
const double kTextColumnMinMargin = 16;

/// רוחב מרבי לעמודת הטקסט לפי הגדרת "רוחב הטקסט".
///
/// [setting]: 0 = ללא הגבלה; חיובי = רוחב יעד בפיקסלים לוגיים, שמצטמצם רק
/// כשאין מקום ב-[availableWidth]. [minMargin]: השוליים לכל צד בתוך
/// [availableWidth]; 0 כשהם כבר הופחתו ממנו.
double resolveTextColumnMaxWidth({
  required double setting,
  required double availableWidth,
  double minMargin = kTextColumnMinMargin,
}) {
  if (setting <= 0) return 0;
  final room = math.max(0.0, availableWidth - 2 * minMargin);
  return math.min(setting, room);
}
