import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/layout.dart';
import '../../core/theme.dart';
import '../../data/catalog/discover.dart' show MediaType, discoverGenres;
import '../../data/catalog/tmdb.dart';
import '../../data/trackers/tracker_hub.dart';
import '../../widgets/common.dart';
import '../../widgets/media_rows.dart' show decodeWidth;
import '../../widgets/section_chrome.dart' show NetImage;
import '../../widgets/star_rating.dart';

/// The accent a browse section wears: Movies take the theme's accent, TV Shows a violet
/// of their own, so the three sections feel distinct whatever theme is on.
Color sectionAccent(MediaType type) => type == MediaType.tv ? const Color(0xFFA78BFA) : VyseColors.accent;

/// A title's first genre names (TMDB ids resolved through the catalogue's own tables).
List<String> genreNames(Media m, {int max = 3}) {
  final out = <String>[];
  for (final id in m.genreIds) {
    for (final g in discoverGenres) {
      if (g.idFor(tv: m.isTv) == id && !out.contains(g.name)) out.add(g.name);
    }
    if (out.length >= max) break;
  }
  return out;
}

/// The featured banner opening a cinematic browse section (Movies / TV Shows): the first
/// backdrop the results offer, dressed as an editorial cover — eyebrow, title, the IMDb
/// rating, genres, a line of the overview and the two actions that matter (its details
/// and My List). The featured title leaves the grid below while this stands (the caller
/// skips it), so nothing shows twice. Tapping the artwork opens the same details.
class CinematicBanner extends StatelessWidget {
  const CinematicBanner({super.key, required this.media, required this.accent, required this.onOpen});

  final Media media;
  final Color accent;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final m = media;
    final phone = Layout.isPhone(context);
    final url = m.backdrop() ?? m.poster();
    final genres = genreNames(m).join(' · ');
    final onAccent = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ? Colors.white : Colors.black;

    return FadeSlideIn(
      offset: 14,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final h = (w * (phone ? .52 : .40)).clamp(210.0, 350.0);
          final wide = w > 720 && m.poster() != null;
          final posterH = h - 40;
          return ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: h,
              child: Stack(fit: StackFit.expand, children: [
                GestureDetector(
                  onTap: onOpen,
                  child: url == null
                      ? ColoredBox(
                          color: VyseColors.surfaceHi,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: Text(m.title,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: VyseColors.textDim)),
                            ),
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: url,
                          httpHeaders: NetImage.effectiveHeaders(url),
                          fit: BoxFit.cover,
                          memCacheWidth: NetImage.note(url, decodeWidth(context, w)),
                          fadeInDuration: const Duration(milliseconds: 350),
                          placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                          errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                        ),
                ),
                const Scrim.bottom(alphas: [.88, .45, 0], stops: [0, .45, .82], color: Colors.black),
                const Scrim.left(alphas: [.66, .25, 0], stops: [0, .5, .78], color: Colors.black),
                // melt the foot of the artwork into the page, so the banner sits in it, not on it
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: h * .3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, VyseColors.bg.withValues(alpha: .8)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: .09)),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(wide ? 26 : 18, 16, wide ? 26 : 18, wide ? 20 : 16),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (wide) ...[
                      Container(
                        width: posterH * (2 / 3),
                        height: posterH,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .55), blurRadius: 26, offset: const Offset(0, 10))],
                          border: Border.all(color: Colors.white.withValues(alpha: .18)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: m.poster()!,
                            httpHeaders: NetImage.effectiveHeaders(m.poster()!),
                            fit: BoxFit.cover,
                            memCacheWidth: NetImage.note(m.poster()!, decodeWidth(context, posterH * 2 / 3)),
                            fadeInDuration: const Duration(milliseconds: 300),
                            placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                            errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                          ),
                        ),
                      ),
                      const SizedBox(width: 22),
                    ],
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'FEATURED · ${m.kind.toUpperCase()}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.2,
                              color: accent,
                              shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
                            ),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                          m.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: phone ? 25 : 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.5,
                            height: 1.05,
                            shadows: const [Shadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 2))],
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          StarRating(media: m, iconSize: 13, fontSize: 12, weight: FontWeight.w700),
                          if (m.year != null) ...[
                            Text('  ·  ', style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 12)),
                            Text(m.year!, style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                          if (genres.isNotEmpty) ...[
                            Text('  ·  ', style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 12)),
                            Flexible(
                              child: Text(genres,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 12)),
                            ),
                          ],
                        ]),
                        if (m.overview.isNotEmpty && h >= 250) ...[
                          const SizedBox(height: 8),
                          Text(m.overview.replaceAll('\n', ' '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: 13, height: 1.35)),
                        ],
                        const SizedBox(height: 14),
                        Row(children: [
                          Pressable(
                            onTap: onOpen,
                            tooltip: 'Details',
                            builder: (context, hovered, pressed) => AnimatedScale(
                              scale: pressed ? .95 : 1,
                              duration: const Duration(milliseconds: 120),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                height: 40,
                                padding: const EdgeInsets.symmetric(horizontal: 17),
                                decoration: BoxDecoration(
                                  color: hovered ? Color.lerp(accent, Colors.white, .14) : accent,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [BoxShadow(color: accent.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))],
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text('Details', style: TextStyle(color: onAccent, fontWeight: FontWeight.w800, fontSize: 14)),
                                  const SizedBox(width: 6),
                                  Icon(Icons.arrow_forward_rounded, size: 16, color: onAccent),
                                ]),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ValueListenableBuilder<Set<String>>(
                            valueListenable: MyList.saved,
                            builder: (context, saved, _) {
                              final on = saved.contains(m.key);
                              return Pressable(
                                onTap: () => TrackerHub.myListToggle(m),
                                tooltip: on ? 'In My List — tap to remove' : 'Add to My List',
                                builder: (context, hovered, pressed) => AnimatedScale(
                                  scale: pressed ? .92 : 1,
                                  duration: const Duration(milliseconds: 120),
                                  child: Glass(
                                    radius: 999,
                                    blur: 16,
                                    opacity: on ? .55 : .45,
                                    padding: const EdgeInsets.all(10),
                                    child: Icon(
                                      on ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
                                      size: 19,
                                      color: on ? accent : Colors.white,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}
