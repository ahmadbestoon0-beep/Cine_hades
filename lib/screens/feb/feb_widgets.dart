// The pieces the Feb tab is drawn with: the glass folders, the tiles and rows inside them, the
// panel that signs an account in, and the box its token is pasted into.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../data/febbox/febbox_app_key.dart';
import '../../data/febbox/febbox_cloud.dart';
import '../../data/sources/film_sources/febbox.dart' show FebBoxUser;
import '../../data/sources/film_sources/febbox_account.dart';
import '../../widgets/common.dart';

/// The three folders' colours: a warm one for films, a blue for series, a violet for anime.
const febMoviesTint = Color(0xFFFFA53A);
const febShowsTint = Color(0xFF6E8BFF);
const febAnimeTint = Color(0xFFB37BFF);

Color febShelfTint(String id) => switch (id) {
  'movies' => febMoviesTint,
  'shows' => febShowsTint,
  'anime' => febAnimeTint,
  _ => VyseColors.accent,
};

IconData febShelfIcon(String id) => switch (id) {
  'movies' => Icons.movie_creation_rounded,
  'shows' => Icons.tv_rounded,
  'anime' => Icons.auto_awesome_rounded,
  _ => Icons.folder_rounded,
};

/// An icon for a file, by its extension.
IconData febFileIcon(FebItem f) {
  if (f.isFolder) return Icons.folder_rounded;
  if (f.isVideo) return Icons.play_circle_fill_rounded;
  if (f.isSubtitle) return Icons.subtitles_rounded;
  if (const {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(f.ext)) return Icons.image_rounded;
  if (const {'mp3', 'm4a', 'flac', 'wav', 'aac', 'ogg'}.contains(f.ext)) return Icons.audiotrack_rounded;
  if (const {'epub', 'pdf', 'mobi', 'txt'}.contains(f.ext)) return Icons.menu_book_rounded;
  return Icons.insert_drive_file_rounded;
}

/// One of the three big glass folders: a tinted pane with a tab, the folder's name, how much is
/// in it and a peek at what that is.
class FebGlassFolder extends StatelessWidget {
  const FebGlassFolder({
    super.key,
    required this.title,
    required this.blurb,
    required this.icon,
    required this.tint,
    required this.onTap,
    this.count,
    this.samples = const [],
    this.missing = false,
  });

  final String title;
  final String blurb;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  /// How many things are in it, once FebBox has said. Null while it is being asked.
  final int? count;

  /// The first names in it, on the line under its own.
  final List<String> samples;

  /// There is no folder by this name in the account yet: tapping makes one.
  final bool missing;

  String get _subtitle {
    if (missing) return 'Not in your FebBox yet — tap to make it';
    final n = count;
    if (n == null) return blurb;
    if (n == 1) return '1 item';
    return n >= 500 ? '500+ items' : '$n items';
  }

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    tooltip: missing ? 'Make a $title folder in your FebBox' : title,
    focusRadius: 26,
    focusScale: 1.02,
    builder: (context, hovered, pressed) => AnimatedScale(
      scale: pressed ? .985 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: Stack(children: [
        // the folder's tab, just above its pane
        Positioned(left: 24, top: 0, child: _tab(hovered)),
        Positioned.fill(top: 20, child: _pane()),
      ]),
    ),
  );

  Widget _tab(bool lit) => Container(
    width: 104,
    height: 24,
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
      gradient: LinearGradient(colors: [tint.withValues(alpha: lit ? .55 : .42), tint.withValues(alpha: .16)]),
      border: Border.all(color: VyseColors.ink.withValues(alpha: .16)),
    ),
  );

  Widget _pane() {
    final r = BorderRadius.circular(24);
    final pane = Container(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint.withValues(alpha: missing ? .14 : .30),
            VyseColors.surface.withValues(alpha: lightEffects ? .94 : .62),
          ],
        ),
        border: Border.all(color: VyseColors.ink.withValues(alpha: .16), width: 1.2),
      ),
      child: Stack(children: [
        // a lit lip along the top edge, as glass has
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [VyseColors.ink.withValues(alpha: .10), VyseColors.ink.withValues(alpha: 0)],
                  stops: const [0, .55],
                ),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 15), child: _content()),
      ]),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [BoxShadow(color: tint.withValues(alpha: missing ? .10 : .26), blurRadius: 38, offset: const Offset(0, 16))],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: lightEffects ? pane : BackdropFilter(filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: pane),
      ),
    );
  }

  Widget _content() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tint.withValues(alpha: .22),
            border: Border.all(color: tint.withValues(alpha: .5)),
          ),
          child: Icon(icon, size: 22, color: tint),
        ),
        const Spacer(),
        Icon(
          missing ? Icons.add_circle_outline_rounded : Icons.chevron_right_rounded,
          size: 22,
          color: VyseColors.ink.withValues(alpha: .45),
        ),
      ]),
      const Spacer(),
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -.4),
      ),
      const SizedBox(height: 3),
      Text(
        _subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VyseColors.textDim),
      ),
      if (samples.isNotEmpty) ...[
        const SizedBox(height: 7),
        Text(
          samples.take(2).join('  ·  '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: VyseColors.textFaint),
        ),
      ],
    ],
  );
}

/// A smaller glass tile: a folder in the account that isn't one of the three, a season, a show.
class FebGlassTile extends StatelessWidget {
  const FebGlassTile({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.sub = '',
    this.tint,
  });

  final String title;
  final String sub;
  final IconData icon;
  final Color? tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = tint ?? VyseColors.accent;
    return Pressable(
      onTap: onTap,
      tooltip: title,
      focusRadius: 18,
      builder: (context, hovered, pressed) => AnimatedScale(
        scale: pressed ? .98 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                c.withValues(alpha: hovered ? .22 : .13),
                VyseColors.surface.withValues(alpha: lightEffects ? .94 : .58),
              ],
            ),
            border: Border.all(color: VyseColors.ink.withValues(alpha: hovered ? .26 : .12)),
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: c.withValues(alpha: .18),
                border: Border.all(color: c.withValues(alpha: .38)),
              ),
              child: Icon(icon, size: 19, color: c),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: VyseColors.textDim),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One video (or one other file) in a folder: its name, its size, and a play button.
class FebFileRow extends StatelessWidget {
  const FebFileRow({super.key, required this.file, required this.onTap, this.busy = false});

  final FebItem file;
  final VoidCallback onTap;

  /// Its link is being fetched.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final playable = file.isVideo;
    return Pressable(
      onTap: onTap,
      tooltip: playable ? 'Play ${file.title}' : file.name,
      focusRadius: 16,
      builder: (context, hovered, pressed) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: VyseColors.ink.withValues(alpha: hovered ? .09 : .045),
          border: Border.all(color: VyseColors.ink.withValues(alpha: hovered ? .22 : .09)),
        ),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: VyseColors.ink.withValues(alpha: .07),
              border: Border.all(color: VyseColors.ink.withValues(alpha: .10)),
            ),
            child: Icon(
              febFileIcon(file),
              size: 21,
              color: playable ? VyseColors.accent : VyseColors.textDim,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                file.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              if (file.details.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  file.details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: VyseColors.textDim),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 10),
          if (busy)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          else if (playable)
            Icon(Icons.play_circle_outline_rounded, size: 26, color: VyseColors.ink.withValues(alpha: .7))
          else
            Icon(Icons.lock_outline_rounded, size: 18, color: VyseColors.textFaint),
        ]),
      ),
    );
  }
}

/// A line about the account at the top of the Feb page: whose it is, and what is left of its
/// high-speed traffic.
class FebAccountBar extends StatelessWidget {
  const FebAccountBar({super.key, required this.user});

  final FebBoxUser? user;

  String get _traffic {
    final u = user;
    if (u == null) return 'Signed in to FebBox';
    if (u.limitMb <= 0) return u.vip ? 'FebBox Premium' : 'FebBox account';
    final left = u.leftMb;
    final size = left >= 1024 ? '${(left / 1024).toStringAsFixed(1)} GB' : '${left.round()} MB';
    return '${u.vip ? 'Premium · ' : ''}$size of high-speed left';
  }

  @override
  Widget build(BuildContext context) {
    final name = user?.name ?? 'Your FebBox';
    final initial = name.trim().isEmpty ? 'F' : name.trim().substring(0, 1).toUpperCase();
    return Glass(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [febShowsTint.withValues(alpha: .8), febAnimeTint.withValues(alpha: .8)]),
          ),
          alignment: Alignment.center,
          child: Text(initial, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(_traffic, style: TextStyle(fontSize: 11.5, color: VyseColors.textDim)),
          ]),
        ),
        Icon(Icons.cloud_done_rounded, size: 20, color: VyseColors.accent.withValues(alpha: .85)),
      ]),
    );
  }
}

/// The panel the Feb tab shows until there is an account: what FebBox is, the three steps to a
/// token, and the two buttons (open FebBox, paste the token).
class FebSignInCard extends StatelessWidget {
  const FebSignInCard({super.key, required this.onSignIn, required this.onOpenSite, required this.onAppKey});

  final VoidCallback onSignIn;
  final VoidCallback onOpenSite;

  /// FebBox's Open Platform way in, for an account it won't take the token from.
  final VoidCallback onAppKey;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 26,
    padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(colors: [febShowsTint.withValues(alpha: .5), febAnimeTint.withValues(alpha: .35)]),
              border: Border.all(color: VyseColors.ink.withValues(alpha: .16)),
            ),
            child: const Icon(Icons.cloud_rounded, size: 24, color: Colors.white),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sign in to FebBox', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -.3)),
              SizedBox(height: 3),
              Text(
                'Your own films, shows and anime — the folders you keep in FebBox, played here.',
                style: TextStyle(fontSize: 12.5, height: 1.35),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 20),
        _Step(n: 1, text: 'Open febbox.com in a browser and sign in with Google.'),
        _Step(n: 2, text: 'Open the browser’s developer tools: Application → Cookies → febbox.com.'),
        _Step(n: 3, text: 'Copy the value of the cookie named “ui”, and paste it here.'),
        const SizedBox(height: 18),
        Wrap(spacing: 10, runSpacing: 10, children: [
          PillButton(label: 'Open febbox.com', icon: Icons.open_in_new_rounded, onTap: onOpenSite),
          PillButton(label: 'I have my token', icon: Icons.key_rounded, primary: true, onTap: onSignIn),
        ]),
        const SizedBox(height: 14),
        Text(
          'The token stays in this device’s keychain, like any other sign-in, and never goes to your VyseTV account.',
          style: TextStyle(fontSize: 11.5, height: 1.45, color: VyseColors.textFaint),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onAppKey,
            icon: const Icon(Icons.vpn_key_rounded, size: 16),
            label: const Text(
              'FebBox won’t take my token — use an app key instead',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            style: TextButton.styleFrom(
              foregroundColor: VyseColors.accent,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final int n;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: VyseColors.ink.withValues(alpha: .07),
          border: Border.all(color: VyseColors.ink.withValues(alpha: .12)),
        ),
        child: Text('$n', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: VyseColors.textDim)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: VyseColors.textSoft)),
      ),
    ]),
  );
}

/// Opens FebBox's console in the browser, where its token comes from.
Future<void> openFebBoxSite(BuildContext context) async {
  final ok = await launchUrl(Uri.parse('https://www.febbox.com/console'), mode: LaunchMode.externalApplication)
      .catchError((Object _) => false);
  if (!ok && context.mounted) {
    showToast(
      context,
      const Text('Could not open febbox.com — type it in your browser', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      icon: Icons.error_outline_rounded,
    );
  }
}

/// The box the account's token is pasted into. "Sign in" asks FebBox whose it is: a token it
/// doesn't take stays in the box with the reason under it, and nothing is saved.
Future<FebBoxUser?> askFebBoxToken(BuildContext context) => showDialog<FebBoxUser>(
  context: context,
  builder: (_) => const _FebTokenDialog(),
);

class _FebTokenDialog extends StatefulWidget {
  const _FebTokenDialog();

  @override
  State<_FebTokenDialog> createState() => _FebTokenDialogState();
}

class _FebTokenDialogState extends State<_FebTokenDialog> {
  final _token = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final text = _token.text.trim();
    if (_busy || text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    FebBoxUser? u;
    var problem = 'FebBox didn’t accept that token. Check you copied all of it';
    try {
      u = await FebBox.signIn(text);
    } catch (_) {
      problem = 'Couldn’t reach FebBox. Try again in a moment';
    }
    if (!mounted) return;
    if (u != null) return Navigator.pop(context, u);
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: VyseColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: const Text('Your FebBox token', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sign in at febbox.com in a browser, then copy the value of the cookie named “ui” (Application → Cookies → febbox.com) and paste it here. It starts with eyJ.',
            style: TextStyle(height: 1.4, fontSize: 13, color: VyseColors.textDim),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _token,
            autofocus: true,
            enabled: !_busy,
            maxLines: 3,
            minLines: 1,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            cursorColor: VyseColors.accent,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Paste your FebBox “ui” token',
              hintStyle: TextStyle(color: VyseColors.textFaint, fontSize: 13.5),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: _busy || _token.text.trim().isEmpty ? null : _check,
        child: Text(_busy ? 'Signing in…' : 'Sign in', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ],
  );
}

/// The box a FebBox app key is pasted into: the client id and secret from
/// febbox.com/open/clients. "Connect" asks FebBox for an access token first, so a key it won't
/// take stays in the box with the reason under it, and nothing is saved.
Future<bool> askFebAppKey(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _FebAppKeyDialog()) ?? false;

class _FebAppKeyDialog extends StatefulWidget {
  const _FebAppKeyDialog();

  @override
  State<_FebAppKeyDialog> createState() => _FebAppKeyDialogState();
}

class _FebAppKeyDialogState extends State<_FebAppKeyDialog> {
  final _id = TextEditingController();
  final _secret = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  bool get _filled => _id.text.trim().isNotEmpty && _secret.text.trim().isNotEmpty;

  Future<void> _connect() async {
    if (_busy || !_filled) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FebCloud.checkAppKey(_id.text.trim(), _secret.text.trim());
      await FebAppKey.save(_id.text.trim(), _secret.text.trim());
      FebCloud.forgetAppToken();
      if (!mounted) return;
      Navigator.pop(context, true);
    } on FebError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Couldn’t reach FebBox. Try again in a moment';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: VyseColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: const Text('A FebBox app key', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This is the way FebBox documents for reading an account’s files: at febbox.com/open/clients, '
            'make a client and copy its id and secret here.',
            style: TextStyle(height: 1.4, fontSize: 13, color: VyseColors.textDim),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _id,
            autofocus: true,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            cursorColor: VyseColors.accent,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              labelText: 'Client ID',
              hintStyle: TextStyle(color: VyseColors.textFaint, fontSize: 13.5),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _secret,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: false,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _connect(),
            cursorColor: VyseColors.accent,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              labelText: 'Client secret',
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
      TextButton(
        onPressed: _busy || !_filled ? null : _connect,
        child: Text(_busy ? 'Checking…' : 'Connect', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ],
  );
}
