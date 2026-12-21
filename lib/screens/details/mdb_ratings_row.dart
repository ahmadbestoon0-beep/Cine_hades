import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/catalog/mdb_ratings.dart';
import '../../data/catalog/tmdb.dart';

/// IMDb / Rotten Tomatoes / Letterboxd chips for the details page. Shows nothing until
/// (and unless) the scores arrive.
class MdbRatingsRow extends StatelessWidget {
  const MdbRatingsRow({super.key, required this.media, this.centered = false});
  final Media media;
  final bool centered;

  static const _order = [('imdb', 'IMDb'), ('tomatoes', 'Rotten Tomatoes'), ('letterboxd', 'Letterboxd')];

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: MdbRatings.of(media),
    builder: (context, snap) {
      final r = snap.data;
      if (r == null || r.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (id, label) in _order)
              if (r[id] != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: VyseColors.surfaceHi,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: VyseColors.stroke),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(label, style: TextStyle(color: VyseColors.textDim, fontSize: 12)),
                    const SizedBox(width: 6),
                    Text(r[id]!, style: const TextStyle(color: VyseColors.star, fontWeight: FontWeight.w800, fontSize: 13)),
                  ]),
                ),
          ],
        ),
      );
    },
  );
}
