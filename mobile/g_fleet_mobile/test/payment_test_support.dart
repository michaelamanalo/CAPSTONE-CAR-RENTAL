import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:g_fleet_mobile/features/bookings/data/receipt_files.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';

Future<Uint8List> receiptPng() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xffeeeeee), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(4, 4);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class MemoryReceiptFiles implements ReceiptFiles {
  MemoryReceiptFiles(this.bytes);
  final Uint8List bytes;
  final files = <String, Uint8List>{};
  int imports = 0;
  Future<void> Function()? beforeImport, beforeRead;
  @override
  Future<ReceiptAttachment> importImage(XFile source) async {
    await beforeImport?.call();
    final name = '${(++imports).toRadixString(16).padLeft(32, '0')}.png';
    files[name] = bytes;
    return ReceiptAttachment(fileName: name, byteLength: bytes.length);
  }

  @override
  Future<Uint8List> read(ReceiptAttachment receipt) async {
    await beforeRead?.call();
    if (!files.containsKey(receipt.fileName)) {
      throw const ReceiptFailure('Saved receipt unavailable.');
    }
    return files[receipt.fileName]!;
  }

  @override
  Future<void> delete(ReceiptAttachment receipt) async {
    files.remove(receipt.fileName);
  }
}

class FixedReceiptPicker implements ReceiptPicker {
  FixedReceiptPicker(this.result);
  XFile? result;
  Future<void> Function()? onPick;
  @override
  Future<XFile?> pick() async {
    await onPick?.call();
    return result;
  }
}
