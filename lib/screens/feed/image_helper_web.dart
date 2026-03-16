// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

class ImageHelper {
  Future<PickedImage?> pickImage({bool camera = false}) async {
    final input = html.FileUploadInputElement();
    input.setAttribute('accept', 'image/*');
    if (camera) input.setAttribute('capture', 'environment');
    input.click();

    await input.onChange.first;
    if (input.files == null || input.files!.isEmpty) return null;

    final file = input.files![0];
    final reader = html.FileReader();
    reader.readAsArrayBuffer(file);
    await reader.onLoad.first;

    final bytes = Uint8List.fromList(reader.result as List<int>);
    final mime = file.type.isNotEmpty ? file.type : 'image/jpeg';
    return PickedImage(bytes: bytes, mimeType: mime);
  }

  Future<PickedImage?> pickVideo() async {
    final input = html.FileUploadInputElement();
    input.setAttribute('accept', 'video/*');
    input.click();

    await input.onChange.first;
    if (input.files == null || input.files!.isEmpty) return null;

    final file = input.files![0];
    final reader = html.FileReader();
    reader.readAsArrayBuffer(file);
    await reader.onLoad.first;

    final bytes = Uint8List.fromList(reader.result as List<int>);
    final mime = file.type.isNotEmpty ? file.type : 'video/mp4';
    return PickedImage(bytes: bytes, mimeType: mime);
  }
}

class PickedImage {
  final Uint8List bytes;
  final String mimeType;
  const PickedImage({required this.bytes, required this.mimeType});
}
