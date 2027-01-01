import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/layout.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../data/ai/chat_store.dart';
import '../../data/ai/gemini.dart';
import '../../data/ai/gemini_keys.dart';
import '../../widgets/common.dart';

/// Cinehades Intelligence: a chat of your own, in Cinehades's dress. It talks to
/// Gemini with your keys from Profile → Sources (add several — answers rotate
/// between them), reads the photos and files you attach, remembers every chat on
/// this device, and keeps answering while you are elsewhere in the app: the work
/// lives in ChatStore, not in this page. Answers are only ever saved to a file
/// when you tap Save on one.
class IntelligencePage extends StatefulWidget {
  const IntelligencePage({super.key});

  @override
  State<IntelligencePage> createState() => _IntelligencePageState();
}

class _IntelligencePageState extends State<IntelligencePage> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _pending = <ChatAttachment>[];
  final _tokens = <String, int>{};
  bool _wasBusy = false;
  bool _showFab = false;
  bool _pinningPaste = false;

  void _onTick() {
    if (!mounted) return;
    setState(() {});
    if (_scroll.hasClients) {
      final p = _scroll.position;
      // stay pinned to the latest words while an answer streams in (only if the
      // reader is already down there — scrolling up to re-read is never fought)
      if (p.maxScrollExtent - p.pixels < 260) p.jumpTo(p.maxScrollExtent);
    }
    // when the work finishes, land at the end of the words
    if (_wasBusy && !ChatStore.busy) _scrollSoon();
    _wasBusy = ChatStore.busy;
  }

  void _onScroll() {
    if (!_scroll.hasClients || !mounted) return;
    final p = _scroll.position;
    final show = p.maxScrollExtent - p.pixels > 600;
    if (show != _showFab) setState(() => _showFab = show);
  }

  @override
  void initState() {
    super.initState();
    if (ChatStore.current == null && ChatStore.threads.isNotEmpty) {
      ChatStore.current = ChatStore.threads.first;
    }
    ChatStore.tick.addListener(_onTick);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    ChatStore.tick.removeListener(_onTick);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      });

  void _onInputChanged(String v) {
    setState(() {});
    // A long paste becomes a pinned file (its own box above the composer),
    // so the text field never has to render a hundred thousand characters.
    if (!_pinningPaste && v.length > 20000) _pinLongText(v);
  }

  Future<void> _pinLongText(String v) async {
    _pinningPaste = true;
    final att = await ChatStore.keepText(v);
    final tokens = await ChatStore.tokenEstimate(att);
    if (!mounted) {
      _pinningPaste = false;
      return;
    }
    setState(() {
      _pending.add(att);
      if (tokens != null) _tokens[att.path] = tokens;
      if (_input.text == v) _input.clear();
    });
    _pinningPaste = false;
    showToast(context, const Text('Long text pinned as a file', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.content_paste_rounded);
  }

  Future<void> _countTokens(ChatAttachment a) async {
    final t = await ChatStore.tokenEstimate(a);
    if (t == null || !mounted) return;
    setState(() => _tokens[a.path] = t);
  }

  Future<void> _preview(ChatAttachment a) async {
    try {
      final bytes = await File(a.path).readAsBytes();
      final capped = bytes.length > 5 * 1024 * 1024 ? bytes.sublist(0, 5 * 1024 * 1024) : bytes;
      final text = utf8.decode(capped, allowMalformed: true);
      if (!mounted) return;
      _openReader(title: a.name, text: text);
    } catch (_) {
      if (mounted) {
        showToast(context, const Text('That file could not be read here', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            icon: Icons.error_outline_rounded);
      }
    }
  }

  void _openReader({required String title, required String text, VoidCallback? onSave}) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _TextReaderPage(title: title, text: text, onSave: onSave)));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (ChatStore.busy || (text.isEmpty && _pending.isEmpty)) return;
    if (!GeminiKeys.hasKeys) {
      showToast(context, const Text('Add a Gemini key in Profile → Sources first', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          icon: Icons.key_rounded);
      return;
    }
    final thread = ChatStore.current ?? ChatStore.newChat();
    final atts = List<ChatAttachment>.from(_pending);
    _input.clear();
    setState(() => _pending.clear());
    _scrollSoon();
    await ChatStore.send(thread, text, atts);
    _scrollSoon();
  }

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheet) => _Sheet(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(Icons.photo_library_outlined, color: VyseColors.text),
          title: const Text('Photos'),
          onTap: () => Navigator.pop(sheet, 'photos'),
        ),
        ListTile(
          leading: Icon(Icons.attach_file_rounded, color: VyseColors.text),
          title: const Text('Files — documents, video, anything'),
          onTap: () => Navigator.pop(sheet, 'files'),
        ),
      ])),
    );
    if (choice == null || !mounted) return;
    final res = choice == 'photos'
        ? await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true)
        : await FilePicker.platform.pickFiles(type: FileType.any, allowMultiple: true);
    if (res == null || res.files.isEmpty || !mounted) return;
    final picked = [for (final f in res.files) if (f.path != null) (f.path!, f.name)];
    if (picked.isEmpty) return;
    final kept = await ChatStore.keep(picked);
    if (!mounted) return;
    setState(() => _pending.addAll(kept));
    for (final a in kept) {
      if (!a.isImage) _countTokens(a);
    }
  }

  void _newChat() {
    ChatStore.newChat();
    _pending.clear();
    _input.clear();
    setState(() {});
    _scrollSoon();
  }

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final side = phone ? 16.0 : Layout.inset(context);
    final top = Layout.topChrome(context) + (phone ? 10 : 18);
    final thread = ChatStore.current;
    final hasThread = thread != null && thread.messages.isNotEmpty;

    return ColoredBox(
      color: VyseColors.bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(side, top, phone ? 16 : 40, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _topBar(thread),
          const SizedBox(height: 10),
          if (!GeminiKeys.hasKeys) _noKeyBanner(),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              hasThread ? _messages(thread) : _welcome(),
              if (_showFab && hasThread)
                Positioned(
                  right: 14,
                  bottom: 12,
                  child: Pressable(
                    onTap: _scrollSoon,
                    tooltip: 'Go to the latest answer',
                    builder: (context, hovered, pressed) => AnimatedScale(
                      scale: pressed ? .92 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: Glass(
                        radius: 999,
                        blur: 14,
                        opacity: .55,
                        padding: EdgeInsets.zero,
                        child: SizedBox(width: 40, height: 40, child: Icon(Icons.arrow_downward_rounded, size: 20, color: VyseColors.text)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          if (ChatStore.statusLine != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(ChatStore.statusLine!,
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: VyseColors.accent, fontWeight: FontWeight.w600)),
            ),
          if (_pending.isNotEmpty) _pendingStrip(),
          _inputBar(phone),
        ]),
      ),
    );
  }

  Widget _topBar(ChatThread? thread) => Row(children: [
        _RoundGlass(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Back',
          onTap: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              goHomeSection();
            }
          },
        ),
        const SizedBox(width: 10),
        _RoundGlass(icon: Icons.history_rounded, tooltip: 'Your chats', onTap: _openHistory),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Cinehades Intelligence',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: -.3)),
            Pressable(
              onTap: _openSettings,
              tooltip: 'Model and chat settings',
              builder: (context, hovered, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                Text(thread?.model ?? geminiModels.first,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: hovered ? VyseColors.text : VyseColors.accent)),
                Icon(Icons.expand_more_rounded, size: 15, color: VyseColors.accent),
              ]),
            ),
          ]),
        ),
        _RoundGlass(icon: Icons.add_rounded, tooltip: 'New chat', onTap: _newChat),
        const SizedBox(width: 8),
        _RoundGlass(icon: Icons.tune_rounded, tooltip: 'Chat settings', onTap: _openSettings),
      ]);

  Widget _noKeyBanner() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: VyseColors.accent.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: VyseColors.accent.withValues(alpha: .3)),
        ),
        child: Row(children: [
          Icon(Icons.key_rounded, size: 17, color: VyseColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Add a Gemini API key in Profile → Sources to start. Add several — Intelligence rotates between them.',
                style: TextStyle(fontSize: 12.5, color: VyseColors.text, height: 1.35)),
          ),
        ]),
      );

  Widget _welcome() => Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Glass(
              radius: 999,
              blur: 18,
              opacity: .5,
              padding: EdgeInsets.zero,
              borderColor: VyseColors.accent.withValues(alpha: .35),
              child: SizedBox(width: 84, height: 84, child: Icon(Icons.auto_awesome_rounded, size: 38, color: VyseColors.accent)),
            ),
            const SizedBox(height: 20),
            const Text('How can I help?', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.5)),
            const SizedBox(height: 8),
            Text('Ask anything, write anything — or attach a file and I’ll read it.\nTranslation to Kurdish included, naturally.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: VyseColors.textDim, height: 1.45)),
            const SizedBox(height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final s in const [
                  'Translate my file to Kurdish',
                  'Write a short story about a lighthouse keeper',
                  'Explain quantum computing simply',
                  'Turn my notes into a clean summary',
                ])
                  Pressable(
                    onTap: () {
                      _input.text = s;
                      _focus.requestFocus();
                    },
                    builder: (context, hovered, _) => AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: VyseColors.ink.withValues(alpha: hovered ? .12 : .06),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: VyseColors.ink.withValues(alpha: hovered ? .16 : .08)),
                      ),
                      child: Text(s, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      );

  Widget _messages(ChatThread thread) => _FastScrollbar(
        controller: _scroll,
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(2, 10, 12, 18),
          itemCount: thread.messages.length,
          itemBuilder: (context, i) =>
              _Bubble(thread: thread, message: thread.messages[i], isLast: i == thread.messages.length - 1),
        ),
      );

  Widget _pendingStrip() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final a in _pending) _pendingChip(a)],
        ),
      );

  /// One pinned file above the composer, paste-box style: its box, its name,
  /// its token count for text — never the words themselves.
  Widget _pendingChip(ChatAttachment a) {
    final tokens = _tokens[a.path];
    final isText = a.mime.startsWith('text/');
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 6, 3, 6),
      decoration: BoxDecoration(
        color: VyseColors.ink.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VyseColors.ink.withValues(alpha: .1)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: VyseColors.ink.withValues(alpha: .08), borderRadius: BorderRadius.circular(10)),
          child: Icon(a.isImage ? Icons.image_outlined : (isText ? Icons.article_rounded : Icons.description_outlined),
              size: 18, color: VyseColors.textDim),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 170),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            if (tokens != null)
              Text('${_fmtInt(tokens)} tokens',
                  style: TextStyle(fontSize: 10.5, color: VyseColors.textFaint, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
        if (isText)
          IconButton(
            icon: const Icon(Icons.subject_rounded, size: 17),
            color: VyseColors.textDim,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            tooltip: 'Preview',
            onPressed: () => _preview(a),
          ),
        IconButton(
          icon: const Icon(Icons.close_rounded, size: 16),
          color: VyseColors.textDim,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          tooltip: 'Remove',
          onPressed: () => setState(() {
            _pending.remove(a);
            _tokens.remove(a.path);
          }),
        ),
      ]),
    );
  }

  Widget _inputBar(bool phone) {
    final busy = ChatStore.busy;
    final canSend = busy || _input.text.trim().isNotEmpty || _pending.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 92 : 20),
      child: Glass(
        radius: 26,
        blur: 20,
        opacity: .55,
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Pressable(
            onTap: busy ? null : _attach,
            tooltip: 'Attach photos or files',
            builder: (context, hovered, pressed) => AnimatedScale(
              scale: pressed ? .92 : 1,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(shape: BoxShape.circle, color: VyseColors.ink.withValues(alpha: hovered ? .14 : .07)),
                child: Icon(Icons.add_rounded, size: 21, color: busy ? VyseColors.textFaint : VyseColors.text),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: 1,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.3),
              decoration: InputDecoration.collapsed(
                hintText: 'Ask Cinehades Intelligence…',
                hintStyle: TextStyle(color: VyseColors.textFaint),
              ),
              onChanged: _onInputChanged,
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            onTap: busy ? ChatStore.cancel : (canSend ? _send : null),
            tooltip: busy ? 'Stop' : 'Send',
            builder: (context, hovered, pressed) => AnimatedScale(
              scale: pressed ? .9 : 1,
              duration: const Duration(milliseconds: 120),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: busy ? VyseColors.accent.withValues(alpha: .85) : (canSend ? VyseColors.accent : VyseColors.ink.withValues(alpha: .08)),
                ),
                child: Icon(busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                    size: 19, color: busy || canSend ? Colors.white : VyseColors.textFaint),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _openHistory() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Chats',
      barrierColor: Colors.black.withValues(alpha: .45),
      transitionDuration: const Duration(milliseconds: 320),
      transitionBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
      pageBuilder: (panel, _, _) => Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: VyseColors.surface,
          child: Container(
            width: 330,
            decoration: BoxDecoration(border: Border(right: BorderSide(color: VyseColors.stroke))),
            child: ListenableBuilder(
              listenable: ChatStore.tick,
              builder: (context, _) => Column(children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(18, Layout.topChrome(context) + 10, 8, 8),
                  child: Row(children: [
                    const Expanded(child: Text('Your chats', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                    IconButton(
                      tooltip: 'New chat',
                      onPressed: () {
                        Navigator.pop(panel);
                        _newChat();
                      },
                      icon: Icon(Icons.add_rounded, color: VyseColors.text),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(panel),
                      icon: Icon(Icons.close_rounded, color: VyseColors.textDim),
                    ),
                  ]),
                ),
                Expanded(
                  child: ChatStore.threads.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('No chats yet. Start one and it will live here.',
                              style: TextStyle(fontSize: 13, color: VyseColors.textDim, height: 1.4)),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 18),
                          children: [
                            for (final t in ChatStore.threads)
                              _ThreadRow(
                                thread: t,
                                selected: t.id == ChatStore.current?.id,
                                onTap: () {
                                  ChatStore.open(t);
                                  Navigator.pop(panel);
                                  _scrollSoon();
                                },
                                onDelete: () => ChatStore.delete(t.id),
                              ),
                          ],
                        ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _openSettings() {
    final thread = ChatStore.current ?? ChatStore.newChat();
    final sys = TextEditingController(text: thread.system);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .6),
      builder: (sheet) => _Sheet(
        child: StatefulBuilder(
          builder: (context, setLocal) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('Chat settings', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheet), icon: Icon(Icons.close_rounded, color: VyseColors.textDim)),
            ]),
            const _CtlLabel('Model'),
            for (final m in geminiModels)
              Pressable(
                onTap: () {
                  thread.model = m;
                  if (!thinkingLevelsFor(m).contains(thread.thinking)) thread.thinking = 'DEFAULT';
                  ChatStore.persist();
                  setLocal(() {});
                },
                builder: (context, hovered, _) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: thread.model == m ? VyseColors.accent.withValues(alpha: .14) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: thread.model == m ? VyseColors.accent.withValues(alpha: .4) : Colors.transparent),
                  ),
                  child: Row(children: [
                    Icon(thread.model == m ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                        size: 19, color: thread.model == m ? VyseColors.accent : VyseColors.textFaint),
                    const SizedBox(width: 10),
                    Text(m, style: TextStyle(fontSize: 14, fontWeight: thread.model == m ? FontWeight.w700 : FontWeight.w500)),
                  ]),
                ),
              ),
            const _CtlLabel('System instruction'),
            TextField(
              controller: sys,
              minLines: 3,
              maxLines: 6,
              style: const TextStyle(fontSize: 13.5, height: 1.4),
              decoration: InputDecoration(
                hintText: 'e.g. Translate everything to Kurdish (Sorani). Keep names as they are.',
                hintStyle: TextStyle(color: VyseColors.textFaint),
                filled: true,
                fillColor: VyseColors.surface.withValues(alpha: .58),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: VyseColors.stroke)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: VyseColors.stroke)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: VyseColors.accent.withValues(alpha: .6))),
              ),
              onChanged: (v) {
                thread.system = v;
                ChatStore.persist();
              },
            ),
            const _CtlLabel('Saved instructions'),
            if (ChatStore.savedInstructions.isEmpty)
              Text('None saved yet. Write an instruction above, then save it here to reuse it in any chat.',
                  style: TextStyle(fontSize: 12, color: VyseColors.textFaint, height: 1.4))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in ChatStore.savedInstructions)
                    Pressable(
                      onTap: () {
                        sys.text = s;
                        thread.system = s;
                        ChatStore.persist();
                        setLocal(() {});
                      },
                      tooltip: s,
                      builder: (context, hovered, _) => Container(
                        padding: const EdgeInsets.fromLTRB(11, 7, 4, 7),
                        decoration: BoxDecoration(
                          color: VyseColors.ink.withValues(alpha: hovered ? .12 : .06),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: VyseColors.ink.withValues(alpha: .09)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: Text(s.replaceAll('\n', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VyseColors.textDim)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 14),
                            color: VyseColors.textFaint,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                            tooltip: 'Forget this instruction',
                            onPressed: () async {
                              await ChatStore.removeSavedInstruction(s);
                              setLocal(() {});
                            },
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                onTap: () async {
                  if (sys.text.trim().isEmpty) return;
                  await ChatStore.addSavedInstruction(sys.text);
                  setLocal(() {});
                },
                tooltip: 'Keep this instruction for every chat',
                builder: (context, hovered, _) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: VyseColors.accent.withValues(alpha: hovered ? .2 : .13),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: VyseColors.accent.withValues(alpha: .35)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.bookmark_add_rounded, size: 15, color: VyseColors.accent),
                    const SizedBox(width: 6),
                    Text('Save current instruction',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: VyseColors.accent)),
                  ]),
                ),
              ),
            ),
            const _CtlLabel('Temperature'),
            Row(children: [
              Text('Precise', style: TextStyle(fontSize: 11.5, color: VyseColors.textFaint)),
              Expanded(
                child: Slider(
                  value: thread.temperature,
                  min: 0,
                  max: 1,
                  divisions: 20,
                  activeColor: VyseColors.accent,
                  onChanged: (v) {
                    thread.temperature = v;
                    setLocal(() {});
                  },
                  onChangeEnd: (_) => ChatStore.persist(),
                ),
              ),
              Text('Wild', style: TextStyle(fontSize: 11.5, color: VyseColors.textFaint)),
              SizedBox(
                width: 38,
                child: Text(thread.temperature.toStringAsFixed(1),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ]),
            const _CtlLabel('Thinking level'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final level in ['DEFAULT', ...thinkingLevelsFor(thread.model)])
                  Pressable(
                    onTap: () {
                      thread.thinking = level;
                      ChatStore.persist();
                      setLocal(() {});
                    },
                    builder: (context, hovered, _) {
                      final selected = thread.thinking == level ||
                          (level == 'DEFAULT' && !thinkingLevelsFor(thread.model).contains(thread.thinking));
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? VyseColors.accent.withValues(alpha: .16) : VyseColors.ink.withValues(alpha: hovered ? .1 : .05),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: selected ? VyseColors.accent.withValues(alpha: .45) : VyseColors.ink.withValues(alpha: .08)),
                        ),
                        child: Text(_levelName(level),
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? VyseColors.text : VyseColors.textDim)),
                      );
                    },
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Deeper thinking = smarter, slower answers. Helium: minimal to x-high · Hydrogen: low to x-high · 3.8 Flash: low to high.',
                  style: TextStyle(fontSize: 12, color: VyseColors.textFaint, height: 1.4)),
            ),
            const _CtlLabel('Tools'),
            _ToolToggle(
              icon: Icons.search_rounded,
              title: 'Google Search',
              sub: 'Live web answers — sources appear under the reply',
              value: thread.useSearch,
              onChanged: (v) {
                thread.useSearch = v;
                ChatStore.persist();
                setLocal(() {});
              },
            ),
            _ToolToggle(
              icon: Icons.link_rounded,
              title: 'URL context',
              sub: 'The model can read web pages whose links you paste',
              value: thread.useUrlContext,
              onChanged: (v) {
                thread.useUrlContext = v;
                ChatStore.persist();
                setLocal(() {});
              },
            ),
            _ToolToggle(
              icon: Icons.code_rounded,
              title: 'Code execution',
              sub: 'The model can run Python and show its work',
              value: thread.useCodeExecution,
              onChanged: (v) {
                thread.useCodeExecution = v;
                ChatStore.persist();
                setLocal(() {});
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text('Low for translation and facts, mid for writing stories. Keys rotate from Profile → Sources.',
                  style: TextStyle(fontSize: 12, color: VyseColors.textFaint, height: 1.4)),
            ),
          ]),
        ),
      ),
    ).whenComplete(() => sys.dispose());
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.thread, required this.selected, required this.onTap, required this.onDelete});
  final ChatThread thread;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final d = thread.updatedAt;
    final when = d.year == DateTime.now().year ? '${d.day}/${d.month}' : '${d.day}/${d.month}/${d.year}';
    final last = thread.messages.isEmpty ? '' : thread.messages.last.text.replaceAll('\n', ' ');
    return Pressable(
      onTap: onTap,
      tooltip: thread.title,
      builder: (context, hovered, _) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        decoration: BoxDecoration(
          color: selected ? VyseColors.accent.withValues(alpha: .13) : (hovered ? VyseColors.ink.withValues(alpha: .05) : Colors.transparent),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? VyseColors.accent.withValues(alpha: .3) : Colors.transparent),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(thread.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('$when · ${thread.model}${last.isEmpty ? '' : ' · $last'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: VyseColors.textFaint)),
            ]),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            color: VyseColors.textFaint,
            tooltip: 'Delete chat',
            onPressed: onDelete,
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.thread, required this.message, this.isLast = false});
  final ChatThread thread;
  final ChatMessage message;

  /// The newest message in the chat (gets Regenerate).
  final bool isLast;

  Future<void> _saveAsk(BuildContext context) async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheet) => _Sheet(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Save answer as', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ListTile(
            leading: Icon(Icons.article_rounded, color: VyseColors.text),
            title: const Text('Markdown (.md)'),
            subtitle: Text('With the chat title on top', style: TextStyle(color: VyseColors.textFaint, fontSize: 12)),
            onTap: () => Navigator.pop(sheet, 'md'),
          ),
          ListTile(
            leading: Icon(Icons.text_snippet_rounded, color: VyseColors.text),
            title: const Text('Text (.txt)'),
            subtitle: Text('The words alone, UTF-8', style: TextStyle(color: VyseColors.textFaint, fontSize: 12)),
            onTap: () => Navigator.pop(sheet, 'txt'),
          ),
          ListTile(
            leading: Icon(Icons.subtitles_rounded, color: VyseColors.text),
            title: const Text('Subtitles (.srt)'),
            subtitle: Text('UTF-8 — for players and subtitle editors', style: TextStyle(color: VyseColors.textFaint, fontSize: 12)),
            onTap: () => Navigator.pop(sheet, 'srt'),
          ),
        ]),
      ),
    );
    if (kind == null || !context.mounted) return;
    final File file;
    try {
      file = await ChatStore.saveToFile(thread, message, ext: kind);
    } catch (_) {
      if (!context.mounted) return;
      showToast(context, const Text('Could not save the file here', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          icon: Icons.error_outline_rounded);
      return;
    }
    if (!context.mounted) return;
    // iOS gets the real thing: the system share sheet with Save to Files.
    // The file is already written to this iPhone's app folder either way.
    if (await ChatStore.shareToFiles(file)) {
      if (!context.mounted) return;
      showToast(context, const Text('Saved on this iPhone', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          icon: Icons.check_circle_rounded);
      return;
    }
    if (!context.mounted) return;
    showToast(context, Text('Saved to ${file.path}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        icon: Icons.check_circle_rounded);
  }

  void _openLong(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _TextReaderPage(title: thread.title, text: message.text, onSave: () => _saveAsk(context)),
    ));
  }

  Future<void> _openSource(BuildContext context, GeminiSource s) async {
    final url = Uri.tryParse(s.uri);
    if (url == null) return;
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication).catchError((Object _) => false);
    if (!ok && context.mounted) {
      await Clipboard.setData(ClipboardData(text: s.uri));
      if (context.mounted) {
        showToast(context, const Text('Link copied', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.link_rounded);
      }
    }
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: message.text));
    if (!context.mounted) return;
    showToast(context, const Text('Copied', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.copy_rounded);
  }

  Widget _attachments() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final a in message.attachments)
            if (a.isImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(
                  File(a.path),
                  width: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 160,
                    height: 90,
                    color: VyseColors.surfaceHi,
                    child: Icon(Icons.broken_image_outlined, color: VyseColors.textFaint),
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: VyseColors.ink.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.description_outlined, size: 15, color: VyseColors.textDim),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m.role == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
          child: Container(
            margin: const EdgeInsets.only(top: 14, bottom: 4, left: 40),
            padding: const EdgeInsets.fromLTRB(15, 11, 15, 11),
            decoration: BoxDecoration(
              color: VyseColors.accent.withValues(alpha: .17),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(6),
              ),
              border: Border.all(color: VyseColors.accent.withValues(alpha: .28)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (m.attachments.isNotEmpty) ...[_attachments(), if (m.text.isNotEmpty) const SizedBox(height: 8)],
              if (m.text.isNotEmpty) Text(m.text, style: const TextStyle(fontSize: 15, height: 1.4)),
            ]),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6, right: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Glass(
          radius: 999,
          blur: 12,
          opacity: .45,
          padding: EdgeInsets.zero,
          borderColor: VyseColors.accent.withValues(alpha: .3),
          child: SizedBox(width: 34, height: 34, child: Icon(Icons.auto_awesome_rounded, size: 17, color: VyseColors.accent)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.thoughts.isNotEmpty && m.streaming) ...[
              Text(m.thoughts,
                  style: TextStyle(fontSize: 12.5, color: VyseColors.textFaint, fontStyle: FontStyle.italic, height: 1.45)),
              const SizedBox(height: 8),
            ],
            if (m.thoughts.isNotEmpty && !m.streaming) ...[
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                collapsedIconColor: VyseColors.textFaint,
                iconColor: VyseColors.accent,
                title: Text('Thought process',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: VyseColors.textDim)),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(m.thoughts,
                        style: TextStyle(fontSize: 12.5, color: VyseColors.textDim, height: 1.45)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            if (m.streaming && m.text.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 8), child: _TypingDots())
            else if (m.streaming)
              Text('${m.text} ', style: const TextStyle(fontSize: 15, height: 1.5))
            else if (m.text.isNotEmpty && m.text.length > 3000)
              _LongBox(text: m.text, onOpen: () => _openLong(context), onSave: () => _saveAsk(context), onCopy: () => _copy(context))
            else if (m.text.isNotEmpty)
              SelectableText(m.text, style: const TextStyle(fontSize: 15, height: 1.5)),
            if (m.sources.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in m.sources)
                    Pressable(
                      onTap: () => _openSource(context, s),
                      tooltip: s.uri,
                      builder: (context, hovered, _) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: VyseColors.ink.withValues(alpha: hovered ? .12 : .06),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: VyseColors.ink.withValues(alpha: .09)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.link_rounded, size: 13, color: VyseColors.accent),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: Text(s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: VyseColors.textDim)),
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            ],
            if (m.error != null) ...[
              const SizedBox(height: 8),
              Text(m.error!, style: const TextStyle(fontSize: 12.5, color: Color(0xFFF87171), height: 1.4)),
            ],
            if (!m.streaming && (m.error != null ? isLast : m.text.isNotEmpty)) ...[
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (m.error == null) ...[
                  _MsgAction(icon: Icons.copy_rounded, label: 'Copy', onTap: () => _copy(context)),
                  const SizedBox(width: 8),
                  _MsgAction(icon: Icons.download_rounded, label: 'Save', onTap: () => _saveAsk(context)),
                ],
                if (isLast) ...[
                  if (m.error == null) const SizedBox(width: 8),
                  _MsgAction(icon: Icons.refresh_rounded, label: 'Regenerate', onTap: () => ChatStore.retryLast(thread)),
                ],
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _MsgAction extends StatelessWidget {
  const _MsgAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        tooltip: label,
        builder: (context, hovered, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: VyseColors.ink.withValues(alpha: hovered ? .12 : .06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: VyseColors.ink.withValues(alpha: .09)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: VyseColors.textDim),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: VyseColors.textDim)),
          ]),
        ),
      );
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 7,
              height: 7,
              margin: EdgeInsets.only(right: i == 2 ? 0 : 5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: VyseColors.accent.withValues(alpha: .35 + .65 * (0.5 + 0.5 * math.sin(_c.value * 6.283 - i * 1.1))),
              ),
            ),
        ]),
      );
}

class _RoundGlass extends StatelessWidget {
  const _RoundGlass({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        tooltip: tooltip,
        builder: (context, hovered, pressed) => AnimatedScale(
          scale: pressed ? .92 : 1,
          duration: const Duration(milliseconds: 120),
          child: Glass(
            radius: 999,
            blur: 14,
            opacity: hovered ? .6 : .45,
            padding: EdgeInsets.zero,
            child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: VyseColors.text)),
          ),
        ),
      );
}

/// A sheet in the app's dress: surface, rounded top, drag handle.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: VyseColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          border: Border(top: BorderSide(color: VyseColors.stroke)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: VyseColors.strokeHi, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 10),
              Flexible(child: SingleChildScrollView(child: child)),
            ]),
          ),
        ),
      );
}

/// The chat's own scrollbar: always visible and grabbable on every
/// platform (phones included), so a long answer can be jumped through
/// with a finger instead of swiped for minutes.
class _FastScrollbar extends StatelessWidget {
  const _FastScrollbar({required this.controller, required this.child});
  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ScrollbarTheme(
        data: ScrollbarThemeData(
          thickness: WidgetStateProperty.all(7.0),
          thumbColor: WidgetStateProperty.all(VyseColors.accent.withValues(alpha: .65)),
          trackColor: WidgetStateProperty.all(Colors.transparent),
          radius: const Radius.circular(8),
          minThumbLength: 48,
        ),
        child: Scrollbar(
          controller: controller,
          thumbVisibility: true,
          interactive: true,
          child: child,
        ),
      );
}

String _fmtInt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// A long answer folded into a box: the opening lines, then tap to read it
/// all (and save it from there). Keeps long translations from flooding the chat.
class _LongBox extends StatelessWidget {
  const _LongBox({required this.text, required this.onOpen, required this.onSave, required this.onCopy});
  final String text;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onOpen,
        tooltip: 'Open the full text',
        builder: (context, hovered, _) => Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          decoration: BoxDecoration(
            color: VyseColors.ink.withValues(alpha: hovered ? .07 : .04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VyseColors.ink.withValues(alpha: .1)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, color: VyseColors.textDim, height: 1.45)),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.open_in_full_rounded, size: 14, color: VyseColors.accent),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Long answer · ${_fmtInt(text.length)} characters — tap to open',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: VyseColors.accent)),
              ),
              IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  color: VyseColors.textDim,
                  tooltip: 'Copy',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: onCopy),
              IconButton(
                  icon: const Icon(Icons.download_rounded, size: 17),
                  color: VyseColors.textDim,
                  tooltip: 'Save to Files',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: onSave),
            ]),
          ]),
        ),
      );
}

/// The full words on their own page: scrollable, selectable, with the fast
/// scrollbar — for translations and long writing.
class _TextReaderPage extends StatefulWidget {
  const _TextReaderPage({required this.title, required this.text, this.onSave});
  final String title;
  final String text;
  final VoidCallback? onSave;

  @override
  State<_TextReaderPage> createState() => _TextReaderPageState();
}

class _TextReaderPageState extends State<_TextReaderPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    showToast(context, const Text('Copied', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), icon: Icons.copy_rounded);
  }

  @override
  Widget build(BuildContext context) {
    final save = widget.onSave;
    return Scaffold(
      backgroundColor: VyseColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(widget.title,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Copy', onPressed: _copy, icon: const Icon(Icons.copy_rounded)),
          if (save != null) IconButton(tooltip: 'Save to Files', onPressed: save, icon: const Icon(Icons.download_rounded)),
        ],
      ),
      body: _FastScrollbar(
        controller: _scroll,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
          child: SelectableText(widget.text, style: const TextStyle(fontSize: 15, height: 1.55)),
        ),
      ),
    );
  }
}

String _levelName(String level) => switch (level) {
      'DEFAULT' => 'Default',
      'MINIMAL' => 'Minimal',
      'LOW' => 'Low',
      'MEDIUM' => 'Medium',
      'HIGH' => 'High',
      'XHIGH' => 'X-High',
      _ => level,
    };

/// One on/off tool in the chat settings, in the app's dress.
class _ToolToggle extends StatelessWidget {
  const _ToolToggle({required this.icon, required this.title, required this.sub, required this.value, required this.onChanged});
  final IconData icon;
  final String title;
  final String sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(icon, size: 19, color: value ? VyseColors.accent : VyseColors.textDim),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              Text(sub, style: TextStyle(fontSize: 11.5, color: VyseColors.textFaint, height: 1.3)),
            ]),
          ),
          Switch(value: value, activeTrackColor: VyseColors.accent, activeThumbColor: Colors.white, onChanged: onChanged),
        ]),
      );
}

class _CtlLabel extends StatelessWidget {
  const _CtlLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(color: VyseColors.accent, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 8),
          Text(text.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: VyseColors.textDim)),
        ]),
      );
}
