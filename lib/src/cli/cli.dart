import 'dart:convert';

import 'package:args/args.dart';

import 'package:telnet_sentinel/src/models/audit_report.dart';
import 'package:telnet_sentinel/src/models/audit_result.dart';
import 'package:telnet_sentinel/src/models/telnet_event.dart';
import 'package:telnet_sentinel/src/telnet_auditor.dart';
import 'package:telnet_sentinel/src/version.dart';

/// Exit code: the audit ran and no probe failed (warnings are allowed).
const int exitOk = 0;

/// Exit code: the audit ran and at least one probe failed, or the target
/// was unreachable.
const int exitAuditFailed = 1;

/// Exit code: the command line was invalid (BSD `EX_USAGE`).
const int exitUsage = 64;

/// Exit code: an unexpected internal error (BSD `EX_SOFTWARE`).
const int exitInternalError = 70;

const int _defaultPort = 23;

ArgParser buildParser() {
  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Print this usage information.',
    )
    ..addOption(
      'port',
      abbr: 'p',
      help:
          'The port to connect to (default: $_defaultPort). '
          'May also be given as the second positional argument.',
    )
    ..addFlag(
      'verbose',
      abbr: 'v',
      negatable: false,
      help: 'Show additional command output.',
    )
    ..addFlag(
      'json',
      abbr: 'j',
      negatable: false,
      help: 'Output the report (and any error) as JSON.',
    )
    ..addFlag(
      'sniffer',
      abbr: 's',
      negatable: false,
      help: 'Visualize Telnet traffic in real-time.',
    )
    ..addFlag(
      'color',
      help:
          'Colour the output. Defaults to on for a terminal, off when '
          'piped or when NO_COLOR is set.',
    )
    ..addFlag('version', negatable: false, help: 'Print the tool version.');
}

/// Decides whether to emit ANSI colour codes.
///
/// An explicit `--color`/`--no-color` wins. Otherwise colour is used only
/// for a terminal, and never when the `NO_COLOR` environment variable is set
/// to a non-empty value (https://no-color.org).
bool shouldUseColor({
  required bool? flag,
  required bool stdoutIsTerminal,
  required Map<String, String> environment,
}) {
  if (flag != null) return flag;
  final noColor = environment['NO_COLOR'];
  if (noColor != null && noColor.isNotEmpty) return false;
  return stdoutIsTerminal;
}

class _UsageError implements Exception {
  final String message;
  _UsageError(this.message);
}

/// Runs the command-line tool and returns its exit code.
///
/// Output is written to [out] and diagnostics to [err], so the CLI can be
/// tested without spawning a process.
Future<int> runCli(
  List<String> arguments, {
  required StringSink out,
  required StringSink err,
  required bool stdoutIsTerminal,
  required Map<String, String> environment,
}) async {
  final parser = buildParser();
  // A best guess from the raw arguments, so that even a parse error can be
  // reported as JSON. Replaced by the parser's answer once parsing succeeds.
  var jsonRequested = arguments.any(_requestsJson);

  void usageText(StringSink sink) {
    sink.writeln('Usage: telnet_sentinel [flags] <host> [port]');
    sink.writeln(parser.usage);
  }

  int fail(String type, String message, int code) {
    if (jsonRequested) {
      out.writeln(
        jsonEncode({
          'error': {'type': type, 'message': message},
        }),
      );
    } else {
      err.writeln('Error: $message');
      if (code == exitUsage) {
        err.writeln('');
        usageText(err);
      }
    }
    return code;
  }

  try {
    final ArgResults results;
    try {
      results = parser.parse(arguments);
    } on FormatException catch (e) {
      throw _UsageError(e.message);
    }
    jsonRequested = results.flag('json');

    if (results.flag('help')) {
      usageText(out);
      return exitOk;
    }
    if (results.flag('version')) {
      out.writeln('telnet_sentinel version: $packageVersion');
      return exitOk;
    }

    final verbose = results.flag('verbose');
    final outputJson = results.flag('json');
    final sniffer = results.flag('sniffer');
    final color = shouldUseColor(
      flag: results.wasParsed('color') ? results.flag('color') : null,
      stdoutIsTerminal: stdoutIsTerminal,
      environment: environment,
    );

    final (host, port) = _resolveTarget(results);

    if (!outputJson) {
      out.writeln('Starting audit for $host:$port...');
    }

    final auditor = TelnetAuditor(host: host, port: port);
    final report = await auditor.runSuite(
      onLog: verbose && !outputJson
          ? (msg) => out.writeln('[VERBOSE] $msg')
          : null,
      onSnifferEvent: sniffer && !outputJson
          ? (event) => _printSnifferEvent(out, event, color)
          : null,
    );

    if (outputJson) {
      out.writeln(jsonEncode(report.toJson()));
    } else {
      _printReport(out, report, color);
    }

    return report.hasFailures ? exitAuditFailed : exitOk;
  } on _UsageError catch (e) {
    return fail('usage', e.message, exitUsage);
  } catch (e) {
    return fail(
      'internal',
      'An unexpected error occurred: $e',
      exitInternalError,
    );
  }
}

/// Whether a raw argument asks for JSON: `--json`, or a group of short
/// flags such as `-j` or `-vj`. Only used when parsing fails.
bool _requestsJson(String arg) =>
    arg == '--json' || RegExp(r'^-[a-zA-Z]*j[a-zA-Z]*$').hasMatch(arg);

/// Works out host and port from `<host> [port]` and `--port`.
(String, int) _resolveTarget(ArgResults results) {
  final rest = results.rest;
  if (rest.isEmpty) {
    throw _UsageError('No target host provided.');
  }
  if (rest.length > 2) {
    throw _UsageError('Unexpected argument "${rest[2]}".');
  }

  final host = rest[0];
  final positionalPort = rest.length == 2 ? _parsePort(rest[1]) : null;
  final optionPort = results.wasParsed('port')
      ? _parsePort(results.option('port')!)
      : null;

  if (positionalPort != null &&
      optionPort != null &&
      positionalPort != optionPort) {
    throw _UsageError(
      'Conflicting ports: $positionalPort (positional) and '
      '$optionPort (--port).',
    );
  }

  return (host, positionalPort ?? optionPort ?? _defaultPort);
}

int _parsePort(String value) {
  final port = int.tryParse(value);
  if (port == null || port < 1 || port > 65535) {
    throw _UsageError(
      'Invalid port "$value": must be a whole number from 1 to 65535.',
    );
  }
  return port;
}

String _paint(String text, String ansiCode, bool color) =>
    color ? '\x1B[${ansiCode}m$text\x1B[0m' : text;

void _printSnifferEvent(StringSink out, TelnetEvent event, bool color) {
  if (event.type == TelnetEventType.iac) {
    final description = TelnetAuditor.describeIac(event.bytes);
    out.writeln(_paint('[IAC] $description', '36', color)); // cyan
  } else {
    final data = utf8.decode(event.bytes, allowMalformed: true);
    final escaped = data.replaceAll('\r', '\\r').replaceAll('\n', '\\n');
    out.writeln(_paint('[DATA] $escaped', '32', color)); // green
  }
}

void _printReport(StringSink out, AuditReport report, bool color) {
  out.writeln('\n--- Audit Report ---');
  out.writeln('Target:    ${report.target}');
  out.writeln('Timestamp: ${report.timestamp}');
  out.writeln('--------------------\n');

  for (final result in report.results) {
    final label = _statusLabel(result.status, color);
    final latency = '${result.latency.inMilliseconds}ms';
    out.writeln('$label [${result.probeName}] ($latency) ${result.message}');
    final raw = result.rawBytesExchanged;
    if (result.status == AuditStatus.fail && raw != null && raw.isNotEmpty) {
      out.writeln('      Raw Bytes Exchanged: $raw');
    }
  }
  out.writeln('');

  int count(AuditStatus s) => report.results.where((r) => r.status == s).length;
  final passed = count(AuditStatus.pass);
  final warnings = count(AuditStatus.warning);
  final failed = count(AuditStatus.fail);
  out.writeln(
    '${report.results.length} probes: $passed passed, '
    '$warnings ${warnings == 1 ? 'warning' : 'warnings'}, $failed failed.',
  );
  out.writeln(
    report.hasFailures
        ? 'Audit COMPLETED with FAILURES.'
        : 'Audit COMPLETED successfully.',
  );
}

String _statusLabel(AuditStatus status, bool color) {
  switch (status) {
    case AuditStatus.pass:
      return _paint('[PASS]', '32', color); // green
    case AuditStatus.fail:
      return _paint('[FAIL]', '31', color); // red
    case AuditStatus.warning:
      return _paint('[WARN]', '33', color); // yellow
  }
}
