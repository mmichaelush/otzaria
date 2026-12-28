// The marker under the same random updates as the notes and the plugins, see
// random_updates_run.dart for a longer run.
import 'package:otzaria/marker/models/marker_highlight.dart';
import 'package:otzaria/marker/services/marker_relocate.dart';

import '../book_common/text_anchor/random_updates_model.dart';
import '../book_common/text_anchor/random_updates_run.dart';

void main() => testRandomUpdates([MarkerConsumer.new]);

class MarkerConsumer extends Consumer {
  @override
  String get name => 'marker';
  List<MarkerSegment> segments = [];

  @override
  Future<void> restart() async => segments = [
    for (final s in segments) MarkerSegment.fromJson(s.toJson()),
  ];

  @override
  Future<bool> create(Doc doc, Target t) async {
    segments = [];
    for (final id in t.paraIds) {
      final i = doc.indexOf(id);
      final g = doc.paras[i].g;
      final chosen = [
        for (var k = 0; k < g.length; k++)
          if (t.ids.contains(g[k].id)) k,
      ];
      if (chosen.isEmpty) continue;
      segments.add(
        MarkerSegment(
          sectionIndex: i,
          range: sourceAnchor(doc.paras[i].text, chosen.first, chosen.last + 1),
        ),
      );
    }
    if (segments.isEmpty) return false;
    // what the app does right after a mark: check it against the whole book
    segments =
        relocateMarkerSegments(segments, MarkerParagraphs(doc.lines)) ??
        segments;
    return true;
  }

  @override
  Future<Seen> see(Doc doc) async {
    segments =
        relocateMarkerSegments(segments, MarkerParagraphs(doc.lines)) ??
        segments;
    final active = segments.every((s) => s.status == MarkerAnchorStatus.active);
    final painted = <int>{};
    if (active) {
      for (final s in segments) {
        final g = doc.paras[s.sectionIndex].g;
        for (var i = s.start; i < s.end; i++) {
          painted.add(g[i].id);
        }
      }
    }
    return Seen(
      painted: painted,
      clicked: {if (active) 'm'},
      navigatesTo: active ? doc.paras[segments.first.sectionIndex].id : null,
      located: active,
      status: segments.map((s) => s.status.name).toSet().join('+'),
    );
  }
}
