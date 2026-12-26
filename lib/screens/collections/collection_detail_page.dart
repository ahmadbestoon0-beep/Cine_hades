import 'dart:io';

import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/layout.dart';
import '../../core/nav.dart' show openDetails;
import '../../core/theme.dart';
import '../../data/catalog/collections.dart';
import '../../data/catalog/tmdb.dart';
import '../../widgets/common.dart';
import '../../widgets/media_rows.dart' show CardName, PosterCard, PosterGridDelegate;
import '../../widgets/page_scrollbar.dart';
import '../../widgets/section_chrome.dart' show EmptyState, pageBottom, pageRight;
import 'collection_widgets.dart';

/// One collection: its cover and description, its posters in your order, and the tools to build
/// it — add and remove titles, drag them into order, change the cover, share it.
class CollectionDetailPage extends StatefulWidget {
  const CollectionDetailPage({super.key, required this.collectionId, this.autoAddMovies = false});
  final String collectionId;

  /// Opens the Add sheet as soon as this page appears — for a collection you just created, so
  /// you go straight from naming it to adding its first titles.
  final bool autoAddMovies;

  @override
  State<CollectionDetailPage> createState() => _CollectionDetailPageState();
}

class _CollectionDetailPageState extends State<CollectionDetailPage> {
  bool _reordering = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.autoAddMovies) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = Collections.of(widget.collectionId);
        if (mounted && c != null) _addMovies(c);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _edit(Collection c) => showCollectionEditSheet(context, editing: c);

  Future<void> _changeCover(Collection c) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = res?.files.single.path;
    if (path == null) return;
    await Collections.setCover(c.id, File(path));
  }

  Future<void> _share(Collection c) async {
    if (c.visibility == CollectionVisibility.private) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: VyseColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('This collection is private', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: Text('Make it unlisted to get a share code. Only people you give the code to can import it — it\u2019s not listed anywhere in the app.', style: TextStyle(color: VyseColors.textDim, fontSize: 13)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Make unlisted')),
          ],
        ),
      );
      if (go != true) return;
      await Collections.setVisibility(c.id, CollectionVisibility.unlisted);
    }
    final code = Collections.exportCode(widget.collectionId);
    if (code == null || !mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: VyseColors.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Share this collection', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Anyone who pastes this code into CineHades (Collections \u2192 Import) gets their own copy of the list. The custom cover picture doesn\u2019t travel with it — they\u2019ll see the poster collage.', style: TextStyle(fontSize: 12.5, color: VyseColors.textDim)),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: VyseColors.ink.withValues(alpha: .05), borderRadius: BorderRadius.circular(12)),
            child: SelectableText(code, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy code'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                showToast(sheet, const Text('Copied', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.check_rounded);
              },
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _addMovies(Collection c) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: VyseColors.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (sheet) => _AddToCollectionSheet(collectionId: c.id),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<Collection>>(
    valueListenable: Collections.list,
    builder: (context, all, _) {
      final c = all.where((x) => x.id == widget.collectionId).firstOrNull;
      if (c == null) {
        // deleted from under us (or on another device): nothing left to show
        return const Scaffold(body: SizedBox.shrink());
      }
      final inset = Layout.inset(context), right = pageRight(context);
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: PageScrollbar(
          controller: _scroll,
          child: CustomScrollView(controller: _scroll, slivers: [
            SliverToBoxAdapter(child: _Header(collection: c, onEdit: () => _edit(c), onCover: () => _changeCover(c), onShare: () => _share(c))),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 4, right, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Text('${c.items.length} title${c.items.length == 1 ? '' : 's'}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: VyseColors.textDim)),
                  const Spacer(),
                  if (c.items.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() => _reordering = !_reordering),
                      icon: Icon(_reordering ? Icons.check_rounded : Icons.swap_vert_rounded, size: 18),
                      label: Text(_reordering ? 'Done' : 'Reorder'),
                    ),
                  PillButton(label: 'Add', icon: Icons.add_rounded, primary: true, onTap: () => _addMovies(c)),
                ]),
              ),
            ),
            if (c.items.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.movie_filter_outlined,
                  title: 'Nothing in here yet',
                  body: 'Add the films and shows that belong in "${c.title}".',
                  action: ('Add titles', () => _addMovies(c)),
                ),
              )
            else if (_reordering)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 10, right, pageBottom(context)),
                sliver: SliverToBoxAdapter(child: _ReorderGrid(collection: c)),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 10, right, pageBottom(context)),
                sliver: SliverGrid(
                  gridDelegate: PosterGridDelegate(maxCrossAxisExtent: 150, extra: CardName.heightOf(context), mainAxisSpacing: 14, crossAxisSpacing: 14),
                  delegate: SliverChildBuilderDelegate(
                    childCount: c.items.length,
                    (context, i) => PosterCard(media: c.items[i], heroTag: 'coll-${c.id}-${c.items[i].key}', named: true),
                  ),
                ),
              ),
          ]),
        ),
      );
    },
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.collection, required this.onEdit, required this.onCover, required this.onShare});
  final Collection collection;
  final VoidCallback onEdit;
  final VoidCallback onCover;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final h = phone ? 200.0 : 260.0;
    return SizedBox(
      height: h + Layout.topChrome(context),
      child: Stack(fit: StackFit.expand, children: [
        Positioned.fill(child: CollectionCover(collection: collection)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCC050609), Color(0x33050609), Color(0xF2050609)], stops: [0, .4, 1]),
          ),
        ),
        Positioned(
          top: Layout.topChrome(context) + 10,
          left: Layout.inset(context),
          child: _BackCircle(onTap: () => Navigator.of(context).maybePop()),
        ),
        Positioned(
          left: Layout.inset(context),
          right: pageRight(context),
          bottom: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(collection.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.6)),
              if (collection.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(collection.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: VyseColors.textDim)),
              ],
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                PillButton(label: 'Edit', icon: Icons.edit_outlined, onTap: onEdit),
                PillButton(label: 'Cover', icon: Icons.image_outlined, onTap: onCover),
                PillButton(label: 'Share', icon: Icons.ios_share_rounded, onTap: onShare),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Reorder mode: drag a poster to move it, tap the X to remove it. No tap-to-open here, so a
/// drag never fights a details page opening underneath it.
/// A plain round back button over the cover image, since this page's own header has no app bar.
class _BackCircle extends StatelessWidget {
  const _BackCircle({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black.withValues(alpha: .5),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.all(9),
        child: Icon(Icons.arrow_back_rounded, size: 20, color: Colors.white),
      ),
    ),
  );
}

class _ReorderGrid extends StatelessWidget {
  const _ReorderGrid({required this.collection});
  final Collection collection;

  @override
  Widget build(BuildContext context) {
    const extent = 150.0;
    return ReorderableWrap(
      itemExtent: extent,
      spacing: 14,
      runSpacing: 18,
      itemCount: collection.items.length,
      onReorder: (oldIndex, newIndex) => Collections.reorder(collection.id, oldIndex, newIndex),
      itemBuilder: (context, i) {
        final m = collection.items[i];
        return SizedBox(
          key: ValueKey(m.key),
          width: extent,
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: VyseColors.surface),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: m.posterPath == null
                      ? Center(child: Icon(Icons.movie_outlined, color: VyseColors.textFaint))
                      : Image.network(m.poster() ?? '', fit: BoxFit.cover),
                ),
              ),
              Positioned(
                top: 6,
                right: 6,
                child: GestureDetector(
                  onTap: () => Collections.removeMedia(collection.id, m.key),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// A simple drag-to-reorder wrap: no extra package, built from [Draggable] and [DragTarget] on
/// each tile. Good for the handful of dozens of posters a collection holds, not thousands.
class ReorderableWrap extends StatelessWidget {
  const ReorderableWrap({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.onReorder,
    required this.itemExtent,
    this.spacing = 8,
    this.runSpacing = 8,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final void Function(int oldIndex, int newIndex) onReorder;
  final double itemExtent;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: spacing,
    runSpacing: runSpacing,
    children: [
      for (var i = 0; i < itemCount; i++)
        DragTarget<int>(
          onWillAcceptWithDetails: (d) => d.data != i,
          onAcceptWithDetails: (d) => onReorder(d.data, i),
          builder: (context, candidate, _) => AnimatedScale(
            scale: candidate.isNotEmpty ? 1.06 : 1,
            duration: const Duration(milliseconds: 120),
            child: LongPressDraggable<int>(
              data: i,
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(width: itemExtent, child: AspectRatio(aspectRatio: 2 / 3, child: itemBuilder(context, i))),
              ),
              childWhenDragging: Opacity(opacity: .25, child: itemBuilder(context, i)),
              child: itemBuilder(context, i),
            ),
          ),
        ),
    ],
  );
}

/// Search and add: opens from "Add" on a collection, adds a title with one tap.
class _AddToCollectionSheet extends StatefulWidget {
  const _AddToCollectionSheet({required this.collectionId});
  final String collectionId;

  @override
  State<_AddToCollectionSheet> createState() => _AddToCollectionSheetState();
}

class _AddToCollectionSheetState extends State<_AddToCollectionSheet> {
  final _text = TextEditingController();
  bool _tv = false;
  Future<List<Media>>? _results;

  void _search(String q) {
    if (q.trim().isEmpty) {
      setState(() => _results = null);
      return;
    }
    setState(() => _results = Tmdb.search(q, tv: _tv));
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    initialChildSize: .85,
    minChildSize: .5,
    maxChildSize: .95,
    expand: false,
    builder: (sheet, scroll) => Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.viewInsetsOf(sheet).bottom),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: _text,
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: 'Search to add\u2026',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: VyseColors.ink.withValues(alpha: .05),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Films')), ButtonSegment(value: true, label: Text('TV'))],
            selected: {_tv},
            onSelectionChanged: (s) {
              setState(() => _tv = s.first);
              _search(_text.text);
            },
          ),
        ]),
        const SizedBox(height: 10),
        Expanded(
          child: _results == null
              ? Center(child: Text('Search for a title to add it', style: TextStyle(color: VyseColors.textDim)))
              : FutureBuilder<List<Media>>(
                  future: _results,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
                    final list = snap.data ?? const [];
                    if (list.isEmpty) return Center(child: Text('No results', style: TextStyle(color: VyseColors.textDim)));
                    return ValueListenableBuilder<List<Collection>>(
                      valueListenable: Collections.list,
                      builder: (context, all, _) {
                        final have = (all.where((c) => c.id == widget.collectionId).firstOrNull?.items ?? const []).map((m) => m.key).toSet();
                        return ListView.builder(
                          controller: scroll,
                          itemCount: list.length,
                          itemBuilder: (context, i) {
                            final m = list[i];
                            final added = have.contains(m.key);
                            return ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(width: 40, height: 58, child: m.poster() == null ? ColoredBox(color: VyseColors.ink.withValues(alpha: .08)) : Image.network(m.poster()!, fit: BoxFit.cover)),
                              ),
                              title: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(m.year ?? '', style: TextStyle(color: VyseColors.textDim, fontSize: 12)),
                              trailing: IconButton(
                                icon: Icon(added ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, color: added ? VyseColors.accent : null),
                                onPressed: added ? null : () => Collections.addMedia(widget.collectionId, m),
                              ),
                              onTap: () => openDetails(context, m),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ]),
    ),
  );
}
