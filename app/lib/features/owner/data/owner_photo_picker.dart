import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef OwnerPhoto = ({Uint8List bytes, String contentType});

final ownerPhotoPickerProvider = Provider((ref) => OwnerPhotoPicker());

class OwnerPhotoPicker {
  OwnerPhotoPicker({Future<XFile?> Function()? selectFile})
    : _selectFile = selectFile ?? _openImage;

  static const _maxBytes = 2 * 1024 * 1024;
  static const _maxSide = 4096;
  final Future<XFile?> Function() _selectFile;

  static Future<XFile?> _openImage() => openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Foto',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
      ),
    ],
  );

  Future<OwnerPhoto?> pick() async {
    final file = await _selectFile();
    if (file == null) return null;
    if (await file.length() > _maxBytes) {
      throw const FormatException('Ukuran foto maksimal 2 MB.');
    }

    final bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      throw const FormatException('Ukuran foto maksimal 2 MB.');
    }
    final contentType = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'image/jpeg',
      [137, 80, 78, 71, 13, 10, 26, 10, ...] => 'image/png',
      [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => 'image/webp',
      _ => throw const FormatException('Pilih foto JPEG, PNG, atau WebP.'),
    };

    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width > _maxSide || descriptor.height > _maxSide) {
          throw const FormatException('Dimensi foto maksimal 4096 × 4096.');
        }
        final codec = await descriptor.instantiateCodec(
          targetWidth: 1,
          targetHeight: 1,
        );
        try {
          if (codec.frameCount != 1) {
            throw const FormatException('Pilih foto tanpa animasi.');
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    return (bytes: bytes, contentType: contentType);
  }
}
