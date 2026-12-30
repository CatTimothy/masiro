import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/misc/eink_device.dart';

void main() {
  bool detect(String manufacturer, String brand, String model) => isEinkDevice(
        manufacturer: manufacturer,
        brand: brand,
        model: model,
      );

  test('墨水屏厂商与海信墨水屏系列能识别', () {
    expect(detect('ONYX', 'Onyx', 'Leaf3'), isTrue);
    expect(detect('Bigme', 'Bigme', 'B751C'), isTrue);
    expect(detect('Hisense', 'Hisense', 'Hisense A9'), isTrue);
    expect(detect('Hisense', 'Hisense', 'A5 Pro CC'), isTrue);
  });

  test('普通手机不受影响', () {
    expect(detect('Hisense', 'Hisense', 'Hisense F50'), isFalse);
    expect(detect('samsung', 'samsung', 'SM-A9000'), isFalse);
    expect(detect('Google', 'google', 'Pixel 8'), isFalse);
    expect(detect('', '', ''), isFalse);
  });

  test('无动画模式只留在本机，不随同步传给其他设备', () {
    expect(isDeviceLocalPreferenceKey('reduce_motion'), isTrue);
  });
}
