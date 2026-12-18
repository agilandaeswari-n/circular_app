import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// Plays WAV audio in the browser. Used for the Gemini voice, which works even when the
/// computer has no Tamil voice installed.
class AudioOut {
  static web.HTMLAudioElement? _a;
  static Completer<void>? _done;

  static bool get supported => true;

  static void _finish() {
    final d = _done;
    if (d != null && !d.isCompleted) d.complete();
  }

  /// Plays [base64Wav] and completes when it ends, fails or is stopped.
  static Future<void> play(String base64Wav, {required double volume, required double rate}) {
    stop();
    final a = web.HTMLAudioElement();
    a.src = 'data:audio/wav;base64,$base64Wav';
    a.volume = volume < 0 ? 0 : (volume > 1 ? 1 : volume);
    a.playbackRate = rate;
    final done = Completer<void>();
    _a = a;
    _done = done;
    void onEnd(web.Event e) => _finish();
    a.addEventListener('ended', onEnd.toJS);
    a.addEventListener('error', onEnd.toJS);
    a.play().toDart.then((_) {}, onError: (Object _) => _finish());
    return done.future;
  }

  static void stop() {
    final a = _a;
    _a = null;
    if (a != null) a.pause();
    _finish();
  }

  static void pause() => _a?.pause();

  /// Continues a paused clip. Returns false when there is nothing to continue.
  static bool resume() {
    final a = _a;
    if (a == null) return false;
    a.play().toDart.then((_) {}, onError: (Object _) => _finish());
    return true;
  }
}
