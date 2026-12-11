import 'package:flutter_test/flutter_test.dart';
import 'package:medyaatlas/services/phone_library_ids.dart';

void main() {
  test('iPhone album and folder source ids roundtrip', () {
    expect(phoneAlbumIdFromSourceId(phoneAlbumSourceId('album-1')), 'album-1');
    expect(
      phonePhotoFolderIdFromSourceId(phonePhotoFolderSourceId('folder-1')),
      'folder-1',
    );
    expect(isPhoneAlbumSourceId(phoneAlbumSourceId('album-1')), isTrue);
    expect(isPhoneAlbumSourceId(phonePhotoFolderSourceId('folder-1')), isTrue);
    expect(isPhoneAlbumSourceId('gallery'), isFalse);
    expect(phoneAlbumIdFromSourceId('ios_album_'), isNull);
    expect(phonePhotoFolderIdFromSourceId('ios_photos_folder_'), isNull);
  });
}
