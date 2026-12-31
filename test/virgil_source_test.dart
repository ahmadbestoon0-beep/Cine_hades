// Virgil (seek.zqpvr.net, formerly get.zqpvr.net), a film source that plays the direct links (DDL) of your own
// Virgil account. Made-up pages here: the search address's shape, the direct links a
// result lists, the film/episode picking, the sign-in form's fields, and what never
// goes to a file host. Against the real site, with a real account: not run here — the
// sign-in and search are answered only by a session on the device that owns the account.
import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/sources/film_sources/virgil.dart';

const _results = r'''
<a href="https://files.example.com/Interstellar.2014.2160p.mkv?token=fake">Interstellar 2160p</a>
<a href="https://files.example.com/Interstellar.2014.1080p.mp4">Interstellar 1080p</a>
<a href="/ddl/Interstellar.2014.720p.mkv">Interstellar 720p</a>
<div data-url="https://files.example.com/Interstellar.2014.480p.webm"></div>
<a href="https://files.example.com/Interstellar.2014.2160p.mkv?token=fake">again</a>
<a href="https://get.zqpvr.net/login">Sign in</a>
<a href="https://files.example.com/readme.txt">readme</a>
''';

void main() {
  tearDown(() {
    virgilCookie = null;
  });

  test('the search words and address carry the title, the year and the episode', () {
    expect(
      virgilSearchQuery(title: 'Interstellar', year: 2014, isTv: false),
      'Interstellar 2014',
    );
    expect(
      virgilSearchQuery(title: 'Breaking Bad', isTv: true, season: 3, episode: 7),
      'Breaking Bad S03E07',
    );
    final url = virgilSearchUrl(query: 'Interstellar 2014', category: 'tv', r: 'tok123');
    expect(url, startsWith('https://seek.zqpvr.net/?'));
    expect(url, contains('cat=tv'));
    expect(url, contains('Interstellar'));
    expect(url, contains('2014'));
    expect(url, contains('r=tok123'));
    expect(virgilSearchUrl(query: 'x', category: ''), isNot(contains('cat=')));
    expect(virgilCategories(false), contains('tv'));
    expect(virgilCategories(true), contains('tv'));
  });

  test('a size is named from the words a file name uses', () {
    expect(virgilQualityOf('Interstellar.2014.2160p.mkv'), '4K');
    expect(virgilQualityOf('Show.S01E02.1080p.WEB-DL'), '1080p');
    expect(virgilQualityOf('Film.720p.mp4'), '720p');
    expect(virgilQualityOf('plain.mkv'), 'Auto');
  });

  test('direct links are read out of a results page, once each', () {
    final found = virgilParseResults(_results);
    expect(found.length, 4, reason: 'the login page and the .txt are not streams, and the repeat is one link');
    expect(found.first.url, 'https://files.example.com/Interstellar.2014.2160p.mkv?token=fake');
    expect(found.first.quality, '4K');
    expect(found[1].quality, '1080p');
    expect(found[2].url, 'https://seek.zqpvr.net/ddl/Interstellar.2014.720p.mkv', reason: 'a same-site DDL address, made absolute');
    expect(found.last.quality, '480p');
    expect(found.every((f) => f.server == 'Virgil'), isTrue);
  });

  test('the session cookie goes to Virgil itself, never to a file host', () {
    virgilCookie = 'session=secret';
    final found = virgilParseResults(_results);
    final sameSite = found.singleWhere((f) => f.url.contains('seek.zqpvr.net'));
    expect(sameSite.headers['Cookie'], 'session=secret');
    final fileHost = found.firstWhere((f) => f.url.contains('files.example.com'));
    expect(fileHost.headers.containsKey('Cookie'), isFalse);
    expect(fileHost.headers['Referer'], 'https://seek.zqpvr.net/');
  });

  test('a film keeps its own links and starts on the best of them', () {
    final found = virgilForTitle(
      virgilParseResults('''
$_results
<a href="https://files.example.com/Something.Else.2014.2160p.mkv">other film</a>
<a href="https://files.example.com/Interstellar.1977.2160p.mkv">the documentary</a>
'''),
      title: 'Interstellar',
      year: 2014,
      isTv: false,
    );
    expect(found.first.url, contains('Interstellar.2014.2160p'));
    expect(found.every((f) => f.url.contains('Interstellar')), isTrue);
  });

  test('an episode keeps only the links named for that episode', () {
    final found = virgilForTitle(
      virgilParseResults(r'''
<a href="https://files.example.com/Breaking.Bad.S03E07.720p.mkv">720p</a>
<a href="https://files.example.com/Breaking.Bad.S03E07.1080p.mkv">1080p</a>
<a href="https://files.example.com/Breaking.Bad.S03E08.2160p.mkv">next one</a>
<a href="https://files.example.com/Another.Show.S03E07.2160p.mkv">another show</a>
'''),
      title: 'Breaking Bad',
      isTv: true,
      season: 3,
      episode: 7,
    );
    expect(found.length, 2);
    expect(found.first.url, contains('S03E07.1080p'), reason: 'best size first, among this episode’s links');
  });

  test('the r token is taken from a hidden field, else from an address', () {
    expect(virgilExtractR('<input type="hidden" name="r" value="tok123">'), 'tok123');
    expect(virgilExtractR('<a href="/?cat=tv&amp;q=x&amp;r=abc-123.x_y">x</a>'), 'abc-123.x_y');
    expect(virgilExtractR('<p>nothing handed out</p>'), isNull);
  });

  test('the sign-in form’s fields are read whatever they are called', () {
    final fields = virgilLoginFields(r'''
<input type="hidden" name="r" value="tok123">
<input type="text" name="name">
<input type="password" name="password">
''');
    expect(fields.userField, 'name');
    expect(fields.passField, 'password');
    expect(fields.hidden, {'r': 'tok123'});
    expect(
      virgilLoginAction('<form method="post" action="/signin">'),
      'https://seek.zqpvr.net/signin',
    );
    expect(virgilLoginAction('<p>no form</p>'), 'https://seek.zqpvr.net/login');
  });

  test('the sign-in page is told from an answer, and set-cookie is tidied', () {
    expect(
      virgilLooksLoggedOut('<title>Sign in - Virgil Search</title><input type="password" name="password">'),
      isTrue,
    );
    // the site's new name and sign-in page ("Seek", Name + Password, no pan-and-logout words)
    expect(
      virgilLooksLoggedOut('<title>Seek</title><input type="text" name="name"><input type="password" name="password">'),
      isTrue,
    );
    expect(virgilLooksLoggedOut(_results), isFalse);
    expect(
      virgilCookieFrom('session=abc; Expires=Wed, 21 Oct 2026 07:28:00 GMT; Path=/; HttpOnly'),
      'session=abc',
    );
  });
}
