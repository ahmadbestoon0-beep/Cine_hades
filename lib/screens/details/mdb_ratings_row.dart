import 'package:flutter/material.dart';

import '../../data/catalog/mdb_ratings.dart';
import '../../data/catalog/tmdb.dart';

/// IMDb / Rotten Tomatoes / Letterboxd chips for the details page, each in its brand's colours
/// (drawn in code, no image files). Shows nothing until (and unless) the scores arrive.
class MdbRatingsRow extends StatelessWidget {
  const MdbRatingsRow({super.key, required this.media, this.centered = false});
  final Media media;
  final bool centered;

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
          runSpacing: 8,
          children: [
            // IMDb: yellow box, black name and score
            if (r['imdb'] != null)
              _Chip(
                bg: const Color(0xFFF5C518),
                border: const Color(0xFFF5C518),
                text: Colors.black,
                value: r['imdb']!,
                logo: const Text('IMDb', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: -.4)),
              ),
            // Rotten Tomatoes: red box, white tomato and score
            if (r['tomatoes'] != null)
              _Chip(
                bg: const Color(0xFFFA320A),
                border: const Color(0xFFFA320A),
                text: Colors.white,
                value: r['tomatoes']!,
                logo: const _Tomato(),
              ),
            // Letterboxd: dark box, green edge, the three dots
            if (r['letterboxd'] != null)
              _Chip(
                bg: const Color(0xFF14181C),
                border: const Color(0xFF00E054),
                text: Colors.white,
                value: r['letterboxd']!,
                logo: const _Dots(),
              ),
          ],
        ),
      );
    },
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.bg, required this.border, required this.text, required this.value, required this.logo});
  final Color bg, border, text;
  final String value;
  final Widget logo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border, width: 1.4),
      boxShadow: [BoxShadow(color: border.withValues(alpha: .35), blurRadius: 10)],
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      logo,
      const SizedBox(width: 8),
      Text(value, style: TextStyle(color: text, fontWeight: FontWeight.w900, fontSize: 15)),
    ]),
  );
}

/// A white tomato with a green stem, for the red box.
class _Tomato extends StatelessWidget {
  const _Tomato();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 20,
    height: 20,
    child: Stack(alignment: Alignment.center, children: [
      Positioned(
        bottom: 0,
        child: Container(
          width: 18,
          height: 16,
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.elliptical(18, 16))),
        ),
      ),
      Positioned(
        top: 0,
        child: Container(
          width: 8,
          height: 5,
          decoration: const BoxDecoration(color: Color(0xFF3CB043), borderRadius: BorderRadius.all(Radius.circular(3))),
        ),
      ),
    ]),
  );
}

/// Three overlapping dots: orange, green, blue.
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c, double left) => Positioned(
      left: left,
      child: Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
    );
    return SizedBox(
      width: 30,
      height: 14,
      child: Stack(children: [
        dot(const Color(0xFFFF8000), 0),
        dot(const Color(0xFF00E054), 8),
        dot(const Color(0xFF40BCF4), 16),
      ]),
    );
  }
}
