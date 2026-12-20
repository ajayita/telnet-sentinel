import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:telnet_sentinel/src/models/telnet_event.dart';

class TelnetTransport {
  /// Most unparsed input held while waiting for a command or subnegotiation
  /// to complete. Beyond this the transport reports a
  /// [TelnetProtocolException].
  static const int maxPendingBytes = 65536;

  final RawSocket _socket;
  final StreamController<TelnetEvent> _controller =
      StreamController<TelnetEvent>.broadcast();
  final List<int> _pendingBytes = [];
  final List<int> _rawBytesExchanged = [];

  /// Bytes accepted by [write] that the socket has not taken yet.
  /// `RawSocket.write` may take only part of a buffer (always so on Windows
  /// while a previous write is in flight); the rest is sent on the next
  /// write event, in order.
  final List<int> _outgoing = [];
  int _outgoingSent = 0; // How much of [_outgoing] the socket has taken.
  bool _closed = false;

  bool _isDecompressing = false;
  ByteConversionSink? _decompressorSink;
  bool _isProcessing = false;

  List<int> get rawBytesExchanged => List.unmodifiable(_rawBytesExchanged);

  void clearRawBytes() {
    _rawBytesExchanged.clear();
  }

  TelnetTransport(this._socket) {
    _socket.listen(_onSocketEvent, onDone: _onDone, onError: _onError);
  }

  Stream<TelnetEvent> get events => _controller.stream;

  void _onSocketEvent(RawSocketEvent event) {
    if (event == RawSocketEvent.read) {
      try {
        int avail = 0;
        try {
          avail = _socket.available();
        } catch (_) {
          // If available() throws/is not supported (e.g. basic mocks), read once fallback
          final bytes = _socket.read();
          if (bytes != null && bytes.isNotEmpty) {
            _rawBytesExchanged.addAll(bytes);
            if (_isDecompressing) {
              _decompressorSink?.add(bytes);
            } else {
              _processBytes(bytes);
            }
          }
          return;
        }

        while (avail > 0) {
          final bytes = _socket.read();
          if (bytes == null || bytes.isEmpty) break;
          _rawBytesExchanged.addAll(bytes);
          if (_isDecompressing) {
            _decompressorSink?.add(bytes);
          } else {
            _processBytes(bytes);
          }
          try {
            avail = _socket.available();
          } catch (_) {
            break;
          }
        }
      } catch (e) {
        _onError(e);
        close();
      }
    } else if (event == RawSocketEvent.write) {
      _flushOutgoing();
    } else if (event == RawSocketEvent.readClosed) {
      _onDone();
    }
  }

  void _flushOutgoing() {
    if (_closed) return;
    try {
      while (_outgoingSent < _outgoing.length) {
        final written = _socket.write(_outgoing, _outgoingSent);
        if (written <= 0) break;
        _outgoingSent += written;
      }
      final pending = _outgoingSent < _outgoing.length;
      if (!pending) {
        _outgoing.clear();
        _outgoingSent = 0;
      }
      // The socket raises a write event when it can take more data.
      _socket.writeEventsEnabled = pending;
    } catch (e) {
      _outgoing.clear();
      _outgoingSent = 0;
      _onError(e);
    }
  }

  void _onDone() {
    if (!_controller.isClosed) {
      _controller.close();
    }
  }

  void _onError(Object error) {
    if (!_controller.isClosed) {
      _controller.addError(error);
    }
  }

  void _processBytes(List<int> bytes, {bool fromDecompressor = false}) {
    _pendingBytes.addAll(bytes);

    if (_isProcessing) {
      return;
    }
    _isProcessing = true;

    try {
      while (_pendingBytes.isNotEmpty) {
        if (_pendingBytes[0] == 255) {
          // IAC
          if (_pendingBytes.length >= 2) {
            int command = _pendingBytes[1];
            // 3-byte commands: WILL, WONT, DO, DONT (251-254)
            if (command >= 251 && command <= 254) {
              if (_pendingBytes.length >= 3) {
                _controller.add(
                  TelnetEvent(
                    TelnetEventType.iac,
                    Uint8List.fromList(_pendingBytes.sublist(0, 3)),
                  ),
                );
                _pendingBytes.removeRange(0, 3);
              } else {
                break; // Wait for more bytes
              }
            } else if (command == 250) {
              // SB (Subnegotiation)
              // Search for SE (IAC SE = 255 240)
              int seIndex = -1;
              for (int j = 2; j < _pendingBytes.length - 1; j++) {
                if (_pendingBytes[j] == 255) {
                  if (_pendingBytes[j + 1] == 240) {
                    seIndex = j + 1;
                    break;
                  } else if (_pendingBytes[j + 1] == 255) {
                    // Escaped IAC inside SB, skip the second IAC
                    j++;
                  }
                }
              }
              if (seIndex != -1) {
                final rawSb = _pendingBytes.sublist(0, seIndex + 1);
                // Unescape IAC (255 255) inside the payload part of the subnegotiation
                final List<int> sbBytesList = [];
                sbBytesList.addAll(rawSb.sublist(0, 3)); // IAC SB <option>
                for (int j = 3; j < rawSb.length - 2; j++) {
                  sbBytesList.add(rawSb[j]);
                  if (rawSb[j] == 255 &&
                      j + 1 < rawSb.length - 2 &&
                      rawSb[j + 1] == 255) {
                    j++; // Skip the second IAC
                  }
                }
                sbBytesList.addAll(rawSb.sublist(rawSb.length - 2)); // IAC SE
                final sbBytes = Uint8List.fromList(sbBytesList);

                _controller.add(TelnetEvent(TelnetEventType.iac, sbBytes));
                _pendingBytes.removeRange(0, seIndex + 1);

                // MCCP2 check: IAC SB 86 IAC SE
                if (sbBytes.length == 5 &&
                    sbBytes[2] == 86 &&
                    !_isDecompressing &&
                    !fromDecompressor) {
                  _startDecompression();
                  if (_pendingBytes.isNotEmpty) {
                    final remaining = List<int>.from(_pendingBytes);
                    _pendingBytes.clear();
                    _decompressorSink?.add(remaining);
                  }
                  continue;
                }
              } else {
                break; // Wait for more bytes
              }
            } else if (command == 255) {
              // Escaped IAC
              _controller.add(
                TelnetEvent(TelnetEventType.data, Uint8List.fromList([255])),
              );
              _pendingBytes.removeRange(0, 2);
            } else {
              // 2-byte command
              _controller.add(
                TelnetEvent(
                  TelnetEventType.iac,
                  Uint8List.fromList(_pendingBytes.sublist(0, 2)),
                ),
              );
              _pendingBytes.removeRange(0, 2);
            }
          } else {
            break; // Wait for more bytes
          }
        } else {
          // Data: find the next IAC or end of buffer
          int iacIndex = _pendingBytes.indexOf(255);
          if (iacIndex == -1) {
            _controller.add(
              TelnetEvent(
                TelnetEventType.data,
                Uint8List.fromList(_pendingBytes),
              ),
            );
            _pendingBytes.clear();
          } else {
            _controller.add(
              TelnetEvent(
                TelnetEventType.data,
                Uint8List.fromList(_pendingBytes.sublist(0, iacIndex)),
              ),
            );
            _pendingBytes.removeRange(0, iacIndex);
          }
        }
      }
    } finally {
      _isProcessing = false;
    }

    // Only bytes that could not be parsed yet (an incomplete command or an
    // unterminated subnegotiation) stay buffered. Cap those, not the size of
    // a read: a large burst of plain data is legitimate.
    if (_pendingBytes.length > maxPendingBytes) {
      throw TelnetProtocolException(
        'Buffer size ceiling exceeded (OOM safeguard)',
      );
    }
  }

  Future<void> close() async {
    _closed = true;
    _outgoing.clear();
    _outgoingSent = 0;
    try {
      _decompressorSink?.close();
    } catch (_) {}
    try {
      _socket.shutdown(SocketDirection.both);
    } catch (_) {
      // Ignored if socket has already been closed/reset by remote peer
    } finally {
      _socket.close();
      _onDone();
    }
  }

  /// Queues [bytes] for sending. Every byte is delivered, in order, even
  /// when the socket accepts only part of a write at a time.
  void write(List<int> bytes) {
    if (_closed) return;
    _rawBytesExchanged.addAll(bytes);
    _outgoing.addAll(bytes);
    _flushOutgoing();
  }

  void _startDecompression() {
    _isDecompressing = true;
    _decompressorSink = zlib.decoder.startChunkedConversion(
      _DecompressionSink((decompressed) {
        _processBytes(decompressed, fromDecompressor: true);
      }),
    );
  }
}

class _DecompressionSink implements Sink<List<int>> {
  final void Function(List<int>) onData;
  _DecompressionSink(this.onData);

  @override
  void add(List<int> chunk) {
    onData(chunk);
  }

  @override
  void close() {}
}

class TelnetProtocolException implements Exception {
  final String message;
  TelnetProtocolException(this.message);
  @override
  String toString() => 'TelnetProtocolException: $message';
}
