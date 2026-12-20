// Platform-specific equalizer support: Android maps to just_audio's
// AndroidEqualizer, every other platform gets a no-op stub.
export 'equalizer_support_stub.dart' if (dart.library.io) 'equalizer_support_io.dart';
