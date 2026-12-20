// Stores downloaded episode audio. Native platforms stream files into app
// storage; the web build gets a stub that reports downloads as unsupported.
export 'download_file_store_web.dart' if (dart.library.io) 'download_file_store_io.dart';
