import 'dart:async';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../main.dart' show toast;
import 'ai.dart';
import 'audio_stub.dart' if (dart.library.js_interop) 'audio_web.dart';

class Voice {
  static final _tts = FlutterTts();
  static final _stt = SpeechToText();
  static String lang = 'en'; // en | ta
  static double speed = 0.5, volume = 1.0;

  static String _last = '';          // the exact text being read (already translated if needed)
  static List<String> _chunks = [];  // the text in short pieces; long text is cut off by browsers and Android
  static int _pos = 0;
  static int _run = 0;               // changes on every start / stop so an old reading ends quietly
  static bool _ready = false;
  static Completer<void>? _done;
  static final _translations = <String, String>{};
  static bool _cloud = false;        // true while the Gemini voice (browser audio) is playing

  static String get lastText => _last;

  static bool isTamil(String t) {
    final letters = RegExp(r'[A-Za-z\u0B80-\u0BFF]').allMatches(t).length;
    final tamil = RegExp(r'[\u0B80-\u0BFF]').allMatches(t).length;
    return letters > 0 && tamil / letters > 0.3;
  }

  static void _init() {
    if (_ready) return;
    _ready = true;
    void finish() { if (_done != null && !_done!.isCompleted) _done!.complete(); }
    _tts.setCompletionHandler(finish);
    _tts.setCancelHandler(finish);
    _tts.setErrorHandler((_) => finish());
  }

  /// Name of the voice chosen for the last reading (shown on the circular page).
  static String voiceName = '';

  /// Browsers load their voice list a little late, so wait for it instead of giving up after one try.
  static Future<List> _voices() async {
    for (var i = 0; i < 8; i++) {
      try {
        final v = await _tts.getVoices;
        if (v is List && v.isNotEmpty) return v;
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 400));
    }
    return const [];
  }

  /// Chooses the Tamil or English voice. Returns a message when the device has no Tamil voice.
  static Future<String?> _setVoice(bool tamil) async {
    final code = tamil ? 'ta-IN' : 'en-IN';
    String? warn;
    voiceName = '';
    try {
      await _tts.setLanguage(code);
      final voices = await _voices();
      Map? exact, loose;
      for (final v in voices) {
        if (v is! Map) continue;
        final loc = '${v['locale']}'.replaceAll('_', '-').toLowerCase();
        final name = '${v['name']}'.toLowerCase();
        if (tamil) {
          if (loc == 'ta-in') { exact ??= v; }
          else if (loc.startsWith('ta') || name.contains('tamil')) { loose ??= v; }
        } else {
          if (loc == 'en-in') { exact ??= v; }
          else if (loc.startsWith('en')) { loose ??= v; }
        }
      }
      final pick = exact ?? loose;
      if (pick != null) {
        await _tts.setVoice({'name': '${pick['name']}', 'locale': '${pick['locale']}'});
        voiceName = '${pick['name']}';
      } else if (tamil) {
        final ok = await _tts.isLanguageAvailable(code);
        if (ok != true && ok != 1) {
          warn = 'No Tamil voice found on this device, so the text may be read in English. '
              'Android: Settings > Text-to-speech > install the Tamil voice. '
              'Computer: open this site in Microsoft Edge (it has Tamil voices).';
        }
      }
    } catch (_) {}
    return warn;
  }

  static List<String> _split(String text, [int max = 200]) {
    final pieces = <String>[];
    for (final m in RegExp(r'[^.!?\u0964\n]+[.!?\u0964]*').allMatches(text)) {
      var s = m.group(0)!.trim();
      while (s.length > max) {
        var cut = s.lastIndexOf(' ', max);
        if (cut < 40) cut = max;
        pieces.add(s.substring(0, cut).trim());
        s = s.substring(cut).trim();
      }
      if (s.isNotEmpty) pieces.add(s);
    }
    final out = <String>[];
    var cur = '';
    for (final p in pieces) {
      if (cur.isNotEmpty && cur.length + p.length + 1 > max) { out.add(cur); cur = ''; }
      cur = cur.isEmpty ? p : '$cur $p';
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  static Future<void> _play(int id) async {
    while (id == _run && _pos < _chunks.length) {
      _done = Completer<void>();
      await _tts.setSpeechRate(speed);
      await _tts.setVolume(volume);
      await _tts.speak(_chunks[_pos]);
      await _done!.future.timeout(const Duration(seconds: 90), onTimeout: () {});
      if (id != _run) return;
      _pos++;
    }
  }

  /// The Gemini voice reads chunks one after another; the next chunk is prepared while one is playing.
  static Future<void> _playCloud(int id, String first) async {
    Future<String>? next;
    var audio = first;
    while (id == _run && _pos < _chunks.length) {
      if (_pos + 1 < _chunks.length) {
        next = AiService.speech(_chunks[_pos + 1]);
        next.ignore();
      } else {
        next = null;
      }
      await AudioOut.play(audio, volume: volume, rate: 0.5 + speed);
      if (id != _run) return;
      _pos++;
      if (next == null) break;
      try { audio = await next; } catch (_) { return; }
    }
  }

  /// Reads [text] exactly as given. In the browser the Gemini voice is used (Tamil and English, no installed
  /// voice needed). If that fails, or on a phone, the device voice is used.
  /// Returns a message when something is wrong, for example no Tamil voice on the device.
  static Future<String?> speak(String text) async {
    _init();
    final id = ++_run;
    await _tts.stop();
    AudioOut.stop();
    await Future.delayed(const Duration(milliseconds: 150));
    if (id != _run) return null;
    _last = text;
    _pos = 0;
    String? cloudProblem;
    if (AudioOut.supported) {
      _chunks = _split(text, 450);
      try {
        final first = await AiService.speech(_chunks.first);
        if (id != _run) return null;
        _cloud = true;
        voiceName = 'Gemini voice';
        unawaited(_playCloud(id, first));
        return null;
      } catch (e) {
        cloudProblem = '$e'.replaceFirst('Exception: ', '');
      }
    }
    // Device voice.
    _cloud = false;
    _chunks = _split(text);
    _pos = 0;
    final warn = await _setVoice(isTamil(text));
    if (id == _run) unawaited(_play(id));
    if (cloudProblem != null) return 'Gemini voice did not work ($cloudProblem). The device voice is used instead. ${warn ?? ''}'.trim();
    return warn;
  }

  static String _hash(String s) {
    var h = 5381;
    for (final u in s.codeUnits) { h = ((h * 33) ^ u) & 0x7fffffff; }
    return '${s.length}_$h';
  }

  /// Translates once and remembers the result on this device, so listening again costs no AI request.
  static Future<String> _translated(String text, String to) async {
    final k = 'tr_${to}_${_hash(text)}';
    final mem = _translations[k];
    if (mem != null) return mem;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(k);
      if (saved != null && saved.isNotEmpty) return _translations[k] = saved;
    } catch (_) {}
    final t = await AiService.translate(text, to);
    _translations[k] = t;
    try { await prefs?.setString(k, t); } catch (_) {}
    return t;
  }

  /// Reads [text] in the chosen voice language, translating first when the text is in the other language.
  static Future<String?> say(String text) async {
    var t = text;
    final tamilText = isTamil(text);
    if (lang == 'ta' && !tamilText) {
      t = await _translated(text, 'ta');
    } else if (lang == 'en' && tamilText) {
      t = await _translated(text, 'en');
    }
    return speak(t);
  }

  /// Same as [say], but shows any problem to the person instead of failing quietly.
  static Future<void> sayWithToast(BuildContext context, String text) async {
    try {
      final warn = await say(text);
      if (warn != null && context.mounted) toast(context, warn);
    } catch (e) {
      if (context.mounted) toast(context, 'Could not prepare the ${lang == 'ta' ? 'Tamil' : 'English'} voice: $e');
    }
  }

  static Future<void> pause() async {
    if (_cloud) { AudioOut.pause(); return; }
    _run++;
    await _tts.stop();
  }

  static Future<void> resume() async {
    if (_last.isEmpty) return;
    if (_cloud) {
      if (!AudioOut.resume()) await replay();
      return;
    }
    if (_pos >= _chunks.length) return replay();
    final id = ++_run;
    await _tts.stop();
    await Future.delayed(const Duration(milliseconds: 150));
    if (id == _run) unawaited(_play(id));
  }

  static Future<void> stop() async {
    _run++;
    _pos = _chunks.length;
    AudioOut.stop();
    await _tts.stop();
  }

  static Future<void> replay() => _last.isEmpty ? Future.value() : speak(_last);

  static Future<bool> listen(void Function(String text, bool done) onText) async {
    if (!await _stt.initialize()) return false;
    await _stt.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation),
      localeId: lang == 'ta' ? 'ta_IN' : 'en_IN',
      listenFor: const Duration(minutes: 2),
      pauseFor: const Duration(seconds: 6),
    );
    return true;
  }

  static Future<void> stopListening() => _stt.stop();
}
