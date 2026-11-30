import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

typedef ProfilePhoto = ({Uint8List bytes, String mimeType});

const _imageTypes = XTypeGroup(
  label: 'Foto profil',
  extensions: ['jpg', 'jpeg', 'png', 'webp'],
  mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
);

Future<ProfilePhoto?> pickAuthProfilePhoto() async {
  final file = await openFile(acceptedTypeGroups: [_imageTypes]);
  if (file == null) return null;
  if (await file.length() > 2 * 1024 * 1024) {
    throw const FormatException('Ukuran foto maksimal 2 MB.');
  }
  final mime =
      file.mimeType ??
      switch (file.name.split('.').last.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => '',
      };
  if (!_imageTypes.mimeTypes!.contains(mime)) {
    throw const FormatException('Pilih foto JPEG, PNG, atau WebP.');
  }
  return (bytes: await file.readAsBytes(), mimeType: mime);
}
