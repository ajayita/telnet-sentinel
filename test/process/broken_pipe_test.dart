@TestOn('linux || mac-os')
library;

import 'dart:io';

import 'package:test/test.dart';

/// Runs the real CLI as a process whose stdout reader has already gone away,
/// as with `telnet_sentinel ... | head -1` once `head` has exited.
void main() {
  test(
    'writing to a closed pipe exits quietly, without a stack trace',
    () async {
      final dart = Platform.resolvedExecutable;
      // `true` exits at once without reading. The CLI starts two seconds later,
      // so its first write is guaranteed to hit a pipe with no reader (EPIPE).
      final result = await Process.run('bash', [
        '-c',
        '{ sleep 2; "$dart" run bin/telnet_sentinel.dart --help; '
            'echo "cli_exit=\$?" >&2; } | true',
      ]);
      final stderr = result.stderr.toString();

      expect(stderr, isNot(contains('Unhandled exception')));
      expect(stderr, isNot(contains('Broken pipe')));
      // 141 = 128 + SIGPIPE, what a typical Unix tool reports in this case.
      expect(stderr, contains('cli_exit=141'));
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
