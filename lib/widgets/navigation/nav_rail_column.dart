import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:otzaria/widgets/navigation/nav_rail_labels.dart';

/// בונה את פריטי הסרגל: [items] למעלה ו-[bottomItem] בתחתית. את `showLabels`
/// יש להעביר לכל `NavRailItem`.
typedef NavRailItemsBuilder =
    ({List<Widget> items, Widget bottomItem}) Function(
      BuildContext context,
      bool showLabels,
    );

/// עמודת סרגל הניווט הצדי: `items` למעלה, `bottomItem` צמוד לתחתית.
///
/// כשגובה החלון קטן מדי (מקלדת וירטואלית פתוחה) העמודה גולשת במקום לחרוג —
/// אין להחליף בחישוב גובה משוער לפריט, שאינו מדויק ומחזיר את החריגה.
///
/// ב-[NavRailLabels.whenAllFit] שמות הפריטים מוסתרים כשהם אינם נכנסים בגובה.
/// הגובה הנדרש נמדד מהפריטים עצמם (max intrinsic height, שבו גם שם מוסתר
/// נספר), ולכן ההכרעה תלויה רק בגובה הזמין ובתוכן ולא במצב הנוכחי: אין
/// הבהוב סביב הסף, וההחלפה נעשית באותו פריים.
class NavRailColumn extends StatelessWidget {
  NavRailColumn({
    super.key,
    required List<Widget> items,
    required Widget bottomItem,
  }) : labels = NavRailLabels.shown,
       builder = ((_, _) => (items: items, bottomItem: bottomItem));

  const NavRailColumn.builder({
    super.key,
    required this.labels,
    required this.builder,
  });

  final NavRailLabels labels;
  final NavRailItemsBuilder builder;

  @override
  Widget build(BuildContext context) {
    return _RailLayoutBuilder(
      labels: labels,
      builder: (context, layout) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: layout.height.isFinite ? layout.height : 0,
            ),
            // Builder: הפריטים קוראים providers, ואלה מותרים רק ב-build.
            child: Builder(
              builder: (context) {
                final content = builder(context, layout.showLabels);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: content.items,
                    ),
                    content.bottomItem,
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

typedef _RailLayout = ({double height, bool showLabels});

/// LayoutBuilder שמוסר גם אם השמות מוצגים, אחרי מדידת הפריטים.
class _RailLayoutBuilder extends AbstractLayoutBuilder<_RailLayout> {
  const _RailLayoutBuilder({required this.labels, required this.builder});

  final NavRailLabels labels;

  @override
  final Widget Function(BuildContext context, _RailLayout layout) builder;

  @override
  _RenderRailLayoutBuilder createRenderObject(BuildContext context) =>
      _RenderRailLayoutBuilder(labels);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRailLayoutBuilder renderObject,
  ) => renderObject.labels = labels;
}

class _RenderRailLayoutBuilder extends RenderBox
    with
        RenderObjectWithChildMixin<RenderBox>,
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<_RailLayout, RenderBox> {
  _RenderRailLayoutBuilder(this._labels);

  NavRailLabels _labels;
  set labels(NavRailLabels value) {
    if (value == _labels) return;
    _labels = value;
    markNeedsLayout();
  }

  bool _labelsFit = true;

  @override
  _RailLayout get layoutInfo => (
    height: constraints.maxHeight,
    showLabels: switch (_labels) {
      NavRailLabels.shown => true,
      NavRailLabels.hidden => false,
      NavRailLabels.whenAllFit => _labelsFit,
    },
  );

  @override
  void performLayout() {
    runLayoutCallback();
    if (_labels == NavRailLabels.whenAllFit) {
      final needed = child!.getMaxIntrinsicHeight(constraints.maxWidth);
      final fit = needed <= constraints.maxHeight;
      if (fit != _labelsFit) {
        _labelsFit = fit;
        runLayoutCallback();
      }
    }
    child!.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(child!.size);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      child?.hitTest(result, position: position) ?? false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child case final child?) context.paintChild(child, offset);
  }
}
