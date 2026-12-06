// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Schlanke Anbindung an libusb-1.0 über dart:ffi – nur das, was der Flasher braucht.
// Linux: libusb-1.0.so.0 (Paket libusb-1.0-0). macOS: libusb-1.0.0.dylib (brew install libusb oder neben der App).
// Windows: libusb-1.0.dll neben der App, das Funkgerät braucht den WinUSB-Treiber (Zadig).

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _InitC = Int32 Function(Pointer<Pointer<Void>>);
typedef _InitD = int Function(Pointer<Pointer<Void>>);
typedef _ExitC = Void Function(Pointer<Void>);
typedef _ExitD = void Function(Pointer<Void>);
typedef _OpenVidPidC = Pointer<Void> Function(Pointer<Void>, Uint16, Uint16);
typedef _OpenVidPidD = Pointer<Void> Function(Pointer<Void>, int, int);
typedef _CloseC = Void Function(Pointer<Void>);
typedef _CloseD = void Function(Pointer<Void>);
typedef _IntHC = Int32 Function(Pointer<Void>, Int32);
typedef _IntHD = int Function(Pointer<Void>, int);
typedef _BulkC = Int32 Function(Pointer<Void>, Uint8, Pointer<Uint8>, Int32, Pointer<Int32>, Uint32);
typedef _BulkD = int Function(Pointer<Void>, int, Pointer<Uint8>, int, Pointer<Int32>, int);
typedef _ErrNameC = Pointer<Utf8> Function(Int32);
typedef _ErrNameD = Pointer<Utf8> Function(int);

const int libusbErrorTimeout = -7;
const int libusbErrorNotSupported = -12;

class UsbException implements Exception {
  final String message;
  UsbException(this.message);
  @override
  String toString() => message;
}

class LibUsb {
  final DynamicLibrary _lib;
  late final _InitD _init = _lib.lookupFunction<_InitC, _InitD>('libusb_init');
  late final _ExitD _exit = _lib.lookupFunction<_ExitC, _ExitD>('libusb_exit');
  late final _OpenVidPidD _open =
      _lib.lookupFunction<_OpenVidPidC, _OpenVidPidD>('libusb_open_device_with_vid_pid');
  late final _CloseD _close = _lib.lookupFunction<_CloseC, _CloseD>('libusb_close');
  late final _IntHD _kernelActive = _lib.lookupFunction<_IntHC, _IntHD>('libusb_kernel_driver_active');
  late final _IntHD _detach = _lib.lookupFunction<_IntHC, _IntHD>('libusb_detach_kernel_driver');
  late final _IntHD _setConfig = _lib.lookupFunction<_IntHC, _IntHD>('libusb_set_configuration');
  late final _IntHD _claim = _lib.lookupFunction<_IntHC, _IntHD>('libusb_claim_interface');
  late final _IntHD _release = _lib.lookupFunction<_IntHC, _IntHD>('libusb_release_interface');
  late final _BulkD _bulk = _lib.lookupFunction<_BulkC, _BulkD>('libusb_bulk_transfer');
  late final _ErrNameD _errName = _lib.lookupFunction<_ErrNameC, _ErrNameD>('libusb_error_name');

  LibUsb._(this._lib);

  /// Lädt libusb; [path] erzwingt eine bestimmte Datei.
  factory LibUsb.open([String? path]) {
    final names = path != null
        ? [path]
        : Platform.isWindows
            ? ['${File(Platform.resolvedExecutable).parent.path}\\libusb-1.0.dll', 'libusb-1.0.dll']
            : Platform.isMacOS
                ? [
                    // in der App gebündelt (Contents/Frameworks), sonst Homebrew
                    '${File(Platform.resolvedExecutable).parent.parent.path}/Frameworks/libusb-1.0.0.dylib',
                    'libusb-1.0.0.dylib',
                    '/opt/homebrew/lib/libusb-1.0.0.dylib',
                    '/usr/local/lib/libusb-1.0.0.dylib',
                  ]
                : ['libusb-1.0.so.0', 'libusb-1.0.so'];
    final errors = <String>[];
    for (final n in names) {
      try {
        return LibUsb._(DynamicLibrary.open(n));
      } catch (e) {
        errors.add('$n: $e');
      }
    }
    throw UsbException('libusb nicht gefunden (${errors.join('; ')}). '
        '${Platform.isLinux ? 'Paket libusb-1.0-0 installieren.' : Platform.isMacOS ? 'brew install libusb' : 'libusb-1.0.dll neben die App legen.'}');
  }

  String errorName(int code) => _errName(code).toDartString();
}

/// Ein geöffnetes USB-Gerät mit beanspruchtem Interface 0.
class UsbDevice {
  final LibUsb _u;
  final Pointer<Void> _ctx;
  final Pointer<Void> _h;
  final Pointer<Uint8> _buf = calloc<Uint8>(4096);
  final Pointer<Int32> _done = calloc<Int32>();
  bool _closed = false;

  UsbDevice._(this._u, this._ctx, this._h);

  /// Öffnet das erste Gerät mit [vid]/[pid] oder liefert null, wenn keins da ist.
  static UsbDevice? open(LibUsb u, int vid, int pid, {int configuration = 1, int interface = 0}) {
    final pctx = calloc<Pointer<Void>>();
    try {
      final rc = u._init(pctx);
      if (rc != 0) throw UsbException('libusb_init: ${u.errorName(rc)}');
      final ctx = pctx.value;
      final h = u._open(ctx, vid, pid);
      if (h == nullptr) {
        u._exit(ctx);
        return null;
      }
      final k = u._kernelActive(h, interface);
      if (k == 1) u._detach(h, interface);
      var r = u._setConfig(h, configuration);
      if (r != 0 && r != libusbErrorNotSupported) {
        // Manche Systeme verbieten das Setzen, wenn die Konfiguration schon aktiv ist – nicht schlimm.
      }
      r = u._claim(h, interface);
      if (r != 0) {
        u._close(h);
        u._exit(ctx);
        throw UsbException('Interface nicht verfügbar: ${u.errorName(r)}'
            '${Platform.isLinux ? ' (udev-Regel fehlt? siehe docs/linux-udev.md)' : ''}');
      }
      return UsbDevice._(u, ctx, h);
    } finally {
      calloc.free(pctx);
    }
  }

  void write(int ep, List<int> data, {int timeoutMs = 2000}) {
    if (data.length > 4096) throw ArgumentError('zu lang');
    _buf.asTypedList(data.length).setAll(0, data);
    final r = _u._bulk(_h, ep, _buf, data.length, _done, timeoutMs);
    if (r != 0) throw UsbException('USB schreiben: ${_u.errorName(r)}');
  }

  /// Liest bis zu [max] Byte; bei Zeitüberschreitung eine leere Liste.
  Uint8List read(int ep, {int max = 1024, int timeoutMs = 1000}) {
    _done.value = 0;
    final r = _u._bulk(_h, ep, _buf, max, _done, timeoutMs);
    // Auch bei Zeitüberschreitung kann schon etwas angekommen sein: nicht wegwerfen
    if (r == libusbErrorTimeout) return Uint8List.fromList(_buf.asTypedList(_done.value));
    if (r != 0) throw UsbException('USB lesen: ${_u.errorName(r)}');
    return Uint8List.fromList(_buf.asTypedList(_done.value));
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _u._release(_h, 0);
    _u._close(_h);
    _u._exit(_ctx);
    calloc.free(_buf);
    calloc.free(_done);
  }
}
