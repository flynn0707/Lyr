import 'package:file_picker/file_picker.dart';

Future<String> persistPickedAudio(PlatformFile file, String id) async {
  return file.uri.toString();
}
