// Opens the local library database. Uses a file on native platforms and
// IndexedDB on the web.
export 'app_database_io.dart' if (dart.library.js_interop) 'app_database_web.dart';
