import 'dart:math' as math;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:otzaria/core/messages/common_messages.dart';
import 'package:otzaria/core/ui_snack.dart';
import 'package:otzaria/settings/settings_exports.dart';
import 'package:otzaria/shortcuts/shortcut_helper.dart';
import 'package:otzaria/shortcuts/shortcut_validator.dart';
import 'package:otzaria/shortcuts/view/custom_shortcut_dialog.dart';
import 'package:otzaria/theme/theme_exports.dart';
import 'package:otzaria/widgets/misc/app_menu_exports.dart';
import 'package:otzaria/widgets/dialogs/dialog_teardown.dart';

/// שדה בחירת קיצור דרך שמסנן קיצורים שכבר נמצאים בשימוש.
class ShortcutDropDownTile extends StatefulWidget {
  final String settingKey;
  final String title;
  final String? subtitle;
  final String selected;
  final Widget? leading;
  final Map<String, String> allShortcuts;

  /// ערכי כל הקיצורים כשההורה קרא אותם פעם אחת לכל האריחים; בלעדיהם כל
  /// אריח קורא את כל ההגדרות, ובמסך עם עשרות אריחים זה ריבועי.
  final Map<String, String?>? currentValues;

  const ShortcutDropDownTile({
    super.key,
    required this.settingKey,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.allShortcuts,
    this.leading,
    this.currentValues,
  });

  static Map<String, String?> readCurrentValues() => {
    for (final key in ShortcutValidator.shortcutKeys)
      key: ShortcutValidator.getShortcutValue(key),
  };

  @override
  State<ShortcutDropDownTile> createState() => _ShortcutDropDownTileState();
}

class _ShortcutDropDownTileState extends State<ShortcutDropDownTile> {
  // "ללא קיצור" מחזיר את הפעולה לרשימת "הוסף קיצור" ומשחרר את הצירוף.
  static const _pinnedEntries = [
    AppMenuEntry<String>(
      value: '__custom__',
      label: 'התאמה אישית...',
      icon: FluentIcons.keyboard_24_regular,
    ),
    AppMenuEntry<String>(
      value: '__clear__',
      label: 'ללא קיצור',
      icon: FluentIcons.prohibited_24_regular,
    ),
  ];

  static const double _fieldWidth = 220;

  /// מתחת לרוחב הזה השדה יורד מתחת לכותרת. ב-440 נשארים לכותרת, אחרי השדה
  /// והאייקון, כ-170, וזה מספיק לשמות הפעולות. גדל עם הטקסט.
  static const double _stackedBelowWidth = 440;

  /// מכאן ומעלה הכותרת והשדה מתחלקים בשורה חצי-חצי.
  static const double _halvesFromWidth = 620;

  @override
  Widget build(BuildContext context) {
    // האזנה לשינויים בקיצורים — מבטיחה שה-dropdown יציג את הערך החדש
    // מיד לאחר עדכון, ולא רק לאחר מעבר למסך אחר וחזרה.
    return BlocBuilder<SettingsBloc, SettingsState>(
      buildWhen: (previous, current) => previous.shortcuts != current.shortcuts,
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    // Get current value for this setting
    final currentValue =
        ShortcutValidator.getShortcutValue(widget.settingKey) ??
        widget.selected;

    // Get all shortcuts that are in use by OTHER settings
    final usedShortcuts = <String>{};
    final values =
        widget.currentValues ?? ShortcutDropDownTile.readCurrentValues();
    for (final MapEntry(:key, :value) in values.entries) {
      if (key != widget.settingKey &&
          !ShortcutValidator.canShareShortcut(widget.settingKey, key)) {
        if (value != null && value.isNotEmpty) {
          usedShortcuts.add(value);
        }
      }
    }

    // Filter out shortcuts that are already in use
    final availableShortcuts = <String, String>{};

    for (final entry in widget.allShortcuts.entries) {
      // Include if: it's the current value OR it's not used by others
      if (entry.key == currentValue || !usedShortcuts.contains(entry.key)) {
        availableShortcuts[entry.key] = entry.value;
      }
    }

    // If current value is not in available shortcuts (custom shortcut), add it
    if (!availableShortcuts.containsKey(currentValue) &&
        !widget.allShortcuts.containsKey(currentValue)) {
      availableShortcuts[currentValue] =
          ShortcutHelper.formatShortcutForDisplay(currentValue);
    }

    final density = AppDensity.of(context);
    return Padding(
      padding: density.listRowPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final stacked =
              width <
              math.min(
                MediaQuery.textScalerOf(context).scale(_stackedBelowWidth),
                _halvesFromWidth,
              );
          // מתחת לרוחב הזה חצי השורה צר מהשדה: השדה לוקח את רוחבו, והכותרת
          // את כל השאר.
          final halves = width >= _halvesFromWidth;
          final field = SizedBox(
            width: stacked ? double.infinity : _fieldWidth,
            child: AppDropdownField<String>(
              key: ValueKey('${widget.settingKey}_$currentValue'),
              value: currentValue,
              entries: availableShortcuts.entries
                  .map(
                    (entry) => AppMenuEntry<String>(
                      value: entry.key,
                      label: entry.value,
                    ),
                  )
                  .toList(),
              pinnedEntries: _pinnedEntries,
              onSelected: _handleSelection,
            ),
          );

          final titleSection = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: AppTextStyles.settingTitle),
                    if (widget.subtitle != null &&
                        widget.subtitle!.trim().isNotEmpty) ...[
                      SizedBox(height: density.spacing(AppTokens.spaceXS)),
                      Text(
                        widget.subtitle!,
                        style: AppTextStyles.settingSubtitle,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          // Flex אחד לשני המצבים: כשהחלון עובר את הסף, השדה שומר על הפוקוס.
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: stacked
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              Flexible(
                flex: stacked ? 0 : 1,
                fit: FlexFit.tight,
                child: titleSection,
              ),
              SizedBox.square(
                dimension: stacked
                    ? density.spacing(AppTokens.spaceSMD)
                    : AppTokens.spaceMD,
              ),
              Flexible(
                flex: halves ? 1 : 0,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  heightFactor: 1,
                  child: field,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleSelection(String? newValue) async {
    if (newValue == null || !mounted) return;

    final currentValue =
        ShortcutValidator.getShortcutValue(widget.settingKey) ??
        widget.selected;
    final settingsBloc = context.read<SettingsBloc>();
    String? finalValue = newValue;

    if (newValue == '__clear__') {
      // ריק = "בוטל במפורש", ולכן לא נופלים חזרה לברירת המחדל.
      settingsBloc.add(UpdateShortcut(widget.settingKey, ''));
      return;
    }

    if (newValue == '__custom__') {
      final customShortcut = await showDialogUntilTornDown<String>(
        context: context,
        builder: (context) => CustomShortcutDialog(
          initialShortcut: currentValue,
          actionName: widget.title,
        ),
      );

      if (!mounted) return;

      if (customShortcut != null && customShortcut.isNotEmpty) {
        finalValue = customShortcut;
      } else {
        finalValue = null;
      }
    }

    if (finalValue == null || !mounted) return;

    for (final key in ShortcutValidator.shortcutKeys) {
      if (key != widget.settingKey &&
          !ShortcutValidator.canShareShortcut(widget.settingKey, key)) {
        final usedValue = ShortcutValidator.getShortcutValue(key);
        if (usedValue == finalValue) {
          final conflictingName = ShortcutValidator.shortcutNames[key] ?? key;
          UiSnack.showError(
            CommonMessages.shortcutAlreadyInUse(conflictingName),
          );
          return;
        }
      }
    }

    settingsBloc.add(UpdateShortcut(widget.settingKey, finalValue));
  }
}
