// lib/widgets/navigation/nav_rail_item.dart
//
// NavRailItem — כפתור ניווט אנכי בסגנון Material 3.
//
// **שימוש:**
// ```dart
// NavRailItem(
//   icon: FluentIcons.library_24_regular,
//   iconFilled: FluentIcons.library_24_filled,
//   label: 'ספרייה',
//   isSelected: _currentIndex == 0,
//   onTap: () => _navigate(0),
//   tooltip: 'Ctrl+L',
// )
// ```

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:otzaria_icons/otzaria_icons.dart';
import 'package:otzaria/theme/app_tokens.dart';
import 'package:otzaria/theme/layout_tokens.dart';
import 'package:otzaria/widgets/controls/contained_tooltip.dart';
import 'package:otzaria/widgets/misc/rtl_icon.dart';
import 'package:otzaria/theme/app_motion.dart';

class NavRailItem extends StatelessWidget {
  /// רוחב הפריט במצב רגיל ובמצב קומפקטי. ה-SizedBox העוטף את הסרגל חייב
  /// להשתמש באותו ערך, אחרת ייווצר overflow בין רוחב הסרגל לרוחב הפריטים.
  static const double width = LayoutConstraints.navRailWidth;
  static const double compactWidth = LayoutConstraints.navRailWidthCompact;

  /// רוחב מינימלי לאינדיקטור הבחירה (ה-pill) — מצטמצם במצב קומפקטי כדי
  /// לשמור על יחס שוליים דומה לרוחב הסרגל.
  static const double _indicatorWidth = 56;
  static const double _compactIndicatorWidth = 40;

  /// כפתור האייקון (24 ועוד 8 מכל צד). בלי תווית כל שטחו מפעיל את ה-tooltip.
  static const double _buttonExtent = 40;

  /// הרווח בין הכפתור לתווית שמתחתיו.
  static const double _labelGap = 2;

  /// אייקון רגיל (כשלא נבחר). חובה כשלא הועבר [imageAsset].
  final IconData? icon;

  /// אייקון filled (כשנבחר) — אופציונלי
  final IconData? iconFilled;

  /// נכס תמונה לשימוש במקום [icon]. מועדף אם קיים — תואם לכלים שמשתמשים
  /// בלוגו ייחודי (כמו "שמור וזכור") במקום באייקון Fluent.
  ///
  /// כשמשתמשים ב-imageAsset, ההנפשה regular↔filled לא רלוונטית (אותה
  /// תמונה לשני המצבים, רק הצבע משתנה).
  final String? imageAsset;

  /// תווית מתחת לאייקון
  final String label;

  /// האם פריט זה נבחר
  final bool isSelected;

  /// Callback בעת לחיצה
  final VoidCallback onTap;

  /// טקסט Tooltip (לרוב קיצור מקלדת) — אופציונלי. טקסט שחוזר על [label]
  /// לא מוצג.
  final String? tooltip;

  /// האם להדגיש את הפריט בגלל סיור מודרך
  final bool isTourHighlighted;

  /// מפתח לאזור המדויק שמסומן בסיור המודרך.
  final Key? tourTargetKey;

  /// מפתח לפריט הניווט כולו, כולל התווית.
  final Key? tourItemKey;

  /// מצמצם את רוחב הפריט ([compactWidth] במקום [width]).
  final bool compact;

  /// האם [label] מוצג מתחת לאייקון. בלעדיו השם עובר ל-tooltip (עם [tooltip],
  /// הקיצור, בסוגריים) ונשאר השם הנגיש של הכפתור.
  final bool showLabel;

  const NavRailItem({
    super.key,
    this.icon,
    this.iconFilled,
    this.imageAsset,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.tooltip,
    this.tourTargetKey,
    this.tourItemKey,
    this.isTourHighlighted = false,
    this.compact = false,
    this.showLabel = true,
  }) : assert(
         icon != null || imageAsset != null,
         'NavRailItem requires either icon or imageAsset',
       );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final iconColor = isSelected
        ? cs.onSecondaryContainer
        : isTourHighlighted && !showLabel
        // בלי תווית מודגשת, האייקון הוא שמסמן את היעד של הסיור.
        ? cs.primary
        : cs.onSurfaceVariant;

    // ── אייקון עם אנימציה regular ↔ filled ──────────────────────────────
    // עבור image-asset אין נפרד "filled" — מתחלף רק הצבע. עבור IconData
    // משתמשים ב-AnimatedSwitcher כדי לאניים regular↔filled.
    Widget iconWidget = imageAsset != null
        ? ImageIcon(AssetImage(imageAsset!), size: 24, color: iconColor)
        : AnimatedSwitcher(
            duration: AppMotion.duration(context, AppTokens.animNormal),
            switchInCurve: Curves.easeInOutCubicEmphasized,
            switchOutCurve: Curves.easeInOutCubicEmphasized,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: animation, child: child),
            ),
            child: _buildIcon(
              isSelected && iconFilled != null ? iconFilled! : icon!,
              iconColor,
            ),
          );

    final railWidth = compact ? compactWidth : width;

    if (!showLabel) {
      final shortcut = tooltip ?? '';
      final rtl = Directionality.of(context) == TextDirection.rtl;
      iconWidget = Tooltip(
        message: shortcut.isEmpty ? label : '$label ($shortcut)',
        // השם והקיצור נמסרים לקורא המסך מה-Semantics של הפריט, פעם אחת.
        excludeFromSemantics: true,
        // לצד הסרגל ולא מעל הכפתור: בלי תוויות אין רווח בין האייקונים, ובלון
        // מעל הכפתור מסתיר את האייקון שמעליו (#7333).
        positionDelegate: (position) =>
            _besideRailPosition(position, railWidth: railWidth, rtl: rtl),
        child: SizedBox.square(
          dimension: _buttonExtent,
          child: Center(child: iconWidget),
        ),
      );
    } else if (!tooltipRepeatsLabel(tooltip, label)) {
      // טולטיפ שחוזר על התווית שמתחת לאייקון מיותר.
      iconWidget = Tooltip(
        message: tooltip!,
        // מעל הכפתור, כמקובל (ובראש החלון — מתחתיו): לא עליו, שם הסמן מסתיר
        // את הקיצור (#7727). בשורה אחת, צמוד לכפתור (חצי האייקון + 8), הוא
        // מכסה רק את התווית של הפריט שמעל ולא את האייקון שלו (#7333). מעל
        // תוסף במצב HWND חלון התוסף נחתך סביב הבלון
        // (Otzaria/flutter_inappwebview#81).
        preferBelow: false,
        verticalOffset: AppTokens.spaceSMD + AppTokens.spaceSM,
        child: iconWidget,
      );
    }

    return SizedBox(
      key: tourItemKey,
      width: railWidth,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? AppTokens.space2XS : AppTokens.spaceXS,
        ),
        // התווית שמתחת לכפתור היא שמו הנגיש; ה-tooltip הוא קיצור המקשים.
        // בלי תווית שניהם נמסרים מכאן, ולכן ההכרזה זהה.
        child: MergeSemantics(
          child: Semantics(
            selected: isSelected,
            label: showLabel ? null : label,
            tooltip: showLabel ? null : tooltip,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Active Indicator ────────────────────────────────────────
                AnimatedScale(
                  scale: isSelected ? 1.0 : 0.95,
                  duration: AppMotion.duration(context, AppTokens.animNormal),
                  curve: Curves.easeInOutCubicEmphasized,
                  child: AnimatedContainer(
                    duration: AppMotion.duration(context, AppTokens.animNormal),
                    curve: Curves.easeInOutCubicEmphasized,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? cs.secondaryContainer
                          : isTourHighlighted
                          ? cs.primary.withAlpha((0.08 * 255).round())
                          : Colors.transparent,
                      borderRadius: AppTokens.borderRadiusAll,
                    ),
                    // ui-lint: allow UIL-003 — השם הנגיש הוא התווית שמתחת (MergeSemantics)
                    child: IconButton(
                      key: tourTargetKey,
                      onPressed: onTap,
                      icon: iconWidget,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppTokens.borderRadiusAll,
                        ),
                        padding: showLabel ? null : EdgeInsets.zero,
                        minimumSize: Size(
                          compact ? _compactIndicatorWidth : _indicatorWidth,
                          25,
                        ),
                      ),
                    ),
                  ),
                ),
                _RailLabel(
                  visible: showLabel,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: _labelGap),
                      // ── תווית ──────────────────────────────────────────────────
                      AnimatedDefaultTextStyle(
                        duration: AppMotion.duration(
                          context,
                          AppTokens.animNormal,
                        ),
                        curve: Curves.easeInOutCubicEmphasized,
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          color: isSelected
                              ? cs.onSecondaryContainer
                              : isTourHighlighted
                              ? cs.primary
                              : cs.onSurfaceVariant,
                          fontWeight: isTourHighlighted
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIcon(IconData icon, Color color) {
    if (icon.fontPackage == OtzariaIcons.fontPackage) {
      return Icon(
        icon,
        key: ValueKey<bool>(isSelected),
        size: 24,
        color: color,
      );
    }
    return RtlIcon(
      icon,
      key: ValueKey<bool>(isSelected),
      size: 24,
      color: color,
    );
  }
}

/// התווית והרווח שמעליה. מוסתרת היא אינה תופסת מקום ואינה נמסרת לקורא המסך,
/// אבל נשארת בעץ ונספרת ב-max intrinsic height: כך `NavRailColumn` מודדת כמה
/// גובה יידרש אם השמות יוצגו.
class _RailLabel extends Offstage {
  const _RailLabel({required bool visible, super.child})
    : super(offstage: !visible);

  @override
  RenderOffstage createRenderObject(BuildContext context) =>
      _RenderRailLabel(offstage: offstage);
}

class _RenderRailLabel extends RenderOffstage {
  _RenderRailLabel({super.offstage});

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(width) ?? 0;
}

/// ממקם את הטולטיפ מחוץ לסרגל, בצד התוכן ([rtl]: משמאל לו), ממורכז אנכית
/// על הכפתור.
Offset _besideRailPosition(
  TooltipPositionContext position, {
  required double railWidth,
  required bool rtl,
}) {
  final size = position.tooltipSize;
  final x = rtl
      ? position.target.dx - railWidth / 2 - size.width
      : position.target.dx + railWidth / 2;
  final y = position.target.dy - size.height / 2;
  return Offset(
    x.clamp(0.0, max(0.0, position.overlaySize.width - size.width)),
    y.clamp(0.0, max(0.0, position.overlaySize.height - size.height)),
  );
}
