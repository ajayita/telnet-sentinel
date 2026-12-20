// Audits a Telnet server you control and prints one line per probe.
//
// Usage: dart run example/telnet_sentinel_example.dart <host> [port]
import 'dart:io';

import 'package:telnet_sentinel/telnet_sentinel.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Usage: telnet_sentinel_example <host> [port]');
    exit(64);
  }
  final host = args[0];
  final port = args.length > 1 ? int.parse(args[1]) : 23;

  final auditor = TelnetAuditor(host: host, port: port);
  final report = await auditor.runSuite();

  for (final result in report.results) {
    print(
      '${result.status.name.padRight(7)} ${result.probeName}: '
      '${result.message}',
    );
  }
  exit(report.hasFailures ? 1 : 0);
}
