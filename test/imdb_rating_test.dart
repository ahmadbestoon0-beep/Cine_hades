// The IMDb score read out of a title page (lib/data/catalog/imdb_rating.dart):
// the structured-data aggregate first, then the page's own rating value, and
// nothing at all from a page that carries neither.
import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/data/catalog/imdb_rating.dart';

void main() {
  test('the aggregate rating in the structured data', () {
    const html = '<script type="application/ld+json">{"@type":"Movie","aggregateRating":{"@type":"AggregateRating","ratingValue":"8.7","bestRating":10,"ratingCount":123456}}</script>';
    expect(ImdbRatings.parseImdbRating(html), 8.7);
  });

  test('a numeric (unquoted) rating value', () {
    const html = '{"aggregateRating":{"ratingValue":7.25,"bestRating":10}}';
    expect(ImdbRatings.parseImdbRating(html), 7.25);
  });

  test('the itemprop rating', () {
    const html = '<span itemprop="ratingValue">6.4</span><span itemprop="bestRating">10</span>';
    expect(ImdbRatings.parseImdbRating(html), 6.4);
  });

  test('a bare rating value when nothing better is there', () {
    const html = '{"ratingValue":"9.1","userRating":4}';
    expect(ImdbRatings.parseImdbRating(html), 9.1);
  });

  test('nothing in, nothing out', () {
    expect(ImdbRatings.parseImdbRating('<html><body>blocked</body></html>'), isNull);
    expect(ImdbRatings.parseImdbRating(''), isNull);
    expect(ImdbRatings.parseImdbRating('{"ratingValue":"12.5"}'), isNull);
    expect(ImdbRatings.parseImdbRating('{"ratingValue":"0"}'), isNull);
  });
}
