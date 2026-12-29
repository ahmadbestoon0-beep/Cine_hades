// The Feb tab: your own FebBox library, as glass folders.
//
// FebBox keeps what you put in it — the Movies, Shows and Anime folders you and the people you
// share with fill up — and this page asks it, with the account signed in here, and puts the
// three of them first. Everything else in the account is under them, so a collaboration folder
// named anything at all is still a tap away. Nothing is copied into VyseTV: the tab reads what
// FebBox has each time it is opened (and when Refresh is pressed, after you upload).

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/layout.dart';
import '../../core/nav.dart' show ShellRoute;
import '../../core/theme.dart';
import '../../data/febbox/febbox_app_key.dart';
import '../../data/febbox/febbox_cloud.dart';
import '../../data/sources/film_sources/febbox_account.dart';
import '../../widgets/common.dart';
import '../../widgets/page_scrollbar.dart';
import '../../widgets/section_chrome.dart';
import 'feb_folder_page.dart';
import 'feb_widgets.dart';

class FebPage extends StatefulWidget {
  const FebPage({super.key});

  @override
  State<FebPage> createState() => _FebPageState();
}

class _FebPageState extends State<FebPage> {
  final _scroll = ScrollController();

  bool _loading = false;
  String? _error;
  List<FebItem> _root = const [];

  /// The three shelves' folders, by shelf id (a shelf with no folder isn't here).
  final _shelves = <String, FebItem>{};

  /// How many things each shelf folder has, and the first of their names, by folder id.
  final _counts = <String, int>{};
  final _samples = <String, List<String>>{};

  /// Whether the tab is the one on screen (the shell keeps the tabs it has opened alive, and
  /// tickers still): coming back to it asks FebBox again, so what you just uploaded is here.
  bool _onScreen = true;

  @override
  void initState() {
    super.initState();
    FebBox.signedIn.addListener(_account);
    FebAppKey.saved.addListener(_account);
    if (FebBox.signedIn.value || FebAppKey.saved.value) {
      unawaited(_load());
      if (FebBox.signedIn.value && FebBox.user.value == null) {
        unawaited(FebBox.check().catchError((Object _) => null));
      }
    } else {
      unawaited(FebAppKey.read());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.of(context);
    if (on && !_onScreen) {
      _onScreen = true;
      if (FebCloud.ready) unawaited(_load(refresh: true));
    } else if (!on) {
      _onScreen = false;
    }
  }

  @override
  void dispose() {
    FebBox.signedIn.removeListener(_account);
    FebAppKey.saved.removeListener(_account);
    _scroll.dispose();
    super.dispose();
  }

  /// Signed in or out (here, or in Settings → Sources): what was listed is FebBox's to say again.
  void _account() {
    if (!mounted) return;
    FebCloud.forget();
    setState(() {
      _root = const [];
      _shelves.clear();
      _counts.clear();
      _samples.clear();
      _error = null;
    });
    if (FebBox.signedIn.value || FebAppKey.saved.value) unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    if (!FebCloud.ready) return;
    if (mounted) setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final root = await FebCloud.list('0', refresh: refresh);
      final shelves = <String, FebItem>{};
      for (final shelf in FebShelf.all) {
        final folder = shelf.folderIn(root);
        if (folder != null) shelves[shelf.id] = folder;
      }
      if (!mounted) return;
      setState(() {
        _root = root;
        _shelves
          ..clear()
          ..addAll(shelves);
        _loading = false;
      });
      for (final shelf in FebShelf.all) {
        final folder = shelves[shelf.id];
        if (folder != null) unawaited(_peek(folder));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _say(e);
      });
    }
  }

  /// How much is in a shelf folder, and the first names in it, for its card.
  Future<void> _peek(FebItem folder) async {
    try {
      final items = await FebCloud.list(folder.id);
      if (!mounted) return;
      setState(() {
        _counts[folder.id] = items.length;
        _samples[folder.id] = [for (final i in items.take(2)) i.title];
      });
    } catch (_) {
      // (the card says nothing about it: not worth a toast)
    }
  }

  String _say(Object e) => e is FebError ? e.message : 'FebBox could not be reached. Check your connection and try again.';

  /// The folders in the account's root that aren't one of the three.
  List<FebItem> get _others {
    final taken = {for (final f in _shelves.values) f.id};
    return [
      for (final item in _root)
        if (item.isFolder && !taken.contains(item.id)) item,
    ];
  }

  /// Loose files in the root, which the "All of FebBox" tile is the way to.
  bool get _rootHasFiles => _root.any((i) => !i.isFolder);

  Future<void> _signIn() async {
    final user = await askFebBoxToken(context);
    if (user == null || !mounted) return;
    showToast(
      context,
      Text('Signed in to FebBox as ${user.name}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      icon: Icons.check_circle_rounded,
    );
    // (its listener has already cleared what was listed and asked again)
  }

  /// FebBox's Open Platform way in: a client id and secret from febbox.com/open/clients.
  Future<void> _connectAppKey() async {
    final ok = await askFebAppKey(context);
    if (!ok || !mounted) return;
    showToast(
      context,
      const Text('FebBox is connected with its app key', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      icon: Icons.check_circle_rounded,
    );
    // (its listener has already cleared what was listed and asked again)
  }

  Future<void> _signOut() async {
    final out = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VyseColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Sign out of FebBox?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        content: Text(
          'Its token and any app key go from this device. Nothing in your FebBox changes, and the FebBox source in Settings stops being asked.',
          style: TextStyle(height: 1.4, fontSize: 13, color: VyseColors.textDim),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VyseColors.accent, foregroundColor: VyseColors.onAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (out != true || !mounted) return;
    await FebBox.signOut();
    await FebAppKey.clear();
    FebCloud.forget();
    FebCloud.forgetAppToken();
  }

  /// Opens one of the three; a shelf FebBox has no folder for is made first.
  void _openShelf(FebShelf shelf) {
    final folder = _shelves[shelf.id];
    if (folder == null) {
      unawaited(_makeFolder(shelf));
      return;
    }
    _open(folder, shelf.title);
  }

  void _open(FebItem? folder, String title) =>
      Navigator.of(context).push(ShellRoute(child: FebFolderPage(folder: folder, title: title)));

  /// Makes the folder a shelf is missing, in the account's root (its Open Platform's
  /// create_dir), so what you upload there lands in the right card.
  Future<void> _makeFolder(FebShelf shelf) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VyseColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Make a ${shelf.title} folder?', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        content: Text(
          'Your FebBox has no folder called ${shelf.title} in its root. VyseTV can make one: upload your '
          '${shelf.title.toLowerCase()} into it and they show up here.',
          style: TextStyle(height: 1.4, fontSize: 13, color: VyseColors.textDim),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VyseColors.accent, foregroundColor: VyseColors.onAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Make ${shelf.title}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await FebCloud.createFolder(shelf.title);
      if (!mounted) return;
      showToast(
        context,
        Text('${shelf.title} is in your FebBox now', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.create_new_folder_rounded,
      );
      unawaited(_load(refresh: true));
    } catch (e) {
      if (!mounted) return;
      showToast(
        context,
        Text(_say(e), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final inset = Layout.inset(context), right = pageRight(context);
    final top = Layout.topChrome(context) + (phone ? 12 : 34);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
        const Positioned(top: -240, right: -180, child: PageGlow()),
        PageScrollbar(
          controller: _scroll,
          child: ListenableBuilder(
            listenable: Listenable.merge([FebBox.signedIn, FebBox.user, FebAppKey.saved]),
            builder: (context, _) {
              final signed = FebBox.signedIn.value || FebAppKey.saved.value;
              return CustomScrollView(controller: _scroll, slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, top, right, 0),
                  sliver: SliverToBoxAdapter(
                    child: SectionHeader(
                      title: 'FebBox',
                      subtitle: signed
                          ? 'Your own library in FebBox — films, shows and anime, played in VyseTV'
                          : 'Your own films, shows and anime, straight from your FebBox account',
                      trailing: signed
                          ? Row(mainAxisSize: MainAxisSize.min, children: [
                              PillButton(label: 'Refresh', icon: Icons.refresh_rounded, onTap: () => _load(refresh: true)),
                              const SizedBox(width: 8),
                              PillButton(label: 'Sign out', icon: Icons.logout_rounded, onTap: _signOut),
                            ])
                          : null,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 20, right, pageBottom(context)),
                  sliver: SliverToBoxAdapter(
                    child: signed
                        ? _signed()
                        : FebSignInCard(
                            onSignIn: _signIn,
                            onOpenSite: () => openFebBoxSite(context),
                            onAppKey: _connectAppKey,
                          ),
                  ),
                ),
              ]);
            },
          ),
        ),
      ]),
    );
  }

  Widget _signed() {
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'FebBox is out of reach',
        body: _error!,
        action: ('Try again', () => _load(refresh: true)),
      );
    }
    if (_loading && _root.isEmpty) return _skeleton();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FebAccountBar(user: FebBox.user.value),
        const SizedBox(height: 20),
        _shelvesGrid(),
        if (_others.isNotEmpty || _rootHasFiles) ...[
          const SizedBox(height: 30),
          const Text(
            'Everything else in your FebBox',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -.2),
          ),
          const SizedBox(height: 4),
          Text(
            'Shared and collaboration folders keep the names they were given; open them as they are.',
            style: TextStyle(fontSize: 12, color: VyseColors.textDim),
          ),
          const SizedBox(height: 12),
          _othersGrid(),
        ],
      ],
    );
  }

  Widget _shelvesGrid() => LayoutBuilder(
    builder: (context, c) {
      final three = c.maxWidth >= 720;
      const gap = 16.0;
      final w = three ? (c.maxWidth - gap * 2) / 3 : c.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < FebShelf.all.length; i++)
            SizedBox(
              width: w,
              height: three ? 200.0 : 164.0,
              child: FadeSlideIn(
                delay: Duration(milliseconds: 60 * i),
                offset: 12,
                child: _shelfCard(FebShelf.all[i]),
              ),
            ),
        ],
      );
    },
  );

  Widget _shelfCard(FebShelf shelf) {
    final folder = _shelves[shelf.id];
    return FebGlassFolder(
      title: shelf.title,
      blurb: shelf.blurb,
      icon: febShelfIcon(shelf.id),
      tint: febShelfTint(shelf.id),
      count: folder == null ? null : _counts[folder.id],
      samples: folder == null ? const [] : (_samples[folder.id] ?? const []),
      missing: folder == null,
      onTap: () => _openShelf(shelf),
    );
  }

  Widget _othersGrid() => LayoutBuilder(
    builder: (context, c) {
      const gap = 12.0;
      final cols = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 620 ? 2 : 1);
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          SizedBox(
            width: w,
            child: FebGlassTile(
              title: 'All of FebBox',
              sub: 'The account as FebBox has it',
              icon: Icons.cloud_queue_rounded,
              tint: VyseColors.accent,
              onTap: () => _open(null, 'FebBox'),
            ),
          ),
          for (final folder in _others)
            SizedBox(
              width: w,
              child: FebGlassTile(
                title: folder.name,
                sub: folder.added == null ? 'Folder' : 'Folder · ${_date(folder.added!)}',
                icon: Icons.folder_rounded,
                tint: febShowsTint,
                onTap: () => _open(folder, folder.name),
              ),
            ),
        ],
      );
    },
  );

  Widget _skeleton() => LayoutBuilder(
    builder: (context, c) {
      final three = c.maxWidth >= 720;
      const gap = 16.0;
      final w = three ? (c.maxWidth - gap * 2) / 3 : c.maxWidth;
      final h = three ? 200.0 : 164.0;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < 3; i++)
            SizedBox(width: w, height: h, child: Shimmer(child: SkeletonBox(width: w, height: h, radius: 24))),
        ],
      );
    },
  );
}

/// '12 Dec 2026' for a folder's line.
String _date(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}
