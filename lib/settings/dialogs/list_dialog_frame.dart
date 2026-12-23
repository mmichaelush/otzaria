import 'package:flutter/material.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/dialogs/app_dialog_frame.dart';

/// המונה בכותרת של דיאלוג רשימה ([AppDialogFrame.trailing]).
class ListDialogCounter extends StatelessWidget {
  final String text;

  const ListDialogCounter(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// קו מפריד בין שורות בכרטיס רשימה.
BorderSide listDialogRowDivider(BuildContext context) =>
    BorderSide(color: AppSurfaces.subtleDivider(Theme.of(context).colorScheme));

/// גוף של דיאלוג רשימה עם בורר ושדה חיפוש מעל הרשימה.
///
/// בגוף נמוך ורחב מספיק הבורר והחיפוש יושבים בשורה אחת, כדי שהגובה יישאר
/// לרשימה; אחרת זה מעל זה. ההחלטה לפי המקום שהגוף קיבל בפועל, ולכן גם
/// כשמקלדת וירטואלית נפתחת. העץ זהה בשני המצבים: מעבר ביניהם לא מאבד טקסט,
/// פוקוס או מקום בגלילה.
class ListDialogBody extends StatelessWidget {
  const ListDialogBody({
    super.key,
    required this.chooser,
    this.chooserNote,
    required this.search,
    required this.children,
  });

  /// גוף נמוך מזה הוא "נמוך": חלון בגובה 600 ומטה. בחלון של 720 ומעלה הגוף
  /// גבוה יותר, ושם הפריסה נשארת זה מעל זה.
  static const double lowBodyHeight = 480;

  /// הרוחב לשורה אחת: בורר של כ-190 ושדה חיפוש של כ-280. גדל עם הטקסט.
  static const double oneRowMinWidth = 480;

  final Widget chooser;

  /// הסבר לבחירה בבורר: מתחתיו, ובשורה אחת מתחת לשורה כולה.
  final Widget? chooserNote;
  final Widget search;

  /// מה שמתחת לחיפוש: הרשימה (ב-[Expanded]) והכפתורים.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final gap = AppDensity.of(context).panelPadding;
    return LayoutBuilder(
      builder: (context, constraints) {
        final oneRow =
            constraints.maxHeight < lowBodyHeight &&
            constraints.maxWidth >=
                MediaQuery.textScalerOf(context).scale(oneRowMinWidth);
        final note = chooserNote == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: AppTokens.spaceSM),
                child: chooserNote,
              );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: gap),
            Flex(
              direction: oneRow ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: oneRow
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  flex: oneRow ? 2 : 0,
                  fit: FlexFit.tight,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [chooser, if (!oneRow) ?note],
                  ),
                ),
                SizedBox.square(dimension: gap),
                Flexible(
                  flex: oneRow ? 3 : 0,
                  fit: FlexFit.tight,
                  child: search,
                ),
              ],
            ),
            if (oneRow) ?note,
            ...children,
          ],
        );
      },
    );
  }
}
