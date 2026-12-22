import 'package:flutter/material.dart';
import 'package:otzaria/theme/app_density.dart';

/// אזור הגלילה של לשונית הגדרות.
///
/// ויופורט של slivers ולא `SingleChildScrollView`: שם כל פריסה מחדש בזמן
/// מתיחה אלסטית מוחקת את המתיחה, והמסך רועד (issue #1386, flutter#145078).
class SettingsTabScrollView extends StatelessWidget {
  const SettingsTabScrollView({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      primary: true,
      slivers: [
        SliverPadding(
          // 16, ובמצומצם 8.
          padding: EdgeInsets.all(AppDensity.of(context).panelPadding),
          sliver: SliverToBoxAdapter(child: child),
        ),
      ],
    );
  }
}
