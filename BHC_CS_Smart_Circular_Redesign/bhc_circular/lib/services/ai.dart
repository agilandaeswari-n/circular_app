import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import '../config/secrets.dart';
import '../models.dart';

class AiService {
  /// Set when the attached file could not be read and the gist was made from the typed text only.
  /// The screen shows it to the person so a missing attachment gist is never silent.
  static String? warning;

  /// Used when the model set in GEMINI_MODEL has no quota left. Each model has its own free daily quota.
  static const _fallbackModels = ['gemini-2.5-flash-lite', 'gemini-2.5-flash'];

  /// Sends [parts] (text and/or inline files) to Gemini and returns the text answer.
  /// If one model is slow, busy or out of quota, the next model is tried automatically.
  static Future<String> _call(List<Map<String, dynamic>> parts) async {
    final key = Secrets.geminiApiKey;
    if (key.isEmpty || key.startsWith('YOUR_')) {
      throw Exception('Gemini key is missing. Add GEMINI_API_KEY in Netlify environment variables and redeploy.');
    }
    // Fast models first: the "latest" model thinks before answering and often times out.
    final models = [Secrets.geminiModel, ..._fallbackModels.where((m) => m != Secrets.geminiModel)];
    final hasFile = parts.any((p) => p.containsKey('inline_data'));
    final wait = Duration(seconds: hasFile ? 40 : 20); // short text needs far less than 45 s
    String lastWhy = '';
    for (final m in models) {
      try {
        final r = await http.post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
          body: jsonEncode({
            'contents': [{'parts': parts}],
            // thinkingBudget 0 = answer straight away (only 2.5 models accept it)
            'generationConfig': m.startsWith('gemini-2.5') ? {'thinkingConfig': {'thinkingBudget': 0}} : {},
          }),
        ).timeout(wait);
        final data = jsonDecode(utf8.decode(r.bodyBytes));
        if (r.statusCode == 200) {
          if (data is Map && data['promptFeedback'] is Map && data['promptFeedback']['blockReason'] != null) {
            throw Exception('AI could not read this content (${data['promptFeedback']['blockReason']}).');
          }
          final cands = data['candidates'] as List?;
          final out = (cands == null || cands.isEmpty) ? null : cands[0]['content']?['parts'] as List?;
          if (out == null) { lastWhy = 'AI gave no answer for this content.'; continue; }
          return out.map((p) => p['text'] ?? '').join().trim();
        }
        final why = data is Map && data['error'] is Map ? '${data['error']['message']}' : '';
        lastWhy = 'AI request failed (${r.statusCode}). $why';
        // Key problems will not be fixed by another model: stop now.
        if (r.statusCode == 400 || r.statusCode == 401 || r.statusCode == 403) throw Exception(lastWhy);
        // 404 (bad model name), 429 (quota), 5xx (busy): try the next model.
      } on TimeoutException {
        lastWhy = 'AI took too long ($m). Trying another model.';
      } on http.ClientException {
        lastWhy = 'Could not reach Gemini. Check the internet connection and the API key restrictions.';
      }
    }
    throw Exception(lastWhy.isEmpty ? 'AI is not available right now. Try again.' : lastWhy);
  }

  static Future<String> _ask(String prompt) => _call([{'text': prompt}]);

  // ---------- attachment reading ----------

  static const _inlineTypes = {
    'pdf': 'application/pdf', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
  };

  /// PDF and images go to Gemini as they are (it reads them, including scanned pages and Tamil).
  /// Word and Excel files are opened here and their text is sent.
  static Future<List<Map<String, dynamic>>> _extract(String name, Uint8List bytes) async {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (_inlineTypes.containsKey(ext)) {
      return [{'inline_data': {'mime_type': _inlineTypes[ext], 'data': base64Encode(bytes)}}];
    }
    if (ext == 'docx' || ext == 'xlsx') {
      final zip = ZipDecoder().decodeBytes(bytes);
      final wanted = ext == 'docx' ? 'word/document.xml' : 'xl/sharedStrings.xml';
      final f = zip.files.where((e) => e.name == wanted).firstOrNull;
      if (f == null) throw Exception('Could not read text from $name.');
      var xml = utf8.decode(f.content as List<int>, allowMalformed: true);
      xml = xml.replaceAll(RegExp(r'</w:p>|</si>|<w:br\s*/>'), '\n').replaceAll(RegExp(r'<[^>]+>'), ' ');
      xml = xml.replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll(RegExp(r'[ \t]+'), ' ').trim();
      if (xml.isEmpty) throw Exception('No readable text found in $name.');
      if (xml.length > 30000) xml = xml.substring(0, 30000);
      return [{'text': 'Attached document ($name):\n$xml'}];
    }
    throw Exception('Cannot read .$ext files. Attach a PDF, image, DOCX or XLSX to get an attachment gist.');
  }

  static Future<List<Map<String, dynamic>>> _attachment(String name, Uint8List? bytes, {required bool hasText}) async {
    if (bytes == null || bytes.isEmpty || name.isEmpty) return [];
    try {
      return await _extract(name, bytes);
    } catch (e) {
      if (hasText) {
        // The typed content is enough to summarise, but tell the person the file was not used.
        warning = '${e.toString().replaceFirst('Exception: ', '')} The gist uses the typed content only.';
        return [];
      }
      rethrow;
    }
  }

  // ---------- features ----------

  /// Short gist from the typed content and the attached file together.
  /// The gist of the circular, made ONLY from the short content the staff member typed.
  /// Attachments are never used for the gist.
  static Future<String> gist(String text) async {
    if (text.trim().isEmpty) throw Exception('Type the circular content first.');
    return _call([
      {'text': 'Write the gist of this rough college circular content in at most 3 short sentences, '
          'in the same language as the content. Use only what is written below, add nothing new. '
          'Keep dates, venues and deadlines. Return only the gist.\n\nContent:\n$text'},
    ]);
  }

  /// The readable text of the attached file (PDF, image, DOCX, XLSX), written in the chosen language ('en' or 'ta')
  /// in one AI call, so it can be shown and read aloud without a second translation step.
  static Future<String> attachmentText(String name, Uint8List bytes, {String lang = 'en'}) async {
    final files = await _extract(name, bytes);
    final target = lang == 'ta' ? 'Tamil (use Tamil script)' : 'English';
    return _call([
      ...files,
      {'text': 'Write out the full readable text of this college circular attachment as plain text in $target. '
          'Translate it if it is written in another language. Keep dates, numbers and names. '
          'No markdown, no commentary. Return only the text.'},
    ]);
  }

  static Future<String> summary(String text, {String name = '', Uint8List? bytes, String lang = 'en'}) async {
    warning = null;
    final files = await _attachment(name, bytes, hasText: text.trim().isNotEmpty);
    final target = lang == 'ta' ? 'Tamil (use Tamil script)' : 'English';
    return _call([
      ...files,
      {'text': 'Summarise this college circular as short key points in $target. '
          '${files.isEmpty ? '' : 'Use the attached file and the typed text together. '}Plain text.\n\nTyped text:\n$text'},
    ]);
  }

  // ---------- spoken audio (Gemini text-to-speech) ----------

  static const _ttsModels = ['gemini-3.8-flash-tts', 'gemini-3.1-flash-tts-preview', 'gemini-2.5-flash-preview-tts'];
  static String? _ttsModel; // the first model that worked
  static final _audioCache = <String, String>{};

  /// Turns [text] into speech with Gemini (Tamil and English, chosen from the text) and returns a base64 WAV.
  static Future<String> speech(String text) async {
    final hit = _audioCache[text];
    if (hit != null) return hit;
    final key = Secrets.geminiApiKey;
    if (key.isEmpty || key.startsWith('YOUR_')) throw Exception('Gemini key is missing.');
    final models = Secrets.geminiTtsModel.isNotEmpty
        ? [Secrets.geminiTtsModel]
        : [if (_ttsModel != null) _ttsModel!, ..._ttsModels.where((m) => m != _ttsModel)];
    Exception? lastError;
    for (final m in models) {
      for (var shape = 0; shape < 2; shape++) {
        final r = await http.post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
          body: jsonEncode({
            'contents': [{'role': 'user', 'parts': [{'text': text}]}],
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {
                'voiceConfig': shape == 0 ? {'prebuiltVoiceConfig': {'voiceName': 'Kore'}} : {'voice': 'Kore'},
              },
            },
          }),
        ).timeout(const Duration(seconds: 60));
        final data = jsonDecode(utf8.decode(r.bodyBytes));
        if (r.statusCode == 200) {
          final audio = _audioOf(data);
          if (audio != null) {
            _ttsModel = m;
            return _audioCache[text] = audio;
          }
          lastError = Exception('Gemini voice gave no audio.');
          continue;
        }
        final why = data is Map && data['error'] is Map ? '${data['error']['message']}' : '';
        lastError = Exception('Gemini voice failed (${r.statusCode}). $why');
        // Only a wrong model name or request shape (400 / 404) is worth another try.
        if (r.statusCode != 400 && r.statusCode != 404) throw lastError;
      }
    }
    throw lastError ?? Exception('Gemini voice is not available.');
  }

  static String? _audioOf(dynamic data) {
    final cands = data is Map ? data['candidates'] as List? : null;
    if (cands == null || cands.isEmpty) return null;
    final parts = cands[0]['content']?['parts'] as List?;
    if (parts == null) return null;
    for (final p in parts) {
      final d = p['inlineData'] ?? p['inline_data'];
      if (d is Map && d['data'] is String) {
        final b64 = d['data'] as String;
        final bytes = base64Decode(b64);
        // Already a WAV file: use it as it is.
        if (bytes.length > 4 && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46) return b64;
        // Raw 16-bit PCM: add a WAV header so the browser can play it.
        final mime = '${d['mimeType'] ?? d['mime_type'] ?? ''}';
        final rate = int.tryParse(RegExp(r'rate=(\d+)').firstMatch(mime)?.group(1) ?? '') ?? 24000;
        return base64Encode(_wav(bytes, rate));
      }
    }
    return null;
  }

  static Uint8List _wav(Uint8List pcm, int rate) {
    final h = ByteData(44);
    void tag(int at, String t) {
      for (var i = 0; i < t.length; i++) { h.setUint8(at + i, t.codeUnitAt(i)); }
    }
    tag(0, 'RIFF');
    h.setUint32(4, 36 + pcm.length, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    h.setUint32(16, 16, Endian.little);
    h.setUint16(20, 1, Endian.little);
    h.setUint16(22, 1, Endian.little);
    h.setUint32(24, rate, Endian.little);
    h.setUint32(28, rate * 2, Endian.little);
    h.setUint16(32, 2, Endian.little);
    h.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    h.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
  }

  static Future<String> translate(String text, String lang) => _ask(
      'Translate into ${lang == 'ta' ? 'Tamil (use Tamil script)' : 'English'}. Keep numbers, dates and names. '
      'Plain text only, no markdown. Return only the translation.\n\n$text');

  static Future<Map<String, String>> classify(String text) async {
    final out = await _ask('Classify this circular. Reply with JSON only: {"category": one of $categories, "priority": one of $priorities}\n\n$text');
    final m = jsonDecode(out.substring(out.indexOf('{'), out.lastIndexOf('}') + 1));
    return {
      'category': categories.contains(m['category']) ? m['category'] : 'General',
      'priority': priorities.contains(m['priority']) ? m['priority'] : 'Normal',
    };
  }

  static Future<String> briefing(List<Circular> list, String lang) => _ask(
      'Give a short spoken briefing in ${lang == 'ta' ? 'Tamil (use Tamil script)' : 'English'} for a student, urgent items first. Use only these circulars. Plain text.\n\n'
      '${list.map((c) => '- [${c.priority}] ${c.title} (${fmt(c.date)}): ${c.gist.isEmpty ? c.content : c.gist}').join('\n')}');

  static String fallbackGist(String t) => t.length <= 160 ? t : '${t.substring(0, 160)}...';
}