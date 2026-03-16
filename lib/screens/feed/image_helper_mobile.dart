import 'package:image_picker/image_picker.dart';

class ImageHelper {
  final _picker = ImagePicker();

  Future<String?> pickImage({bool camera = false}) async {
    final XFile? file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
    );
    return file?.path;
  }

  Future<String?> pickVideo() async {
    final XFile? file = await _picker.pickVideo(source: ImageSource.gallery);
    return file?.path;
  }
}
