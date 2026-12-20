// Stores a picked audio file so it stays playable after the picker closes.
// On native platforms the file is copied into app storage; in the browser
// the blob URL handed out by the picker is used for the current session.
export 'local_file_store_web.dart' if (dart.library.io) 'local_file_store_io.dart';
