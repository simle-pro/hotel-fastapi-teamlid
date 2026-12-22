import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Откуда взять фото.
enum PhotoSource { gallery, camera }

/// Выбор фото на телефоне. Фото сразу уменьшается и сжимается в JPEG (image_picker делает это
/// сам), поэтому на сервер уходит лёгкий файл. В тестах подменяется через [PhotoPicker.instance].
class PhotoPicker {
  const PhotoPicker();

  static PhotoPicker instance = const PhotoPicker();

  static final _picker = ImagePicker();

  /// Одно фото: аватар (квадрат до [maxSide] px) или замена фото отеля.
  Future<Uint8List?> pickOne({PhotoSource source = PhotoSource.gallery, double maxSide = 1600}) async {
    final file = await _picker.pickImage(
      source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: maxSide,
      maxHeight: maxSide,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  }

  /// Несколько фото из галереи (не больше [limit]).
  Future<List<Uint8List>> pickMany({required int limit}) async {
    if (limit <= 0) return const [];
    final files = await _picker.pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
      limit: limit < 2 ? null : limit,
      requestFullMetadata: false,
    );
    return [for (final f in files.take(limit)) await f.readAsBytes()];
  }
}
