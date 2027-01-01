
import 'package:flutter/material.dart';

import '../../core/layout.dart';
import '../../core/nav.dart' show ShellRoute;
import '../../core/theme.dart';
import '../../data/catalog/collections.dart';
import '../../widgets/common.dart';
import '../../widgets/media_rows.dart' show OutlineCard;
import '../../widgets/page_scrollbar.dart';
import '../../widgets/section_chrome.dart';
import 'collection_detail_page.dart';
import 'collection_widgets.dart';

/// Your collections: titled, ordered sets of films and shows you build yourself — a director's
/// filmography, a top 100, a watchlist for next year — each with its own cover and sharing.
class CollectionsPage extends StatefulWidget {
  const CollectionsPage({super.key});

  @override
  State<CollectionsPage> createState() => _CollectionsPageState();
}

class _CollectionsPageState extends State<CollectionsPage> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  String _q = '';

  @override
  void initState() {
    super.initState();
    Collections.initialize();
    _query.addListener(() => setState(() => _q = _query.text.trim().toLowerCase()));
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final made = await showCollectionEditSheet(context);
    if (made != null && context.mounted) {
      Navigator.of(context).push(ShellRoute(child: CollectionDetailPage(collectionId: made.id, autoAddMovies: made.items.isEmpty)));
    }
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VyseColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Import a collection', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Paste a collection code here'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Import')),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    try {
      final made = await Collections.importCode(code);
      if (!mounted) return;
      showToast(context, const Text('Collection imported', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.download_done_rounded);
      Navigator.of(context).push(ShellRoute(child: CollectionDetailPage(collectionId: made.id)));
    } on FormatException catch (e) {
      if (mounted) showToast(context, Text(e.message, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = Layout.inset(context), right = pageRight(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: PageScrollbar(
        controller: _scroll,
        child: CustomScrollView(controller: _scroll, slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(inset, Layout.topChrome(context) + 18, right, 14),
            sliver: SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // On a phone "Collections" gets the whole line and the buttons go under it:
                // beside them it was squeezed until it broke mid-word ("Collect/ions").
                if (Layout.isPhone(context)) ...[
                  Row(children: [
                    Container(
                      width: 3.5,
                      height: 34,
                      margin: const EdgeInsets.only(top: 3),
                      decoration: BoxDecoration(color: VyseColors.accent, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Collections',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    PillButton(label: 'Import', icon: Icons.ios_share_rounded, onTap: _import),
                    const SizedBox(width: 8),
                    PillButton(label: 'New', icon: Icons.add_rounded, primary: true, onTap: _create),
                  ]),
                ] else
                  Row(children: [
                    Container(
                      width: 3.5,
                      height: 40,
                      margin: const EdgeInsets.only(top: 3),
                      decoration: BoxDecoration(color: VyseColors.accent, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Collections',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                    ),
                    PillButton(label: 'Import', icon: Icons.ios_share_rounded, onTap: _import),
                    const SizedBox(width: 8),
                    PillButton(label: 'New', icon: Icons.add_rounded, primary: true, onTap: _create),
                  ]),
                const SizedBox(height: 4),
                Text('Every saga in one place — yours, your way.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: VyseColors.textDim)),
                const SizedBox(height: 16),
                TextField(
                  controller: _query,
                  decoration: InputDecoration(
                    hintText: 'Search your collections…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: VyseColors.ink.withValues(alpha: .05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                ),
              ]),
            ),
          ),
          ValueListenableBuilder<List<Collection>>(
            valueListenable: Collections.list,
            builder: (context, all, _) {
              if (all.isEmpty) {
                return SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.collections_bookmark_outlined,
                    title: 'No collections yet',
                    body: 'A Nolan marathon, your top 100, a watchlist for next year — build one.',
                    action: ('New collection', _create),
                  ),
                );
              }
              final shown = _q.isEmpty ? all : all.where((c) => c.title.toLowerCase().contains(_q)).toList();
              if (shown.isEmpty) {
                return SliverToBoxAdapter(
                  child: EmptyState(icon: Icons.search_off_rounded, title: 'No matches', body: 'Nothing named "$_q".'),
                );
              }
              // One big cover per row — a shelf of posters reads fine at poster size; a shelf of
              // whole collections needs the room to show what's actually in them.
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 6, right, pageBottom(context)),
                sliver: SliverList.separated(
                  itemCount: shown.length,
                  separatorBuilder: (context, i) => const SizedBox(height: 18),
                  itemBuilder: (context, i) => _CollectionCard(collection: shown[i], colorIndex: all.indexOf(shown[i])),
                ),
              );
            },
          ),
        ]),
      ),
    );
  }
}

/// Border/glow colours a card cycles through, so a grid of collections reads as a wall of
/// distinct, vivid cases rather than one repeated card.
const _cardColors = [
  Color(0xFFE23B6E), Color(0xFF3B9EE2), Color(0xFF8B5CF6), Color(0xFF2FA36B),
  Color(0xFFE2A13B), Color(0xFF3BC9E2), Color(0xFFE2493B), Color(0xFF6E3BE2),
];

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({required this.collection, this.colorIndex = 0});
  final Collection collection;
  final int colorIndex;

  Future<void> _rename(BuildContext context) => showCollectionEditSheet(context, editing: collection);

  Future<void> _delete(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VyseColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete this collection?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Text('"${collection.title}" and its order will be gone. The films and shows in it stay on TMDB, and in My List if they\u2019re there too.', style: TextStyle(color: VyseColors.textDim, fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE5383B)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure == true) await Collections.delete(collection.id);
  }

  @override
  Widget build(BuildContext context) {
    final color = _cardColors[colorIndex % _cardColors.length];
    final phone = Layout.isPhone(context);
    return Container(
      height: phone ? 210 : 260,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .75), width: 1.6),
        boxShadow: [BoxShadow(color: color.withValues(alpha: .3), blurRadius: 22, spreadRadius: -2)],
      ),
      child: OutlineCard(
    label: collection.title,
    radius: 19,
    onTap: () => Navigator.of(context).push(ShellRoute(child: CollectionDetailPage(collectionId: collection.id))),
    onLongPress: () => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit'), onTap: () {
            Navigator.pop(sheet);
            _rename(context);
          }),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE5383B)),
            title: const Text('Delete', style: TextStyle(color: Color(0xFFE5383B))),
            onTap: () {
              Navigator.pop(sheet);
              _delete(context);
            },
          ),
        ]),
      ),
    ),
    builder: (hovered) => Stack(
      fit: StackFit.expand,
      children: [
        CollectionCover(collection: collection),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xE6000000)], stops: [.45, 1]),
          ),
        ),
        Positioned(
          top: 14,
          left: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), borderRadius: BorderRadius.circular(9)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.layers_rounded, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                '${collection.items.length} ${collection.items.length == 1 ? 'FILM' : 'FILMS'}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: .4),
              ),
            ]),
          ),
        ),
        if (collection.visibility != CollectionVisibility.private)
          Positioned(
            top: 14,
            right: 14,
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), shape: BoxShape.circle),
              child: Icon(_visIcon(collection.visibility), size: 14, color: Colors.white),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                collection.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.4, shadows: [Shadow(blurRadius: 12)]),
              ),
              if (collection.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  collection.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
      ),
    );
  }

  IconData _visIcon(CollectionVisibility v) => switch (v) {
    CollectionVisibility.private => Icons.lock_outline_rounded,
    CollectionVisibility.unlisted => Icons.link_rounded,
    CollectionVisibility.public => Icons.public_rounded,
  };
}
