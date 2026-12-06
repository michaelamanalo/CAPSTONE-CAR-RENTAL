import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/local_booking.dart';

class ReceiptFailure implements Exception {
  const ReceiptFailure(this.message);
  final String message;
}

class ReceiptPolicy {
  const ReceiptPolicy({
    this.maxBytes = 5 * 1024 * 1024,
    this.maxPixels = 16000000,
  });
  final int maxBytes;
  final int maxPixels;
}

/// Checks content as well as filename; it does not verify a payment.
class ReceiptValidator {
  const ReceiptValidator(this.policy);
  final ReceiptPolicy policy;
  static ({int width, int height}) decodeSize(int width, int height) {
    final scale = min(1.0, 512 / max(width, height));
    return (
      width: max(1, (width * scale).round()),
      height: max(1, (height * scale).round()),
    );
  }

  Future<String> validate(String name, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > policy.maxBytes) {
      throw const ReceiptFailure(
        'Choose a non-empty receipt image no larger than 5 MiB.',
      );
    }
    final lower = name.toLowerCase();
    final png =
        lower.endsWith('.png') &&
        bytes.length >= 8 &&
        List.generate(8, (i) => bytes[i]).join(',') ==
            '137,80,78,71,13,10,26,10';
    final jpeg =
        (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) &&
        bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255;
    if (!png && !jpeg) {
      throw const ReceiptFailure('Choose a JPEG or PNG receipt image.');
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width * descriptor.height > policy.maxPixels) {
        throw const ReceiptFailure(
          'Receipt image dimensions are too large. Choose a smaller image.',
        );
      }
      final size = decodeSize(descriptor.width, descriptor.height);
      codec = await descriptor.instantiateCodec(
        targetWidth: size.width,
        targetHeight: size.height,
      );
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } on ReceiptFailure {
      rethrow;
    } catch (_) {
      throw const ReceiptFailure(
        'This image cannot be opened. Choose a valid JPEG or PNG.',
      );
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
    return png ? 'png' : 'jpg';
  }
}

abstract interface class ReceiptFiles {
  Future<ReceiptAttachment> importImage(XFile source);
  Future<Uint8List> read(ReceiptAttachment receipt);
  Future<void> delete(ReceiptAttachment receipt);
}

/// Private app-support copies; picker cache paths are never persisted.
class PrivateReceiptFiles implements ReceiptFiles {
  PrivateReceiptFiles({
    Future<Directory> Function()? directory,
    this.policy = const ReceiptPolicy(),
  }) : directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() directory;
  final ReceiptPolicy policy;
  static bool validName(String value) =>
      RegExp(r'^[a-f0-9]{32}\.(png|jpg)$').hasMatch(value);
  Future<File> _file(String name) async {
    if (!validName(name)) {
      throw const ReceiptFailure(
        'Saved receipt is unavailable. Please select it again.',
      );
    }
    final root = await directory();
    final folder = Directory('${root.path}/payment_receipts');
    await folder.create(recursive: true);
    return File('${folder.path}/$name');
  }

  Future<Uint8List> _bounded(Stream<List<int>> stream) async {
    final result = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (result.length + chunk.length > policy.maxBytes) {
        throw const ReceiptFailure(
          'Choose a receipt image no larger than 5 MiB.',
        );
      }
      result.add(chunk);
    }
    return result.takeBytes();
  }

  @override
  Future<ReceiptAttachment> importImage(XFile source) async {
    File? target;
    try {
      if (await source.length() > policy.maxBytes) {
        throw const ReceiptFailure(
          'Choose a receipt image no larger than 5 MiB.',
        );
      }
      final bytes = await _bounded(source.openRead());
      final extension = await ReceiptValidator(policy)
          .validate(source.name, bytes);
      final random = Random.secure();
      final token = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      target = await _file('$token.$extension');
      await target.writeAsBytes(bytes, flush: true);
      return ReceiptAttachment(
        fileName: '$token.$extension',
        byteLength: bytes.length,
      );
    } on ReceiptFailure {
      rethrow;
    } catch (_) {
      if (target != null) {
        try {
          await target.delete();
        } catch (_) {}
      }
      throw const ReceiptFailure(
        'Receipt could not be saved privately. Please retry.',
      );
    }
  }

  @override
  Future<Uint8List> read(ReceiptAttachment receipt) async {
    try {
      final file = await _file(receipt.fileName);
      final bytes = await _bounded(file.openRead());
      if (bytes.length != receipt.byteLength) {
        throw const ReceiptFailure('Saved receipt changed. Select it again.');
      }
      await ReceiptValidator(policy).validate(receipt.fileName, bytes);
      return bytes;
    } on ReceiptFailure {
      rethrow;
    } catch (_) {
      throw const ReceiptFailure(
        'Saved receipt is unavailable. Please select it again.',
      );
    }
  }

  @override
  Future<void> delete(ReceiptAttachment receipt) async {
    try {
      final file = await _file(receipt.fileName);
      if (await file.exists()) await file.delete();
    } catch (_) {
      /* Best effort cleanup; never log private file information. */
    }
  }
}

abstract interface class ReceiptPicker {
  Future<XFile?> pick();
}

class GalleryReceiptPicker implements ReceiptPicker {
  @override
  Future<XFile?> pick() => ImagePicker().pickImage(
    source: ImageSource.gallery,
    requestFullMetadata: false,
  );
}
