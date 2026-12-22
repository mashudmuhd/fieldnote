import 'package:fieldnote/features/visits/domain/retry.dart';
import 'package:fieldnote/features/visits/domain/visit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shop limit counts graphemes including joined emoji', () {
    const glyph = '👩🏽‍🔧';
    validateVisit(glyph * shopLimit, 'Closed', '');
    expect(
      () => validateVisit(glyph * (shopLimit + 1), 'Closed', ''),
      throwsFormatException,
    );
  });
  test(
    'jitter stays within the exponential window and never exceeds the cap',
    () {
      for (var n = 0; n < 10; n++) {
        final max = retryDelay(n);
        expect(
          retryDelay(n, sample: 0).inMilliseconds,
          max.inMilliseconds * 0.8,
        );
        expect(retryDelay(n, sample: 0.5), lessThan(max));
        expect(max, lessThanOrEqualTo(const Duration(minutes: 2)));
      }
    },
  );
}
