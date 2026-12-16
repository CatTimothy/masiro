import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/model/failure.dart';

void main() {
  test('Future.timeout 的 TimeoutException 归类为 timeout', () {
    final failure = toFailure(TimeoutException('chapter request timeout'));
    expect(failure.type, FailureType.timeout);
  });
}
