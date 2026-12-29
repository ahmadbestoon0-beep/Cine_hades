// One folder of your FebBox account, opened: the folders and seasons inside it, and its files —
// a film, an episode — which play in VyseTV's player. A folder inside a folder opens here too,
// as deep as FebBox goes (Movies → a film, Shows → a show → a season → episodes).

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/layout.dart';
import '../../core/nav.dart' show ShellRoute;
import '../../core/theme.dart';
import '../../data/febbox/febbox_cloud.dart';
import '../../data/playback/outside_play.dart' show DirectPlayback;
import '../../widgets/common.dart';
import '../../widgets/page_scrollbar.dart';
import '../../widgets/section_chrome.dart';
import '../search/open_link.dart' show playDirect;
import 'feb_widgets.dart';

class FebFolderPage extends StatefulWidget {
  const FebFolderPage({super.key, this.folder, required this.title});

  /// The FebBox folder to show. Null: the account's root.
  final FebItem? folder;

  /// What the page calls itself: the shelf's name (Movies), or the folder's.
  final String title;

  @override
  State<FebFolderPage> createState() => _FebFolderPageState();
}

class _FebFolderPageState extends State<FebFolderPage> {
  final _scroll = ScrollController();
  final _query = TextEditingController();

  String _q = '';
  bool _loading = true;
  String? _error;
  List<FebItem> _items = const [];

  /// The file whose link is being fetched (its id), while it is.
  String? _opening;

  String get _parentId => widget.folder?.id ?? '0';

  @override
  void initState() {
    super.initState();
    _query.addListener(_typed);
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.removeListener(_typed);
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _typed() {
    final q = _query.text.trim().toLowerCase();
    if (q != _q) setState(() => _q = q);
  }

  Future<void> _load({bool refresh = false}) async {
    if (mounted) setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await FebCloud.list(_parentId, refresh: refresh);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is FebError ? e.message : 'FebBox could not be reached. Check your connection and try again.';
      });
    }
  }

  bool _shown(FebItem item) => _q.isEmpty || item.name.toLowerCase().contains(_q);

  List<FebItem> get _folders => [
    for (final item in _items)
      if (item.isFolder && _shown(item)) item,
  ];

  List<FebItem> get _files => [
    for (final item in _items)
      if (!item.isFolder && _shown(item)) item,
  ];

  void _open(FebItem folder) =>
      Navigator.of(context).push(ShellRoute(child: FebFolderPage(folder: folder, title: folder.title)));

  /// Plays [file]: FebBox's link for it is fetched first (they last a few hours), then the
  /// player opens on it.
  Future<void> _play(FebItem file) async {
    if (_opening != null) return;
    if (!file.isVideo) {
      showToast(
        context,
        Text(
          file.isSubtitle ? '${file.title} is a subtitle file, not a video' : '${file.title} is not a video VyseTV can play',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        icon: Icons.info_outline_rounded,
      );
      return;
    }
    setState(() => _opening = file.id);
    try {
      final link = await FebCloud.link(file);
      if (!mounted) return;
      setState(() => _opening = null);
      await playDirect(
        context,
        DirectPlayback(
          title: file.title,
          url: link.url,
          hls: link.hls,
          label: 'FebBox',
          note: 'From your FebBox · ${widget.title}',
          headers: const {'referer': 'https://www.febbox.com/'},
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _opening = null);
      showToast(
        context,
        Text(
          e is FebError ? e.message : "Couldn't get a link for that file",
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final inset = Layout.inset(context), right = pageRight(context);
    final top = Layout.topChrome(context) + (phone ? 12 : 34);
    final folders = _folders, files = _files;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
        const Positioned(top: -240, right: -180, child: PageGlow()),
        PageScrollbar(
          controller: _scroll,
          child: CustomScrollView(controller: _scroll, slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, top, right, 0),
              sliver: SliverToBoxAdapter(
                child: SectionHeader(
                  title: widget.title,
                  subtitle: _loading ? 'Asking FebBox…' : '${_items.length} ${_items.length == 1 ? 'item' : 'items'} in your FebBox',
                  trailing: PillButton(label: 'Refresh', icon: Icons.refresh_rounded, onTap: () => _load(refresh: true)),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 14, right, 0),
              sliver: SliverToBoxAdapter(
                child: VyseSearchField(controller: _query, hint: 'Search in ${widget.title}…'),
              ),
            ),
            if (_error != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 10, right, pageBottom(context)),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'FebBox is out of reach',
                    body: _error!,
                    action: ('Try again', () => _load(refresh: true)),
                  ),
                ),
              )
            else if (_loading && _items.isEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 22, right, pageBottom(context)),
                sliver: SliverToBoxAdapter(child: _skeleton()),
              )
            else if (folders.isEmpty && files.isEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 0, right, pageBottom(context)),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    icon: _q.isEmpty ? Icons.folder_open_rounded : Icons.search_off_rounded,
                    title: _q.isEmpty ? 'Nothing in here yet' : 'Nothing matches “$_q”',
                    body: _q.isEmpty
                        ? 'Save something into this folder in FebBox, then press Refresh.'
                        : 'Try another word, or clear the search.',
                  ),
                ),
              )
            else ...[
              if (folders.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 18, right, 0),
                  sliver: SliverToBoxAdapter(child: _folderGrid(folders)),
                ),
              if (files.isNotEmpty) ...[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, folders.isEmpty ? 22 : 24, right, 10),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      folders.isEmpty ? 'In this folder' : 'Files',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: VyseColors.textDim, letterSpacing: .2),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 0, right, pageBottom(context)),
                  sliver: SliverList.builder(
                    itemCount: files.length,
                    itemBuilder: (context, i) => FebFileRow(
                      file: files[i],
                      busy: _opening == files[i].id,
                      onTap: () => _play(files[i]),
                    ),
                  ),
                ),
              ] else
                SliverPadding(
                  padding: EdgeInsets.only(bottom: pageBottom(context)),
                  sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
                ),
            ],
          ]),
        ),
        if (_opening != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 26,
            child: Center(
              child: Glass(
                radius: 999,
                solid: true,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Text(
                    'Getting the link from FebBox…',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: VyseColors.text),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _folderGrid(List<FebItem> folders) => LayoutBuilder(
    builder: (context, c) {
      const gap = 12.0;
      final cols = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 620 ? 2 : 1);
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final folder in folders)
            SizedBox(
              width: w,
              child: FebGlassTile(
                title: folder.title,
                sub: folder.added == null ? 'Folder' : _date(folder.added!),
                icon: Icons.folder_rounded,
                tint: _tintFor(folder),
                onTap: () => _open(folder),
              ),
            ),
        ],
      );
    },
  );

  Widget _skeleton() => Row(children: [
    for (var i = 0; i < 3; i++)
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: i == 2 ? 0 : 10),
          child: Shimmer(child: SkeletonBox(width: double.infinity, height: 64, radius: 16)),
        ),
      ),
  ]);

  /// A season or a show reads as a folder; the colours follow the shelf the page was opened from.
  Color _tintFor(FebItem folder) {
    final name = folder.name.toLowerCase();
    if (RegExp(r'(^|\W)(s\d{1,2}|season\s*\d+|specials?)($|\W)').hasMatch(name)) return febMoviesTint;
    if (RegExp(r'(^|\W)(e\d{1,3}|episode\s*\d+)($|\W)').hasMatch(name)) return febShowsTint;
    return VyseColors.accent;
  }
}

/// '12 Dec 2026', for a folder's line.
String _date(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}
