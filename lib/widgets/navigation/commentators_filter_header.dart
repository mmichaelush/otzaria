import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:otzaria/theme/app_density.dart';
import 'package:otzaria/theme/app_tokens.dart';

class CommentatorsFilterHeader extends StatelessWidget {
  final VoidCallback onBack;

  const CommentatorsFilterHeader({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    // במצומצם בלי ריפוד מעל ומתחת, וגובה הכותרת הוא יעד הלחיצה של כפתור
    // החזרה (40, ובמגע 48).
    final compact = AppDensity.of(context).isCompact;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppTokens.spaceSM,
        vertical: compact ? 0 : AppTokens.spaceSM,
      ),
      child: SizedBox(
        height: compact ? AppDensity.minTapTarget(context) : 40,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 48, end: 48),
              child: Text(
                'בחירת מפרשים',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(
                icon: const Icon(FluentIcons.arrow_left_24_regular),
                tooltip: 'חזרה למפרשים',
                onPressed: onBack,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
