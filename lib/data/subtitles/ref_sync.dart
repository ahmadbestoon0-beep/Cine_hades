// "Sync with an existing subtitle": time the subtitle in use against another subtitle of
// the same title that already fits the video, line by line, and move the file in use to
// the reference's timing — instantly, without listening to anything.
//
// How it works: both files carry the same dialogue, so the same lines appear in both with
// (usually) the same words. Lines whose words occur in both files are paired; from those
// pairs the timing relation is fitted robustly — a constant shift when the files only
// disagree by when they start, a speed (23.976 against 25 fps and the like) when one
// slowly slides against the other. Pairs that disagree with the fit are dropped as noise
// (a repeated "Yes." here and there, a line only one file has), and the result is refused
// unless enough lines clearly agree, so a wrong pick changes nothing.
//
// When the files share no words to pair — another language, or the same lines worded
// differently by two translators — the timings alone are fitted instead, stretch by
// stretch, the way the automatic sync judges a file against the video's own lines.
// Either way only the answer is a timing: the words in use are never touched.
//
// The result is a [SyncMap] over the current file's seconds: a line of the file at c
// belongs at c × speed + shift in the film (the reference file's own times).

import 'auto_sync.dart';

/// One subtitle line: (start, end in file seconds, words).
typedef RefCue = (double, double, String);

/// What [syncWithReference] found: where the current file's lines belong, and how much
/// evidence backs it.
class RefSyncResult {
  const RefSyncResult({required this.map, required this.matched, required this.pairs, required this.span, required this.drift});

  /// The current file timed onto the reference: follow it like any other sync.
  final SyncMap map;

  /// Lines that agree with [map] (within a second) — the evidence for it.
  final int matched;

  /// Candidate line pairs the fit was worked out from.
  final int pairs;

  /// Seconds of the film the matched lines span (a drift needs a long span to claim).
  final double span;

  /// The map carries a speed, not just a shift.
  final bool drift;

  /// The shift at the film's start: the constant offset for a plain shift, the intercept
  /// for a drift.
  double get offset => map.parts.first.$3;
}

typedef _Prep = ({double start, String norm, Set<String> tokens});

const _punct = '.,;:!?\'"`“”‘’«»…()[]{}<>|/\\@#\$%^&*+=~_-';
final _punctCodes = _punct.codeUnits.toSet();

/// A line stripped of everything but its words, lower-cased: HTML and ASS tags go, SDH
/// sounds in [brackets] and (parentheses) go, punctuation goes, a leading speaker label
/// ("MARIA: …") goes, so the same line reads the same in two files that formatted it
/// differently. Letters of every script are kept.
String normalizeCueText(String text) {
  final lines = <String>[];
  for (final raw in text.split('\n')) {
    var line = raw.replaceAll(RegExp(r'<[^>]*>|\{[^}]*\}'), ' ').replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ');
    line = line.trim();
    if (line.startsWith('- ')) line = line.substring(2).trim();
    if (line.startsWith('♪')) line = line.substring(1).trim();
    final speaker = RegExp(r'^[^:\n]{1,30}:\s+').firstMatch(line);
    if (speaker != null) {
      final label = speaker.group(0)!;
      final rest = line.substring(speaker.end);
      final words = label.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      if (words <= 3 && rest.isNotEmpty && !RegExp(r'^\d').hasMatch(label)) line = rest;
    }
    final buf = StringBuffer();
    for (final code in line.toLowerCase().codeUnits) {
      buf.write(_punctCodes.contains(code) ? ' ' : String.fromCharCode(code));
    }
    final clean = buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isNotEmpty) lines.add(clean);
  }
  return lines.join(' ');
}

List<_Prep> _prep(List<RefCue> cues) {
  final out = <_Prep>[];
  for (final c in cues) {
    final norm = normalizeCueText(c.$3);
    if (norm.isEmpty) continue;
    out.add((start: c.$1, norm: norm, tokens: norm.split(' ').where((w) => w.isNotEmpty).toSet()));
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

double _median(List<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

/// Word overlap of two normalized lines: 0 (nothing in common) to 1 (the same words).
double _dice(Set<String> a, Set<String> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  var both = 0;
  for (final w in a) {
    if (b.contains(w)) both++;
  }
  return 2 * both / (a.length + b.length);
}

typedef _Pair = ({double cur, double ref});

/// Speeds of the usual frame-rate disagreements: besides 1x, a file timed for 25 fps
/// played against 23.976 (and the other small ratios) slides by exactly one of these.
const _knownSpeeds = [0.95904, 1.04271, 0.999, 1.001, 0.96, 1.04167];

/// Fits `ref = cur × speed + shift` to [pairs], keeping only the pairs that agree with
/// the fit (within a second). The constant-shift fit comes first; a speed is used only
/// when the pairs really slide (over a long enough span that it matters) and the slide
/// is a plausible one. Null when there is nothing to fit.
({double speed, double shift, List<_Pair> agreeing})? _fit(List<_Pair> pairs) {
  if (pairs.length < 3) return null;
  final medianDelta = _median([for (final p in pairs) p.ref - p.cur]);
  var agreeing = [for (final p in pairs) if ((p.ref - p.cur - medianDelta).abs() <= 1.0) p];
  if (agreeing.length < 3) {
    // Take the closest half to the median shift rather than nothing.
    final byCloseness = [...pairs]..sort((a, b) => (a.ref - a.cur - medianDelta).abs().compareTo((b.ref - b.cur - medianDelta).abs()));
    agreeing = byCloseness.take(pairs.length < 6 ? pairs.length : pairs.length ~/ 2).toList();
  }
  if (agreeing.isEmpty) return null;

  // Least squares on the agreeing pairs, then refit on the pairs the line itself agrees with.
  ({double speed, double shift}) line(List<_Pair> ps) {
    var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    for (final p in ps) {
      sx += p.cur;
      sy += p.ref;
      sxx += p.cur * p.cur;
      sxy += p.cur * p.ref;
    }
    final n = ps.length.toDouble();
    final denom = n * sxx - sx * sx;
    if (denom.abs() < 1e-9) return (speed: 1.0, shift: medianDelta);
    final speed = (n * sxy - sx * sy) / denom;
    return (speed: speed, shift: (sy - speed * sx) / n);
  }

  var fit = line(agreeing);
  final onLine = [for (final p in pairs) if ((p.ref - (p.cur * fit.speed + fit.shift)).abs() <= 1.0) p];
  if (onLine.length >= 3) {
    agreeing = onLine;
    fit = line(agreeing);
  }

  final xs = [for (final p in agreeing) p.cur];
  final span = xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b);
  final speed = fit.speed;
  final slides = (speed - 1).abs() * span;
  if (speed >= 0.9 && speed <= 1.1 && slides > 1.0) {
    var useSpeed = speed;
    var closest = 0.002;
    for (final known in _knownSpeeds) {
      final off = (known - speed).abs();
      if (off < closest) {
        closest = off;
        useSpeed = known;
      }
    }
    final shift = _median([for (final p in agreeing) p.ref - useSpeed * p.cur]);
    final exact = [for (final p in pairs) if ((p.ref - (p.cur * useSpeed + shift)).abs() <= 1.0) p];
    return (speed: useSpeed, shift: shift, agreeing: exact.length >= 3 ? exact : agreeing);
  }
  final shift = _median([for (final p in agreeing) p.ref - p.cur]);
  return (speed: 1.0, shift: shift, agreeing: agreeing);
}

/// Times [current] (the file in use) against [reference] (a subtitle that already fits
/// the video). First by their matching lines, and when the two share no words to pair
/// (another language, or the same lines worded differently) by their timings alone —
/// first the close fit, then the looser rhythm fit for two files timed independently.
/// Null when none clearly fits — a different title, too little in common — in which
/// case nothing should change.
RefSyncResult? syncWithReference(List<RefCue> current, List<RefCue> reference) =>
    _syncByWords(current, reference) ?? _syncByTiming(current, reference) ?? _syncByRhythm(current, reference);

/// The matching-lines fit: lines whose words occur in both files are paired, and the
/// timing relation is fitted over those pairs (see the file's header).
RefSyncResult? _syncByWords(List<RefCue> current, List<RefCue> reference) {
  final cur = _prep(current);
  final ref = _prep(reference);
  if (cur.isEmpty || ref.isEmpty) return null;

  final refByText = <String, List<int>>{};
  for (var i = 0; i < ref.length; i++) {
    (refByText[ref[i].norm] ??= []).add(i);
  }
  // First pass: lines whose words occur once in the reference pair up directly, wherever
  // they sit — that is what lets a sliding file (whose shift changes over the film) fit.
  final pairs = <_Pair>[];
  final usedRef = <int>{};
  for (final c in cur) {
    final hits = refByText[c.norm];
    if (hits == null || hits.length != 1) continue;
    final i = hits.single;
    if (!usedRef.add(i)) continue;
    pairs.add((cur: c.start, ref: ref[i].start));
  }
  final provisional = _fit(pairs);
  if (provisional == null) return null;

  // Second pass: with a provisional timing, the searches tighten — repeated lines pair
  // with their nearest occurrence under it, and lines the two files worded slightly
  // differently pair with the best-matching neighbour in time.
  double expectedAt(double curStart) => curStart * provisional.speed + provisional.shift;
  int lowerBound(double t) {
    var lo = 0, hi = ref.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (ref[mid].start < t) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  for (final c in cur) {
    final expected = expectedAt(c.start);
    final hits = refByText[c.norm];
    if (hits != null && hits.length > 1) {
      var best = -1;
      var bestDist = 2.0;
      for (final i in hits) {
        if (usedRef.contains(i)) continue;
        final dist = (ref[i].start - expected).abs();
        if (dist < bestDist) {
          bestDist = dist;
          best = i;
        }
      }
      if (best >= 0 && usedRef.add(best)) pairs.add((cur: c.start, ref: ref[best].start));
      continue;
    }
    if (hits != null) continue; // already paired in the first pass (or taken)
    if (c.norm.length < 3) continue;
    var best = -1;
    var bestScore = 0.8;
    var bestDist = double.infinity;
    var i = lowerBound(expected - 2.0);
    while (i < ref.length && ref[i].start <= expected + 2.0) {
      if (!usedRef.contains(i)) {
        final score = _dice(c.tokens, ref[i].tokens);
        final dist = (ref[i].start - expected).abs();
        if (score >= 0.8 && (score > bestScore || (score == bestScore && dist < bestDist))) {
          bestScore = score;
          bestDist = dist;
          best = i;
        }
      }
      i++;
    }
    if (best >= 0 && usedRef.add(best)) pairs.add((cur: c.start, ref: ref[best].start));
  }

  final fit = _fit(pairs);
  if (fit == null) return null;
  final matched = fit.agreeing.length;
  if (matched < 6) return null;
  if (matched < pairs.length * 0.35) return null;
  final xs = [for (final p in fit.agreeing) p.cur];
  final span = xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b);
  final drift = fit.speed != 1.0;
  return RefSyncResult(
    map: SyncMap([(0.0, fit.speed, fit.shift)]),
    matched: matched,
    pairs: pairs.length,
    span: span,
    drift: drift,
  );
}

/// The timings-only fit, for files whose words cannot be paired: the same dialogue is
/// spoken at the same moments in both, in any language and however each translator
/// worded it, so the two files' line starts can be judged the way [fitSubtitles]
/// judges a file against the video's own lines — stretch by stretch, shift and speed,
/// refused unless the stretches clearly agree. Only the timing is taken from the
/// reference; [current]'s words are never touched.
RefSyncResult? _syncByTiming(List<RefCue> current, List<RefCue> reference) {
  List<Span> spansOf(List<RefCue> cues) => [for (final c in cues) (c.$1, c.$2)];
  final refSpans = spansOf(reference);
  final curSpans = spansOf(current);
  if (refSpans.isEmpty || curSpans.isEmpty) return null;
  var end = 0.0;
  for (final s in refSpans) {
    if (s.$2 > end) end = s.$2;
  }
  final AutoSyncVerdict verdict;
  try {
    verdict = fitSubtitles(refSpans, curSpans, [(0.0, end)], whole: true);
  } catch (_) {
    return null;
  }
  final map = verdict.map;
  if (verdict.kind != AutoSyncKind.fits || map == null) return null;

  // How many of the current file's lines land on a reference line under the map.
  final starts = [for (final s in refSpans) s.$1]..sort();
  var matched = 0;
  for (final c in current) {
    final t = map.filmAt(c.$1);
    var lo = 0, hi = starts.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (starts[mid] < t) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final near = (lo < starts.length && (starts[lo] - t).abs() <= .5) || (lo > 0 && (starts[lo - 1] - t).abs() <= .5);
    if (near) matched++;
  }
  if (matched < 6 || matched < current.length * .3) return null;
  return RefSyncResult(
    map: map,
    matched: matched,
    pairs: current.length,
    span: end - starts.first,
    drift: map.parts.any((p) => p.$2 != 1.0),
  );
}

/// First index in [a] (sorted) whose value is >= [t].
int _lowerBound(List<double> a, double t) {
  var lo = 0, hi = a.length;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (a[mid] < t) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// The lenient timings fit, last resort: two files timed independently (another
/// language, another translator) disagree line by line by up to a second while saying
/// the same dialogue — too much for [fitSubtitles]'s 0.3 s together-window, which
/// judges a file against the video's own lines. Here the rough alignment is found from
/// a histogram of start differences (per plausible speed), each line is paired with
/// its nearest neighbour under it, and [_fit] does the rest. Accepted only when most
/// lines of both files land together, tightly: a different title's starts fill the
/// pairing window at random and fail that, however the histogram is searched.
RefSyncResult? _syncByRhythm(List<RefCue> current, List<RefCue> reference) {
  final cur = [for (final c in current) c.$1]..sort();
  final ref = [for (final c in reference) c.$1]..sort();
  if (cur.isEmpty || ref.isEmpty) return null;

  ({double speed, double shift, List<_Pair> agreeing, int pairs})? best;
  for (final rough in const [1.0, 25 / 23.976, 23.976 / 25, 24 / 23.976, 23.976 / 24, 1.001, 0.999]) {
    // how far apart nearby starts are, in 0.25 s steps over +-180 s, smoothed
    const bin = .25;
    const reach = 180.0;
    final size = ((2 * reach) / bin).round() + 1;
    final h = List<int>.filled(size, 0);
    for (final c in cur) {
      final cs = c * rough;
      var j = _lowerBound(ref, cs - reach);
      while (j < ref.length && ref[j] <= cs + reach) {
        final b = ((ref[j] - cs + reach) / bin).round();
        if (b >= 0 && b < size) h[b]++;
        j++;
      }
    }
    var peak = 0;
    var peakScore = -1;
    for (var k = 0; k < size; k++) {
      var t = 0;
      for (var q = -2; q <= 2; q++) {
        final x = k + q;
        if (x >= 0 && x < size) t += h[x] * (5 - q.abs());
      }
      if (t > peakScore) {
        peakScore = t;
        peak = k;
      }
    }
    final shift0 = -reach + peak * bin;
    final pairs = <_Pair>[];
    for (final c in cur) {
      final t = c * rough + shift0;
      final j = _lowerBound(ref, t);
      double? near;
      for (final cand in [if (j < ref.length) ref[j], if (j > 0) ref[j - 1]]) {
        if ((cand - t).abs() <= 1.0 && (near == null || (cand - t).abs() < (near - t).abs())) near = cand;
      }
      if (near != null) pairs.add((cur: c, ref: near));
    }
    final got = _fit(pairs);
    if (got == null) continue;
    final matched = got.agreeing.length;
    if (best == null || matched > best.agreeing.length || (matched == best.agreeing.length && (got.speed - 1).abs() < (best.speed - 1).abs())) {
      best = (speed: got.speed, shift: got.shift, agreeing: got.agreeing, pairs: pairs.length);
    }
  }
  if (best == null) return null;
  final matched = best.agreeing.length;
  if (matched < 6) return null;
  final smaller = cur.length < ref.length ? cur.length : ref.length;
  if (matched < smaller * .8) return null;

  // The evidence, recounted under the fitted line: how far off the landed lines are,
  // and how many land close, not merely within the pairing window.
  final residuals = <double>[];
  var tight = 0;
  for (final c in cur) {
    final t = c * best.speed + best.shift;
    final j = _lowerBound(ref, t);
    double? near;
    for (final cand in [if (j < ref.length) ref[j], if (j > 0) ref[j - 1]]) {
      if ((cand - t).abs() <= 1.0 && (near == null || (cand - t).abs() < (near - t).abs())) near = cand;
    }
    if (near != null) {
      final r = (near - t).abs();
      residuals.add(r);
      if (r <= .5) tight++;
    }
  }
  if (residuals.isEmpty || _median(residuals) > .45 || tight < cur.length * .57) return null;
  final xs = [for (final p in best.agreeing) p.cur];
  final span = xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b);
  if (span < 180) return null;
  return RefSyncResult(
    map: SyncMap([(0.0, best.speed, best.shift)]),
    matched: matched,
    pairs: best.pairs,
    span: span,
    drift: best.speed != 1.0,
  );
}
