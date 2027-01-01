import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/layout.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../data/catalog/coming.dart';
import '../../widgets/common.dart';
import '../../widgets/media_rows.dart' show PosterSkeleton, decodeWidth;
import '../../widgets/page_scrollbar.dart';
import '../../widgets/section_chrome.dart' show EmptyState, NetImage, SectionHeader, VyseSearchField;
import '../details/details_page.dart' show openAnime;

/// The Coming Soon tab: everything still to come, counted down to the second.
/// Movies, TV Shows and Anime under one glass switch; a swipeable stage with the
/// artwork big and the countdown alive, a poster row to jump between them, and a
/// list of the rest. Its search only ever looks at what is still coming.
class ComingPage extends StatefulWidget {
  const ComingPage({super.key});

  @override
  State<ComingPage> createState() => _ComingPageState();
}

const _kindLabels = ['Movies', 'TV Shows', 'Anime'];
const _tvAccent = Color(0xFFA78BFA);
const _animeAccent = Color(0xFFF9A8C4);
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String _two(int n) => n.toString().padLeft(2, '0');
String _dateShort(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';
String _dateLong(DateTime d) => '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}, ${d.year}';

class _ComingPageState extends State<ComingPage> {
  int _kind = 0; // 0 movies, 1 shows, 2 anime
  final _cache = <int, List<ComingItem>>{};
  final _failed = <int>{};
  final _loading = <int>{};
  int _selected = 0;
  String _query = '';

  final _pages = PageController();
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _now = ValueNotifier<DateTime>(DateTime.now());
  Timer? _timer;

  Color get _accent => _kind == 1 ? _tvAccent : (_kind == 2 ? _animeAccent : VyseColors.accent);
  List<ComingItem> get _items => _cache[_kind] ?? const [];
  List<ComingItem> get _shown {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return [for (final it in _items) if (it.title.toLowerCase().contains(q)) it];
  }

  bool get _searching => _query.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() => _query = _search.text));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _now.value = DateTime.now();
    });
    _load(0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    _scroll.dispose();
    _search.dispose();
    _now.dispose();
    super.dispose();
  }

  Future<void> _load(int kind) async {
    if (_cache.containsKey(kind) || _loading.contains(kind)) return;
    _loading.add(kind);
    if (mounted) setState(() {});
    try {
      final items = switch (kind) {
        1 => await Coming.shows(),
        2 => await Coming.anime(),
        _ => await Coming.movies(),
      };
      _cache[kind] = items;
      _failed.remove(kind);
    } catch (_) {
      _failed.add(kind);
    } finally {
      _loading.remove(kind);
      if (mounted) setState(() {});
    }
  }

  void _pick(int kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _selected = 0;
    });
    _load(kind);
    if (_pages.hasClients) _pages.jumpToPage(0);
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    }
  }

  void _goTo(int index) {
    setState(() => _selected = index);
    if (_pages.hasClients) {
      _pages.animateToPage(index, duration: const Duration(milliseconds: 480), curve: Curves.easeOutCubic);
    }
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    }
  }

  void _open(ComingItem item) {
    if (item.anime != null) {
      openAnime(context, item.anime!);
    } else if (item.media != null) {
      openDetails(context, item.media!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final side = phone ? 16.0 : Layout.inset(context);
    final right = phone ? 16.0 : 40.0;
    final top = Layout.topChrome(context) + (phone ? 12 : 26);
    final loading = _loading.contains(_kind);
    final failed = _failed.contains(_kind);
    final items = _shown;
    final accent = _accent;
    final stageItems = _items.take(12).toList();

    return ColoredBox(
      color: VyseColors.bg,
      child: PageScrollbar(
        controller: _scroll,
        child: CustomScrollView(controller: _scroll, slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, top, right, 0),
            sliver: SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SectionHeader(
                  title: 'Coming Soon',
                  subtitle: _items.isEmpty
                      ? 'Every premiere worth waiting for'
                      : 'Next: ${_items.first.title} · ${_dateShort(_items.first.date)}',
                  trailing: IconButton(
                    tooltip: 'Refresh',
                    onPressed: loading
                        ? null
                        : () {
                            _cache.remove(_kind);
                            _failed.remove(_kind);
                            _load(_kind);
                          },
                    icon: Icon(Icons.refresh_rounded, color: VyseColors.textDim),
                  ),
                ),
                const SizedBox(height: 18),
                _KindSwitch(kind: _kind, accent: accent, onPick: _pick),
                const SizedBox(height: 12),
                VyseSearchField(controller: _search, hint: 'Search upcoming ${_kindLabels[_kind].toLowerCase()}…', height: phone ? 46 : 44),
                const SizedBox(height: 18),
              ]),
            ),
          ),
          if (loading && _items.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, right, 0),
              sliver: SliverToBoxAdapter(
                child: Column(children: [
                  Container(
                    height: (MediaQuery.sizeOf(context).width * .98).clamp(340.0, 470.0),
                    decoration: BoxDecoration(color: VyseColors.surface, borderRadius: BorderRadius.circular(24)),
                  ),
                  const SizedBox(height: 16),
                  const AspectRatio(aspectRatio: 2 / 3, child: PosterSkeleton()),
                ]),
              ),
            )
          else if (failed && _items.isEmpty)
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.wifi_off_rounded,
                title: "Couldn't load what's coming",
                body: 'Check your connection and try again.',
                action: (
                  'Retry',
                  () {
                    _failed.remove(_kind);
                    _load(_kind);
                  },
                ),
              ),
            )
          else if (_items.isEmpty)
            const SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.hourglass_top_rounded,
                title: 'Nothing on the horizon',
                body: 'No upcoming titles right now. Check back soon.',
              ),
            )
          else if (_searching)
            SliverToBoxAdapter(
              child: items.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nothing coming matches "$_query"',
                      body: 'Only upcoming ${_kindLabels[_kind].toLowerCase()} are searched here — released titles live in Search.',
                      action: ('Clear search', () => _search.clear()),
                    )
                  : Padding(
                      padding: EdgeInsets.fromLTRB(side, 0, right, 0),
                      child: _ComingList(items: _shown, now: _now, accent: accent, onOpen: _open, onJump: _open),
                    ),
            )
          else ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, right, 0),
              sliver: SliverToBoxAdapter(
                child: Column(children: [
                  _Stage(
                    items: stageItems,
                    controller: _pages,
                    accent: accent,
                    now: _now,
                    onOpen: _open,
                    onPage: (i) => setState(() => _selected = i),
                  ),
                  const SizedBox(height: 12),
                  _Dots(count: stageItems.length, selected: _selected, accent: accent),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 168,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      itemCount: stageItems.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => _PosterThumb(
                        item: stageItems[i],
                        selected: i == _selected,
                        accent: accent,
                        onTap: () => _goTo(i),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(children: [
                    Text('All upcoming', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -.3)),
                    const SizedBox(width: 10),
                    Text('${_items.length} titles', style: TextStyle(fontSize: 12.5, color: VyseColors.textFaint)),
                  ]),
                  const SizedBox(height: 12),
                ]),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, right, phone ? 110 + MediaQuery.paddingOf(context).bottom : 48),
              sliver: SliverToBoxAdapter(
                child: _ComingList(
                  items: _items,
                  now: _now,
                  accent: accent,
                  onOpen: _open,
                  onJump: (it) {
                    final i = stageItems.indexOf(it);
                    if (i >= 0) {
                      _goTo(i);
                    } else {
                      _open(it);
                    }
                  },
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Movies / TV Shows / Anime: one glass bar, a pill sliding under the pick.
class _KindSwitch extends StatelessWidget {
  const _KindSwitch({required this.kind, required this.accent, required this.onPick});
  final int kind;
  final Color accent;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Glass(
        radius: 16,
        blur: 18,
        opacity: .5,
        padding: const EdgeInsets.all(4),
        borderColor: accent.withValues(alpha: .22),
        child: LayoutBuilder(
          builder: (context, c) {
            final segW = c.maxWidth / 3;
            return Stack(children: [
              AnimatedPositioned(
                left: segW * kind,
                top: 0,
                bottom: 0,
                width: segW,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: Container(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: .45)),
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: Pressable(
                      onTap: () => onPick(i),
                      tooltip: _kindLabels[i],
                      builder: (context, hovered, pressed) => AnimatedScale(
                        scale: pressed ? .96 : 1,
                        duration: const Duration(milliseconds: 120),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                            if (i == 2)
                              Text('ヴ',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: i == kind || hovered ? VyseColors.text : VyseColors.textDim)),
                            if (i < 2)
                              Icon(i == 0 ? Icons.movie_creation_rounded : Icons.tv_rounded,
                                  size: 17, color: i == kind || hovered ? VyseColors.text : VyseColors.textDim),
                            const SizedBox(width: 7),
                            Text(_kindLabels[i],
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: i == kind ? FontWeight.w800 : FontWeight.w600,
                                    color: i == kind || hovered ? VyseColors.text : VyseColors.textDim)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ]);
          },
        ),
      );
}

/// The stage: swipe through the soonest premieres, artwork big, countdown alive.
class _Stage extends StatelessWidget {
  const _Stage({required this.items, required this.controller, required this.accent, required this.now, required this.onOpen, required this.onPage});
  final List<ComingItem> items;
  final PageController controller;
  final Color accent;
  final ValueNotifier<DateTime> now;
  final ValueChanged<ComingItem> onOpen;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final h = (w * .98).clamp(340.0, 470.0);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: SizedBox(
          height: h,
          child: PageView.builder(
        controller: controller,
        itemCount: items.length,
        onPageChanged: onPage,
            itemBuilder: (context, i) => _StagePage(item: items[i], accent: accent, now: now, onOpen: () => onOpen(items[i])),
          ),
        ),
      ),
    );
  }
}

class _StagePage extends StatelessWidget {
  const _StagePage({required this.item, required this.accent, required this.now, required this.onOpen});
  final ComingItem item;
  final Color accent;
  final ValueNotifier<DateTime> now;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final url = item.backdrop ?? item.poster;
    final onAccent = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ? Colors.white : Colors.black;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(fit: StackFit.expand, children: [
        GestureDetector(
          onTap: onOpen,
          child: url == null
              ? ColoredBox(color: VyseColors.surfaceHi)
              : CachedNetworkImage(
                  imageUrl: url,
                  httpHeaders: NetImage.effectiveHeaders(url),
                  fit: BoxFit.cover,
                  memCacheWidth: NetImage.note(url, decodeWidth(context, MediaQuery.sizeOf(context).width)),
                  fadeInDuration: const Duration(milliseconds: 300),
                  placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                  errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                ),
        ),
        const Scrim.bottom(alphas: [.92, .5, 0], stops: [0, .5, .85], color: Colors.black),
        const Scrim.left(alphas: [.55, .18, 0], stops: [0, .45, .75], color: Colors.black),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (item.poster != null) ...[
                Container(
                  width: 104,
                  height: 156,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .55), blurRadius: 24, offset: const Offset(0, 10))],
                    border: Border.all(color: Colors.white.withValues(alpha: .18)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedNetworkImage(
                      imageUrl: item.poster!,
                      httpHeaders: NetImage.effectiveHeaders(item.poster!),
                      fit: BoxFit.cover,
                      memCacheWidth: NetImage.note(item.poster!, decodeWidth(context, 104)),
                      fadeInDuration: const Duration(milliseconds: 250),
                      placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                      errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${item.kindLabel.toUpperCase()} · ${_dateShort(item.date).toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          color: accent,
                          shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    item.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                      height: 1.08,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 2))],
                    ),
                  ),
                  if (item.genres.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(item.genres.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 12.5)),
                  ],
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            _Countdown(target: item.date, now: now, accent: accent),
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
              const Spacer(),
              Text(_dateLong(item.date),
                  style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// The live countdown: days big, then hours/minutes/seconds in glass cells,
/// the seconds rolling over with a small slide every tick.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.target, required this.now, required this.accent});
  final DateTime target;
  final ValueNotifier<DateTime> now;
  final Color accent;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime>(
        valueListenable: now,
        builder: (context, n, _) {
          var diff = target.difference(n);
          if (diff.isNegative) diff = Duration.zero;
          final days = diff.inDays;
          final hours = diff.inHours % 24;
          final mins = diff.inMinutes % 60;
          final secs = diff.inSeconds % 60;
          final out = days == 0 && diff.inSeconds <= 0;
          Widget cell(String value, String label, {bool rolling = false, Color? tint}) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: (tint ?? Colors.white).withValues(alpha: .16)),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  rolling
                      ? AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(
                                begin: const Offset(0, .35),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                              child: child,
                            ),
                          ),
                          child: Text(value,
                              key: ValueKey(value),
                              style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  fontFeatures: [FontFeature.tabularFigures()])),
                        )
                      : Text(value,
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()])),
                  Text(label,
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: Colors.white.withValues(alpha: .55))),
                ]),
              );
          return Row(mainAxisSize: MainAxisSize.min, children: [
            if (out)
              Text('OUT NOW',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 2.5, color: accent))
            else ...[
              cell('$days', days == 1 ? 'DAY' : 'DAYS', tint: accent),
              const SizedBox(width: 8),
              cell(_two(hours), 'HRS'),
              const SizedBox(width: 8),
              cell(_two(mins), 'MIN'),
              const SizedBox(width: 8),
              cell(_two(secs), 'SEC', rolling: true, tint: accent),
            ],
          ]);
        },
      );
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.selected, required this.accent});
  final int count;
  final int selected;
  final Color accent;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: i == selected ? 22 : 7,
              height: 7,
              margin: EdgeInsets.only(right: i == count - 1 ? 0 : 6),
              decoration: BoxDecoration(
                color: i == selected ? accent : Colors.white.withValues(alpha: .28),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
        ],
      );
}

class _PosterThumb extends StatelessWidget {
  const _PosterThumb({required this.item, required this.selected, required this.accent, required this.onTap});
  final ComingItem item;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 92,
        child: Pressable(
          onTap: onTap,
          tooltip: item.title,
          builder: (context, hovered, pressed) => AnimatedScale(
            scale: pressed ? .95 : (selected ? 1.04 : 1),
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: selected ? accent : Colors.white.withValues(alpha: .08), width: selected ? 2 : 1),
                    boxShadow: selected ? [BoxShadow(color: accent.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))] : null,
                    color: VyseColors.surfaceHi,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: item.poster == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(item.title,
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: VyseColors.textDim)),
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: item.poster!,
                            httpHeaders: NetImage.effectiveHeaders(item.poster!),
                            fit: BoxFit.cover,
                            memCacheWidth: NetImage.note(item.poster!, decodeWidth(context, 92)),
                            fadeInDuration: const Duration(milliseconds: 250),
                            placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                            errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: selected ? VyseColors.text : VyseColors.textDim, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        ),
      );
}

/// The rest of what's coming, soonest first: poster, name, the day, and a live
/// little countdown. A tap lifts it onto the stage (or opens it when searching).
class _ComingList extends StatelessWidget {
  const _ComingList({required this.items, required this.now, required this.accent, required this.onOpen, required this.onJump});
  final List<ComingItem> items;
  final ValueNotifier<DateTime> now;
  final Color accent;
  final ValueChanged<ComingItem> onOpen;
  final ValueChanged<ComingItem> onJump;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: VyseColors.ink.withValues(alpha: .06)),
            _ComingRow(item: items[i], now: now, accent: accent, onTap: () => onJump(items[i])),
          ],
        ],
      );
}

class _ComingRow extends StatelessWidget {
  const _ComingRow({required this.item, required this.now, required this.accent, required this.onTap});
  final ComingItem item;
  final ValueNotifier<DateTime> now;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        tooltip: item.title,
        builder: (context, hovered, pressed) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: hovered ? VyseColors.ink.withValues(alpha: .05) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 48,
                height: 72,
                child: item.poster == null
                    ? ColoredBox(color: VyseColors.surfaceHi)
                    : CachedNetworkImage(
                        imageUrl: item.poster!,
                        httpHeaders: NetImage.effectiveHeaders(item.poster!),
                        fit: BoxFit.cover,
                        memCacheWidth: NetImage.note(item.poster!, decodeWidth(context, 48)),
                        fadeInDuration: const Duration(milliseconds: 250),
                        placeholder: (_, _) => ColoredBox(color: VyseColors.surfaceHi),
                        errorWidget: (_, _, _) => ColoredBox(color: VyseColors.surfaceHi),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(item.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 3),
                Text(
                  [_dateShort(item.date), if (item.genres.isNotEmpty) item.genres.join(' · ')].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: VyseColors.textDim),
                ),
              ]),
            ),
            const SizedBox(width: 10),
            ValueListenableBuilder<DateTime>(
              valueListenable: now,
              builder: (context, n, _) {
                var diff = item.date.difference(n);
                if (diff.isNegative) diff = Duration.zero;
                final label = diff.inDays >= 1
                    ? 'in ${diff.inDays}d'
                    : '${_two(diff.inHours)}:${_two(diff.inMinutes % 60)}:${_two(diff.inSeconds % 60)}';
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: .3)),
                  ),
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                );
              },
            ),
          ]),
        ),
      );
}
