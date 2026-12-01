import 'dart:typed_data';

const Object _sentinel = Object();

class ProfileState {
  const ProfileState({
    this.profilePhotoBytes,
    this.isUploadingPhoto = false,
    this.isPickingPhoto = false,
    this.pendingPhotoBytes,
    this.pendingPhotoMimeType,
    this.usingGoogleDefaultPhoto = false,
  });

  final Uint8List? profilePhotoBytes;
  final bool isUploadingPhoto;
  final bool isPickingPhoto;
  final Uint8List? pendingPhotoBytes;
  final String? pendingPhotoMimeType;
  final bool usingGoogleDefaultPhoto;

  ProfileState copyWith({
    Object? profilePhotoBytes = _sentinel,
    bool? isUploadingPhoto,
    bool? isPickingPhoto,
    Object? pendingPhotoBytes = _sentinel,
    Object? pendingPhotoMimeType = _sentinel,
    bool? usingGoogleDefaultPhoto,
  }) {
    return ProfileState(
      profilePhotoBytes: identical(profilePhotoBytes, _sentinel)
          ? this.profilePhotoBytes
          : profilePhotoBytes as Uint8List?,

      isPickingPhoto: isPickingPhoto ?? this.isPickingPhoto,
      isUploadingPhoto: isUploadingPhoto ?? this.isUploadingPhoto,

      pendingPhotoBytes: identical(pendingPhotoBytes, _sentinel)
          ? this.pendingPhotoBytes
          : pendingPhotoBytes as Uint8List?,

      pendingPhotoMimeType: identical(pendingPhotoMimeType, _sentinel)
          ? this.pendingPhotoMimeType
          : pendingPhotoMimeType as String?,

      usingGoogleDefaultPhoto:
          usingGoogleDefaultPhoto ?? this.usingGoogleDefaultPhoto,
    );
  }
}
