import 'dart:io';
import 'package:test_api/src/backend/declarer.dart';
import 'package:test_api/src/backend/suite.dart';
import 'package:test_api/src/backend/suite_platform.dart';
import 'package:test_api/src/backend/runtime.dart';
import 'package:test_api/src/backend/test.dart';
import 'package:test_api/src/backend/group.dart';
import 'package:test_api/src/backend/state.dart';
import '../../frontend_flutter/test/order_recovery_test.dart' as tests;
import 'order_recovery_preview.dart' as previews;

Future<void> main() async {
  final declarer = Declarer();
  declarer.declare(tests.main);
  declarer.declare(previews.main);
  final suite = Suite(declarer.build(), SuitePlatform(Runtime.vm));
  var failures = 0, count = 0;
  Future<void> runGroup(Group group) async {
    for (final entry in group.entries) {
      if (entry is Group) { await runGroup(entry); continue; }
      final test = entry as Test;
      final live = test.load(suite);
      live.onError.listen((error) { print('ERROR: $error'); });
      await live.run();
      count++;
      if (live.state.result != Result.success) failures++;
      print('${live.state.result}: ${test.name}');
      await live.close();
    }
  }
  await runGroup(suite.group);
  print('RESULT: ${count - failures}/$count tests passed');
  exit(failures == 0 ? 0 : 1);
}
