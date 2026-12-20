import 'dart:io';

import 'package:telnet_sentinel/src/cli/cli.dart';

Future<void> main(List<String> arguments) async {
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
