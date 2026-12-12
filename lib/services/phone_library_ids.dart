/// iPhone albüm / Fotoğraflar klasörü kaynak kimlikleri.
String phoneAlbumSourceId(String albumId) => 'ios_album_$albumId';

String phonePhotoFolderSourceId(String folderId) =>
    'ios_photos_folder_$folderId';

String? phoneAlbumIdFromSourceId(String sourceId) {
  const prefix = 'ios_album_';
  if (!sourceId.startsWith(prefix)) return null;
  final id = sourceId.substring(prefix.length);
  return id.isEmpty ? null : id;
}

String? phonePhotoFolderIdFromSourceId(String sourceId) {
  const prefix = 'ios_photos_folder_';
  if (!sourceId.startsWith(prefix)) return null;
  final id = sourceId.substring(prefix.length);
  return id.isEmpty ? null : id;
}

bool isPhoneAlbumSourceId(String sourceId) =>
    phoneAlbumIdFromSourceId(sourceId) != null ||
    phonePhotoFolderIdFromSourceId(sourceId) != null;
