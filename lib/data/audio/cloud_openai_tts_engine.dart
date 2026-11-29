import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/audio_models.dart';
import '../../domain/services/audiobook_interfaces.dart';
import '../../domain/services/prosody_planner.dart';
import '../../domain/services/voice_preset_catalog.dart';
import '../remote/ai_client.dart';

/// OpenAI-compatible Cloud BYOK [MultiRoleTtsEngine] (`POST /audio/speech`).
///
/// Works seamlessly with OpenAI TTS (`gpt-4o-mini-tts` / `tts-1`), SiliconFlow
/// (`FunAudioLLM/CosyVoice2-0.5B` / `fishaudio/fish-speech-1.5`), Alibaba
/// DashScope (`qwen-tts`), or self-hosted Kokoro-FastAPI over HTTPS.
/// Strictly enforces HTTPS-only URLs and Apple Guideline 5.1.2(i) explicit
/// host-level consent via [AiConsentRequiredException].
class CloudOpenAiTtsEngine implements MultiRoleTtsEngine {
  CloudOpenAiTtsEngine({http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsHttp = httpClient == null;

  @override
  String get engineId => 'cloud_byok_tts';

  final http.Client _http;
  final bool _ownsHttp;

  String _baseUrl = 'https://api.openai.com/v1';
  String _apiKey = '';
  String _model = 'gpt-4o-mini-tts';
  String? _consentedHost;
  AudioSpeechLanguage _speechLanguage = AudioSpeechLanguage.mandarin;
  bool _dramaMode = true;

  void configure({
    required String baseUrl,
    required String apiKey,
    required String model,
    required String? consentedHost,
    AudioSpeechLanguage speechLanguage = AudioSpeechLanguage.mandarin,
    bool dramaMode = true,
  }) {
    _baseUrl = baseUrl.trim();
    _apiKey = apiKey.trim();
    _model = model.trim();
    _consentedHost = consentedHost?.trim().toLowerCase();
    _speechLanguage = speechLanguage;
    _dramaMode = dramaMode;
  }

  /// Resolves the `voice` parameter tailored for providers that use specific
  /// speaker namespaces (e.g. SiliconFlow `<model>:<speaker>`).
  static String resolveVoiceForProvider({
    required VoicePreset preset,
    required String model,
    required Uri endpointUri,
  }) {
    final lowerHost = endpointUri.host.toLowerCase();
    final lowerModel = model.toLowerCase();
    if (lowerHost.contains('siliconflow') && !model.contains(':')) {
      final sfVoice = preset.gender == VoiceGender.male ? 'alex' : 'anna';
      if (lowerModel.contains('cosyvoice') || lowerModel.contains('fish')) {
        return '$model:$sfVoice';
      }
      return sfVoice;
    }
    return preset.cloudVoiceName;
  }

  @override
  Future<SynthesizedAudioChunk> synthesize({
    required String text,
    required VoiceRole role,
    String? emotionTag,
    double playbackRate = 1.0,
    ProsodyProfile? prosody,
  }) async {
    final parsedUri = validateRemoteAiBaseUrl(_baseUrl);
    if (_consentedHost == null ||
        _consentedHost != parsedUri.host.toLowerCase()) {
      throw AiConsentRequiredException(targetHost: parsedUri.host);
    }
    if (_apiKey.isEmpty) {
      throw const AiException('尚未設定雲端 TTS API Key，請先於「聽書與語音設定」中填寫。');
    }
    if (_model.isEmpty) {
      throw const AiException('請先填寫雲端 TTS 模型名稱（例如 gpt-4o-mini-tts）。');
    }

    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      throw const AiException('無可合成的空白段落。');
    }

    final preset = VoicePresetCatalog.resolveForRole(role);
    final voiceParam = resolveVoiceForProvider(
      preset: preset,
      model: _model,
      endpointUri: parsedUri,
    );

    final baseStr = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    final speechUri = baseStr.endsWith('/audio/speech')
        ? Uri.parse(baseStr)
        : Uri.parse('$baseStr/audio/speech');

    final effectiveSpeed = prosody != null
        ? playbackRate.clamp(0.5, 2.0)
        : (playbackRate * role.speed).clamp(0.5, 2.0);
    final payload = <String, dynamic>{
      'model': _model,
      'input': cleanText,
      'voice': voiceParam,
      'response_format': 'mp3',
      'speed': effectiveSpeed,
    };

    final supportsInstructions = _model.toLowerCase().contains('gpt-4o');
    final effectiveEmotion =
        prosody?.emotion ?? SpeechEmotion.fromName(emotionTag);
    final instructions = supportsInstructions
        ? ProsodyPlanner.buildCloudInstructions(
            role: role,
            emotion: effectiveEmotion,
            speechLanguage: _speechLanguage,
            dramaMode: _dramaMode || emotionTag != null || prosody != null,
          )
        : null;
    if (instructions != null && instructions.isNotEmpty) {
      payload['instructions'] = instructions;
    }

    Future<http.Response> sendPost(Map<String, dynamic> bodyMap) {
      return _http
          .post(
            speechUri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_apiKey',
            },
            body: jsonEncode(bodyMap),
          )
          .timeout(const Duration(seconds: 25));
    }

    var response = await sendPost(payload);
    if (response.statusCode == 400 && payload.containsKey('instructions')) {
      final fallback = Map<String, dynamic>.from(payload)
        ..remove('instructions');
      response = await sendPost(fallback);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var detail = '';
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map && decoded['error'] is Map) {
          detail = (decoded['error']['message'] as String?) ?? '';
        }
      } catch (_) {}
      final scrubbed = detail.replaceAll(_apiKey, '***').trim();
      throw AiException(
        scrubbed.isNotEmpty
            ? '雲端語音合成失敗（HTTP ${response.statusCode}）：$scrubbed'
            : '雲端語音合成失敗（HTTP ${response.statusCode}）。',
        statusCode: response.statusCode,
      );
    }

    final bytes = Uint8List.fromList(response.bodyBytes);
    if (bytes.lengthInBytes < 64) {
      throw const AiException('雲端語音伺服器回傳無效的音訊內容。');
    }

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    final mime = contentType.contains('wav')
        ? 'audio/wav'
        : (contentType.contains('opus') ? 'audio/opus' : 'audio/mpeg');

    return SynthesizedAudioChunk(bytes: bytes, mimeType: mime);
  }

  void dispose() {
    if (_ownsHttp) {
      _http.close();
    }
  }
}
