import 'package:flutter_test/flutter_test.dart';
import 'package:ilovemywife/common.dart';

void main() {
  test('timeAgo', () {
    final now = DateTime(2026, 12, 18, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 30)), now), 'ahora');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now), '5 min');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3 h');
    expect(timeAgo(now.subtract(const Duration(days: 2)), now), '2 d');
    expect(timeAgo(DateTime(2026, 1, 2), now), '2/1/2026');
  });
}
