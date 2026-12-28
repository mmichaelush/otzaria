import 'package:flutter/material.dart';
import 'package:otzaria/widgets/feedback/edge_scrollbar_behavior.dart';

/// עמודת סרגל הניווט הצדי: [items] למעלה, [bottomItem] צמוד לתחתית.
///
/// כשהפריטים לא נכנסים בגובה החלון הם גוללים, ו-[bottomItem] נשאר במקומו
/// ונראה שלם. כשהגובה קטן מדי גם לזה (מקלדת וירטואלית פתוחה) העמודה כולה
/// גוללת במקום לחרוג — אין להחליף בחישוב גובה משוער לפריט, שאינו מדויק
/// ומחזיר את החריגה.
class NavRailColumn extends StatelessWidget {
  const NavRailColumn({
    super.key,
    required this.items,
    required this.bottomItem,
  });

  /// פריטי הניווט העליונים, לפי סדרם.
  final List<Widget> items;

  /// הפריט הצמוד לתחתית הסרגל (הגדרות).
  final Widget bottomItem;

  /// מתחת לגובה הזה הפריט התחתון גולל עם השאר: מקובע, הוא היה תופס את רוב
  /// העמודה (בהגדלת טקסט 2 הוא כ-80).
  static const double _minHeightForPinnedBottom = 200;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (height.isFinite && height >= _minHeightForPinnedBottom) {
          return Column(
            children: [
              Expanded(child: _scrolling(Column(children: items))),
              bottomItem,
            ],
          );
        }
        return _scrolling(
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: height.isFinite ? height : 0,
            ),
            child: IntrinsicHeight(
              child: Column(children: [...items, const Spacer(), bottomItem]),
            ),
          ),
        );
      },
    );
  }

  /// פס הגלילה מצויר בשוליים שלצד האייקונים ולא ברצועה משלו, שהייתה מזיזה
  /// אותם מאמצע הסרגל אל הקצה שלו.
  Widget _scrolling(Widget child) => ScrollConfiguration(
    behavior: const EdgeScrollbarBehavior.right(reserveGutter: false),
    child: SingleChildScrollView(child: child),
  );
}
