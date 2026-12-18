/// Used on phones and desktop builds, where the device voice (flutter_tts) is used instead.
class AudioOut {
  static bool get supported => false;
  static Future<void> play(String base64Wav, {required double volume, required double rate}) async {}
  static void stop() {}
  static void pause() {}
  static bool resume() => false;
}
