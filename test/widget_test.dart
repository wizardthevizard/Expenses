import 'package:flutter_test/flutter_test.dart';
import 'package:tabs/core/dates.dart';

// Present so `flutter create` doesn't generate the counter-app sample test.
void main() {
  test('date helpers', () {
    expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(groupedLabel(), isNotEmpty);
  });
}

String groupedLabel() => dayMonth(DateTime(2026, 12, 7));
