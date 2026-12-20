import 'dart:io';
import 'dart:async';
import 'package:test/test.dart';
import 'package:telnet_sentinel/src/models/telnet_event.dart';
import 'package:telnet_sentinel/src/transport/telnet_transport.dart';

/// Writes every byte of [data] to a raw socket. `RawSocket.write` may take
/// only part of the data (on Windows, nothing while an earlier write is
/// still in flight), so retry until all of it has been accepted.
Future<void> _writeAll(RawSocket socket, List<int> data) async {
  var offset = 0;
  while (offset < data.length) {
    offset += socket.write(data, offset);
    if (offset < data.length) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }
}

void main() {
  group('TelnetTransport', () {
    late RawServerSocket server;
    late TelnetTransport transport;
    late RawSocket clientSocket;

    setUp(() async {
      server = await RawServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final transportFuture = RawSocket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
      ).then((s) => TelnetTransport(s));

      clientSocket = await server.first;
      transport = await transportFuture;
    });

    tearDown(() async {
      await transport.close();
      clientSocket.close();
      await server.close();
    });

    test('separates data and IAC sequences', () async {
      final events = <TelnetEvent>[];
      final completer = Completer<void>();

      transport.events.listen((event) {
        events.add(event);
        if (events.length == 2) {
          completer.complete();
        }
      });

      // Send mixed data
      // IAC WILL ECHO (0xFF 0xFB 0x01) + "Hello"
      await _writeAll(clientSocket, [0xFF, 0xFB, 0x01, ...'Hello'.codeUnits]);

      await completer.future.timeout(Duration(seconds: 2));

      expect(events.length, 2);
      expect(events[0].type, TelnetEventType.iac);
      expect(events[0].bytes, [0xFF, 0xFB, 0x01]);
      expect(events[1].type, TelnetEventType.data);
      expect(events[1].bytes, 'Hello'.codeUnits);
    });

    test('handles multiple IAC sequences and split data', () async {
      final events = <TelnetEvent>[];
      final completer = Completer<void>();

      transport.events.listen((event) {
        events.add(event);
        if (events.length == 4) {
          completer.complete();
        }
      });

      // Send: "Hi" + IAC DO ECHO (0xFF 0xFD 0x01) + "!" + IAC WILL SUPPRESS GO AHEAD (0xFF 0xFB 0x03)
      await _writeAll(clientSocket, 'Hi'.codeUnits);
      await _writeAll(clientSocket, [0xFF, 0xFD, 0x01]);
      await _writeAll(clientSocket, '!'.codeUnits);
      await _writeAll(clientSocket, [0xFF, 0xFB, 0x03]);

      await completer.future.timeout(Duration(seconds: 2));

      expect(events.length, 4);
      expect(events[0].type, TelnetEventType.data);
      expect(events[0].bytes, 'Hi'.codeUnits);
      expect(events[1].type, TelnetEventType.iac);
      expect(events[1].bytes, [0xFF, 0xFD, 0x01]);
      expect(events[2].type, TelnetEventType.data);
      expect(events[2].bytes, '!'.codeUnits);
      expect(events[3].type, TelnetEventType.iac);
      expect(events[3].bytes, [0xFF, 0xFB, 0x03]);
    });

    test('handles subnegotiation (SB...SE)', () async {
      final events = <TelnetEvent>[];
      final completer = Completer<void>();

      transport.events.listen((event) {
        events.add(event);
        if (events.length == 3) {
          completer.complete();
        }
      });

      // Send: "Data" + SB 24 ... IAC SE + "More"
      await _writeAll(clientSocket, 'Data'.codeUnits);
      await _writeAll(clientSocket, [0xFF, 0xFA, 0x18, 0x00, 0xFF, 0xF0]);
      await _writeAll(clientSocket, 'More'.codeUnits);

      await completer.future.timeout(Duration(seconds: 2));

      expect(events.length, 3);
      expect(events[0].type, TelnetEventType.data);
      expect(events[0].bytes, 'Data'.codeUnits);
      expect(events[1].type, TelnetEventType.iac);
      expect(events[1].bytes, [0xFF, 0xFA, 0x18, 0x00, 0xFF, 0xF0]);
      expect(events[2].type, TelnetEventType.data);
      expect(events[2].bytes, 'More'.codeUnits);
    });

    test('handles 2-byte commands (e.g., AYT)', () async {
      final events = <TelnetEvent>[];
      final completer = Completer<void>();

      transport.events.listen((event) {
        events.add(event);
        if (events.length == 3) {
          completer.complete();
        }
      });

      // Send: "Pre" + IAC AYT (0xFF 0xF6) + "Post"
      await _writeAll(clientSocket, 'Pre'.codeUnits);
      await _writeAll(clientSocket, [0xFF, 0xF6]);
      await _writeAll(clientSocket, 'Post'.codeUnits);

      await completer.future.timeout(Duration(seconds: 2));

      expect(events.length, 3);
      expect(events[0].type, TelnetEventType.data);
      expect(events[0].bytes, 'Pre'.codeUnits);
      expect(events[1].type, TelnetEventType.iac);
      expect(events[1].bytes, [0xFF, 0xF6]);
      expect(events[2].type, TelnetEventType.data);
      expect(events[2].bytes, 'Post'.codeUnits);
    });

    test('handles escaped IAC inside subnegotiation', () async {
      final events = <TelnetEvent>[];
      final completer = Completer<void>();

      transport.events.listen((event) {
        events.add(event);
        if (events.length == 3) {
          completer.complete();
        }
      });

      // Send: "Data" + SB 24 0x01 0xFF 0xFF 0x02 ... IAC SE + "More"
      // Note: 0xFF 0xFF is an escaped IAC inside SB.
      await _writeAll(clientSocket, 'Data'.codeUnits);
      await _writeAll(clientSocket, [
        0xFF,
        0xFA,
        0x18,
        0x01,
        0xFF,
        0xFF,
        0x02,
        0xFF,
        0xF0,
      ]);
      await _writeAll(clientSocket, 'More'.codeUnits);

      await completer.future.timeout(Duration(seconds: 2));

      expect(events.length, 3);
      expect(events[0].type, TelnetEventType.data);
      expect(events[1].type, TelnetEventType.iac);
      expect(events[1].bytes, [0xFF, 0xFA, 0x18, 0x01, 0xFF, 0x02, 0xFF, 0xF0]);
      expect(events[2].type, TelnetEventType.data);
    });

    test(
      'SB terminates correctly even if data contains 0xFF followed by non-0xF0',
      () async {
        final events = <TelnetEvent>[];
        final completer = Completer<void>();

        transport.events.listen((event) {
          events.add(event);
          if (events.length == 1) {
            completer.complete();
          }
        });

        // Send: SB 24 0xFF 0x01 ... IAC SE
        // The logic should skip 0xFF because it's followed by 0x01, not 0xF0.
        await _writeAll(clientSocket, [
          0xFF,
          0xFA,
          0x18,
          0xFF,
          0x01,
          0xFF,
          0xF0,
        ]);

        await completer.future.timeout(Duration(seconds: 2));

        expect(events.length, 1);
        expect(events[0].type, TelnetEventType.iac);
        expect(events[0].bytes, [0xFF, 0xFA, 0x18, 0xFF, 0x01, 0xFF, 0xF0]);
      },
    );

    test('write delivers every byte even when the socket is busy', () async {
      // More than any OS send buffer holds, so the socket must accept it in
      // several partial writes. Dropping the unsent remainder corrupts the
      // stream; it was silently lost before.
      const total = 16 * 1024 * 1024;
      final payload = List<int>.generate(total, (i) => i % 251);
      var received = 0;
      var mismatch = false;
      final done = Completer<void>();

      clientSocket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final chunk = clientSocket.read();
        if (chunk == null) return;
        for (final b in chunk) {
          final expected = received < total
              ? received % 251
              : [1, 2, 3][received - total];
          if (b != expected) mismatch = true;
          received++;
        }
        if (received >= total + 3 && !done.isCompleted) done.complete();
      });

      transport.write(payload);
      // Small writes straight after a large one must queue behind it, in
      // order (Windows accepts only one outstanding write per socket).
      transport.write([1, 2, 3]);

      await done.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => fail('received only $received of ${total + 3} bytes'),
      );
      expect(received, total + 3);
      expect(mismatch, isFalse);
    });

    test(
      'enforces the 64 KB ceiling on an unterminated subnegotiation',
      () async {
        final completer = Completer<void>();
        Object? streamError;

        transport.events.listen(
          (_) {},
          onError: (err) {
            streamError = err;
            if (!completer.isCompleted) completer.complete();
          },
        );

        // IAC SB <option> followed by >64 KB that never reaches IAC SE. The
        // bytes stay unparsed however the socket splits them into reads.
        final hugeData = [255, 250, 201, ...List<int>.filled(66000, 65)];
        await _writeAll(clientSocket, hugeData);

        await completer.future.timeout(const Duration(seconds: 5));

        expect(streamError, isA<TelnetProtocolException>());
        expect(
          streamError.toString(),
          contains('Buffer size ceiling exceeded'),
        );
      },
    );

    test(
      'passes more than 64 KB of plain data without tripping the ceiling',
      () async {
        const total = 200000;
        var received = 0;
        Object? streamError;
        final done = Completer<void>();

        transport.events.listen(
          (event) {
            if (event.type == TelnetEventType.data) {
              received += event.bytes.length;
            }
            if (received >= total && !done.isCompleted) done.complete();
          },
          onError: (err) {
            streamError = err;
            if (!done.isCompleted) done.complete();
          },
        );

        await _writeAll(clientSocket, List<int>.filled(total, 65));
        await done.future.timeout(const Duration(seconds: 10));

        expect(streamError, isNull);
        expect(received, total);
      },
    );
  });
}
