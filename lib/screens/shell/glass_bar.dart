part of 'shell.dart';

/// The phone's sliding navbar as floating liquid glass: a rounded pill that hovers over the page
/// (the page scrolls and blurs behind it), with a glass capsule that springs to the section you
/// pick. Swipe along it to scroll the sections; hold a finger on it and slide to pick one: the
/// capsule follows your finger, grows a little like a lens, and the section opens when you let go.
class _GlassNavBar extends StatefulWidget {
  const _GlassNavBar({
    required this.items,
    required this.selected,
    required this.onSelect,
    required this.onProfile,
    required this.scroll,
    required this.itemW,
    this.focusNodeFor,
  });

  final List<NavItem> items;
  final String selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onProfile;
  final FocusNode Function(String id)? focusNodeFor;
  final ScrollController scroll;
  final double itemW;

  @override
  State<_GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<_GlassNavBar> {
  /// The entry under the finger while sliding along the bar (null: not sliding).
  int? _lens;

  int get _count => widget.items.length + 1; // (and Profile)
  int get _at => widget.items.indexWhere((s) => s.id == widget.selected);

  void _scrub(double dx) {
    final i = (dx / widget.itemW).floor().clamp(0, _count - 1);
    if (i != _lens) {
      HapticFeedback.selectionClick();
      setState(() => _lens = i);
    }
  }

  void _commit() {
    final i = _lens;
    if (i == null) return;
    setState(() => _lens = null);
    if (i == widget.items.length) {
      widget.onProfile();
    } else if (i != _at) {
      widget.onSelect(widget.items[i].id);
    }
  }

  @override
  Widget build(BuildContext context) {
    const h = 62.0;
    final pad = MediaQuery.paddingOf(context).bottom;
    final ink = VyseColors.ink;
    final glass = !Lean.on; // (blur everywhere; only a TV's lean mode draws a solid pill)
    final radius = BorderRadius.circular(h / 2);
    final lens = _lens != null;
    final capsuleAt = _lens ?? _at;

    final content = SingleChildScrollView(
      controller: widget.scroll,
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPressStart: (d) => _scrub(d.localPosition.dx),
        onLongPressMoveUpdate: (d) => _scrub(d.localPosition.dx),
        onLongPressEnd: (_) => _commit(),
        onLongPressCancel: _commit,
        child: SizedBox(
          width: _count * widget.itemW,
          height: h,
          child: Stack(children: [
            if (capsuleAt >= 0)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 460),
                curve: Curves.easeOutBack,
                left: capsuleAt * widget.itemW + (lens ? 0 : 3),
                width: widget.itemW - (lens ? 0 : 6),
                top: lens ? 2 : 6,
                height: h - (lens ? 4 : 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [ink.withValues(alpha: lens ? .34 : .24), ink.withValues(alpha: lens ? .16 : .09)],
                    ),
                    border: Border.all(color: ink.withValues(alpha: .38), width: 1),
                    boxShadow: [BoxShadow(color: VyseColors.accent.withValues(alpha: .24), blurRadius: 14)],
                  ),
                ),
              ),
            Row(children: [
              for (var i = 0; i < widget.items.length; i++)
                SizedBox(
                  width: widget.itemW,
                  child: _GlassItem(
                    item: widget.items[i],
                    active: i == _at,
                    lifted: _lens == i,
                    onTap: () => widget.onSelect(widget.items[i].id),
                    focusNode: widget.focusNodeFor?.call(widget.items[i].id),
                  ),
                ),
              SizedBox(
                width: widget.itemW,
                child: _GlassItem(
                  item: _profileItem,
                  active: false,
                  lifted: _lens == widget.items.length,
                  onTap: widget.onProfile,
                  focusNode: widget.focusNodeFor?.call('profile'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );

    final body = Container(
      height: h,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: glass ? null : VyseColors.bg.withValues(alpha: .94),
        gradient: glass
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [ink.withValues(alpha: .16), ink.withValues(alpha: .05)])
            : null,
        border: Border.all(color: ink.withValues(alpha: .22), width: 1),
      ),
      child: Stack(children: [
        content,
        // a thin bright edge along the top, like light catching glass
        Positioned(
          top: 0,
          left: 28,
          right: 28,
          height: 1.2,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [ink.withValues(alpha: 0), ink.withValues(alpha: .65), ink.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
      ]),
    );

    // floating: a margin all round, so the page shows beside and under it
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, pad > 0 ? pad * .4 + 6 : 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 26, offset: const Offset(0, 10))],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: glass ? BackdropFilter(filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: body) : body,
        ),
      ),
    );
  }
}

/// A section in the glass bar: its icon and name. It lifts a little under a finger and while the
/// capsule is on it.
class _GlassItem extends StatelessWidget {
  const _GlassItem({required this.item, required this.active, required this.lifted, required this.onTap, this.focusNode});
  final NavItem item;
  final bool active;
  final bool lifted;
  final VoidCallback onTap;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        focusNode: focusNode,
        focusRadius: 24,
        focusInset: const EdgeInsets.all(4),
        builder: (context, _, pressed) => AnimatedScale(
          scale: pressed ? .9 : (lifted ? 1.2 : (active ? 1.05 : 1)),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            _NavIcon(item: item, active: active || lifted, color: active || lifted ? VyseColors.text : VyseColors.textDim, size: 22),
            const SizedBox(height: 3),
            Text(item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active || lifted ? FontWeight.w700 : FontWeight.w500,
                  color: active || lifted ? VyseColors.text : VyseColors.textDim,
                )),
          ]),
        ),
      );
}

/// Tablet and computer: the side rail as a floating glass panel (the page shows and blurs behind
/// it). A TV keeps its plain rail.
class _GlassRailFrame extends StatelessWidget {
  const _GlassRailFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (tvLook || Lean.on) return child;
    final ink = VyseColors.ink;
    final radius = BorderRadius.circular(30);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 26, offset: const Offset(0, 10))],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [ink.withValues(alpha: .15), ink.withValues(alpha: .04)]),
                border: Border.all(color: ink.withValues(alpha: .2), width: 1),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
