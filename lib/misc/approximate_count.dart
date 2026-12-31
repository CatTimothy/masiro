import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// 大概的数量：中文用「万 / 亿」，其它语言用 K / M；不到一万（或一千）时
/// 显示完整数字。
String approximateCount(int value, Locale locale) {
  if (locale.languageCode != 'zh') {
    return value < 1000
        ? '$value'
        : NumberFormat.compact(locale: 'en').format(value);
  }
  final traditional = locale.scriptCode == 'Hant' ||
      const {'TW', 'HK', 'MO'}.contains(locale.countryCode);
  final (unit, suffix) = switch (value) {
    >= 100000000 => (100000000, traditional ? '億' : '亿'),
    >= 10000 => (10000, traditional ? '萬' : '万'),
    _ => (1, ''),
  };
  if (unit == 1) {
    return NumberFormat.decimalPattern().format(value);
  }
  // 舍去而不是进位，不夸大数字；满 100 个单位就不留小数。
  final scaled = value / unit;
  if (scaled >= 100) {
    return '${scaled.floor()}$suffix';
  }
  final tenths = (scaled * 10).floor();
  return tenths % 10 == 0
      ? '${tenths ~/ 10}$suffix'
      : '${tenths / 10}$suffix';
}
