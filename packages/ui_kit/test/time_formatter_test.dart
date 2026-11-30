import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('formatTime12h formats AM/PM in English and ص/م in Arabic without 24h fallback', () {
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 0, 0), locale: 'en'), '12:00 AM');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 8, 5), locale: 'en'), '8:05 AM');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 12, 0), locale: 'en'), '12:00 PM');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 17, 0), locale: 'en'), '5:00 PM');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 23, 30), locale: 'en'), '11:30 PM');

    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 0, 0), locale: 'ar'), '12:00 ص');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 8, 0), locale: 'ar'), '8:00 ص');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 12, 30), locale: 'ar'), '12:30 م');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 17, 0), locale: 'ar'), '5:00 م');
    expect(TimeFormatter.formatTime12h(DateTime(2026, 11, 30, 23, 0), locale: 'ar'), '11:00 م');
  });

  test('formatTimeRange12h formats shift ranges cleanly in AR and EN', () {
    final start = DateTime(2026, 11, 30, 17, 0);
    final end = DateTime(2026, 11, 30, 23, 0);
    expect(
      TimeFormatter.formatTimeRange12h(start, end, locale: 'ar'),
      '5:00 م - 11:00 م',
    );
    expect(
      TimeFormatter.formatTimeRange12h(start, end, locale: 'en'),
      '5:00 PM - 11:00 PM',
    );
  });
}
