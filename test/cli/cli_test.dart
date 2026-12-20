import 'dart:convert';
import 'dart:io';

import 'package:telnet_sentinel/src/cli/cli.dart';
import 'package:telnet_sentinel/src/version.dart';
import 'package:test/test.dart';

import '../fake_servers/probe_scenario_servers.dart';

class _Run {
  final int exitCode;
  final String out;
  final String err;
  _Run(this.exitCode, this.out, this.err);
  Map<String, dynamic> get json => jsonDecode(out) as Map<String, dynamic>;
}

Future<_Run> _cli(
  List<String> args, {
  Map<String, String> env = const {},
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runCli(
    args,
    out: out,
    err: err,
    stdoutIsTerminal: false,
    environment: env,
  );
  return _Run(code, out.toString(), err.toString());
}

/// Returns a loopback port with nothing listening on it.
Future<int> _closedPort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

void main() {
  group('argument handling', () {
    test('--version prints the package version', () async {
      final r = await _cli(['--version']);
      expect(r.exitCode, 0);
      expect(r.out, contains(packageVersion));
    });

    test('--help prints usage and exits 0', () async {
      final r = await _cli(['--help']);
      expect(r.exitCode, 0);
      expect(r.out, contains('Usage: telnet_sentinel'));
    });

    test('missing host is a usage error on stderr', () async {
      final r = await _cli([]);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('No target host'));
      expect(r.out, isEmpty);
    });

    test('missing host with --json emits a JSON error', () async {
      final r = await _cli(['--json']);
      expect(r.exitCode, exitUsage);
      expect(r.json['error']['type'], 'usage');
      expect(r.json['error']['message'], contains('No target host'));
    });

    test('grouped short flags containing -j still emit JSON errors', () async {
      final r = await _cli(['-vj']);
      expect(r.exitCode, exitUsage);
      expect(r.json['error']['type'], 'usage');
      expect(r.err, isEmpty);
    });

    test('a parse error with grouped -j flags is reported as JSON', () async {
      final r = await _cli(['-jv', '--bogus']);
      expect(r.exitCode, exitUsage);
      expect(r.json['error']['type'], 'usage');
    });

    test('non-numeric port is rejected', () async {
      final r = await _cli(['example.com', '-p', 'abc']);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('Invalid port "abc"'));
    });

    test('out-of-range positional port is rejected', () async {
      final r = await _cli(['example.com', '70000']);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('Invalid port "70000"'));
    });

    test('conflicting positional and --port values are rejected', () async {
      final r = await _cli(['example.com', '23', '--port', '2323']);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('Conflicting ports'));
    });

    test('extra positional arguments are rejected', () async {
      final r = await _cli(['example.com', '23', 'extra']);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('Unexpected argument'));
    });

    test('unknown flag is a usage error', () async {
      final r = await _cli(['--bogus', 'example.com']);
      expect(r.exitCode, exitUsage);
      expect(r.err, contains('Usage: telnet_sentinel'));
    });
  });

  group('audit runs', () {
    late CompliantProbeScenarioServer server;

    setUp(() async {
      server = CompliantProbeScenarioServer();
      await server.bind();
    });

    tearDown(() => server.close());

    test('positional port is used for the audit', () async {
      final r = await _cli(['127.0.0.1', '${server.port}', '--json']);
      expect(r.json['target'], '127.0.0.1:${server.port}');
    });

    test('MCCP2 refusal is a warning, so the audit passes', () async {
      final r = await _cli(['127.0.0.1', '-p', '${server.port}', '--json']);
      final results = (r.json['results'] as List).cast<Map>();
      final mccp = results.firstWhere((m) => m['probeName'] == 'MCCP2 Probe');
      expect(mccp['status'], 'warning');
      expect(results.where((m) => m['status'] == 'fail'), isEmpty);
      expect(r.exitCode, exitOk);
    });

    test('text output has no colour codes when not a terminal', () async {
      final r = await _cli(['127.0.0.1', '-p', '${server.port}']);
      expect(r.out, contains('[WARN] [MCCP2 Probe]'));
      expect(r.out, isNot(contains('\x1B[')));
      expect(r.out, contains('passed, 1 warning, 0 failed'));
    });
  });

  test('unreachable host fails with exit 1 and JSON report', () async {
    final port = await _closedPort();
    final r = await _cli(['127.0.0.1', '-p', '$port', '--json']);
    expect(r.exitCode, exitAuditFailed);
    expect(r.json['results'][0]['status'], 'fail');
  });

  group('colour', () {
    test('NO_COLOR disables colour even on a terminal', () {
      expect(
        shouldUseColor(
          flag: null,
          stdoutIsTerminal: true,
          environment: {'NO_COLOR': '1'},
        ),
        isFalse,
      );
    });

    test('terminal output is coloured by default', () {
      expect(
        shouldUseColor(flag: null, stdoutIsTerminal: true, environment: {}),
        isTrue,
      );
    });

    test('--color forces colour when piped', () {
      expect(
        shouldUseColor(flag: true, stdoutIsTerminal: false, environment: {}),
        isTrue,
      );
    });

    test('--no-color wins on a terminal', () {
      expect(
        shouldUseColor(flag: false, stdoutIsTerminal: true, environment: {}),
        isFalse,
      );
    });
  });
}
