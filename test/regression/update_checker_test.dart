import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/update_checker.dart';

void main() {
  group('版本比较', () {
    test('远端更高', () {
      expect(UpdateChecker.isNewer('0.9.10', '0.9.9'), isTrue);
      expect(UpdateChecker.isNewer('1.0.0', '0.9.102'), isTrue);
    });

    test('相同版本不算更新', () {
      expect(UpdateChecker.isNewer('0.9.102', '0.9.102'), isFalse);
    });

    test('远端更低', () {
      expect(UpdateChecker.isNewer('0.9.9', '0.9.10'), isFalse);
    });

    test('忽略多余段与缺省段', () {
      expect(UpdateChecker.isNewer('1.0', '0.9.102'), isTrue);
      expect(UpdateChecker.isNewer('1.0.0', '1.0'), isFalse);
    });
  });
}
