import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/services/update_service.dart';

void main() {
  // Only build numbers are compared, so a version reset (0.9.0+87 -> 0.5.0+88)
  // still reaches every device.
  test('a higher build is an update', () {
    expect(UpdateService.isNewer(serverBuild: 88, currentBuild: 87), isTrue);
    expect(UpdateService.isNewer(serverBuild: 100, currentBuild: 99), isTrue);
  });

  test('the same or a lower build is not', () {
    expect(UpdateService.isNewer(serverBuild: 88, currentBuild: 88), isFalse);
    expect(UpdateService.isNewer(serverBuild: 71, currentBuild: 88), isFalse);
  });
}
