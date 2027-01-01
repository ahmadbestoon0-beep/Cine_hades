import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/catalog/imdb_rating.dart';
import '../data/catalog/tmdb.dart' show Media;

/// The star rating on a card or modal: IMDb's number once fetched (the one people
/// look a title up by), TMDB's small beside it when both are known ([detailed]),
/// and TMDB's alone until IMDb answers. Asks for the title's rating as it builds
/// and rebuilds itself when the answer lands. Empty when the title has no rating.
class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.media,
    this.iconSize = 15,
    this.fontSize = 13,
    this.weight = FontWeight.w700,
    this.color,
    this.textColor,
    this.detailed = false,
  });

  final Media media;
  final double iconSize;
  final double fontSize;
  final FontWeight weight;

  /// The star's colour (the theme's star gold by default); [textColor] the number's,
  /// which a few rows keep dimmer than the star.
  final Color? color;
  final Color? textColor;

  /// Show TMDB's own number small after IMDb's, when both are in.
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    ImdbRatings.warm(media);
    return ValueListenableBuilder<int>(
      valueListenable: ImdbRatings.tick,
      builder: (context, _, _) {
        final imdb = ImdbRatings.ratingOf(media);
        final shown = imdb ?? (media.rating > 0 ? media.rating : null);
        if (shown == null) return const SizedBox.shrink();
        final c = color ?? VyseColors.star;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, color: c, size: iconSize),
            const SizedBox(width: 3),
            Text(shown.toStringAsFixed(1), style: TextStyle(color: textColor ?? c, fontWeight: weight, fontSize: fontSize)),
            if (detailed && imdb != null && media.rating > 0) ...[
              const SizedBox(width: 5),
              Text('TMDB ${media.rating.toStringAsFixed(1)}', style: TextStyle(color: VyseColors.textFaint, fontSize: fontSize - 2)),
            ],
          ],
        );
      },
    );
  }
}
