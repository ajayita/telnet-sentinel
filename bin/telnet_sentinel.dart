import 'dart:io';

import 'package:telnet_sentinel/src/cli/cli.dart';

/// Exit code when the reader of stdout goes away (128 + SIGPIPE), as with
/// `telnet_sentinel ... | head -1`.
const int _exitBrokenPipe = 141;

Future<void> main(List<String> arguments) async {
  // Writes to stdout fail asynchronously, via `stdout.done`. Without this
  // handler a closed pipe crashes the tool with a stack trace.
  stdout.done.catchError((Object e) {
    if (_isBrokenPipe(e)) exit(_exitBrokenPipe);
    throw e;
  });

  final code = await runCli(
    arguments,
    out: stdout,
    err: stderr,
    stdoutIsTerminal: stdout.hasTerminal && stdout.supportsAnsiEscapes,
    environment: Platform.environment,
  );
  await stdout.flush();
  await stderr.flush();
  exit(code);
}

bool _isBrokenPipe(Object e) {
  const epipe = 32; // EPIPE on Linux and macOS.
  final osError = switch (e) {
    FileSystemException(:final osError) => osError,
    StdoutException(:final osError) => osError,
    SocketException(:final osError) => osError,
    _ => null,
  };
  return osError?.errorCode == epipe;
}
