import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../models/audio_models.dart';
import '../models/book.dart';

/// Pure Dart contract for splitting a chapter into speaker-attributed
/// [DialogueSpan]s for multi-role audiobook playback.
///
/// Implementations may be local rule-based ([RuleDialogueAnalyzer]) or future
/// BYOK AI character attribution adapters. All implementations MUST preserve
/// the Extractive Contract: every span points strictly into [Chapter.content]
/// without altering original text.
abstract interface class VoiceScriptAnalyzer {
  Future<ChapterAudioScript> analyze({
    required Chapter chapter,
    required AudiobookCast cast,
  });
}

/// Synthesized audio buffer for a single [DialogueSpan].
@immutable
class SynthesizedAudioChunk {
  const SynthesizedAudioChunk({
    required this.bytes,
    required this.mimeType,
    this.durationMs,
  });

  final Uint8List bytes;
  final String mimeType;
  final int? durationMs;
}

/// Pluggable multi-role TTS synthesis engine contract.
///
/// Future implementations:
/// - Offline system TTS (`AVSpeechSynthesizer` on iOS / Android `TextToSpeech`)
/// - Remote BYOK AI multi-voice APIs (OpenAI / Azure / CosyVoice / FishAudio)
abstract interface class MultiRoleTtsEngine {
  String get engineId;

  Future<SynthesizedAudioChunk> synthesize({
    required String text,
    required VoiceRole role,
    String? emotionTag,
    double playbackRate = 1.0,
    ProsodyProfile? prosody,
  });
}

/// Cache interface for generated TTS audio clips.
///
/// Platform compliance note: implementations MUST store audio clips under
/// `Caches/shutianxia/audio/` so synthesized audio never bloats iOS iCloud
/// device backups.
abstract interface class AudioCacheStore {
  Future<String?> getCachedClipPath({
    required String bookId,
    required String chapterId,
    required String cacheKey,
  });

  Future<String> putCachedClip({
    required String bookId,
    required String chapterId,
    required String cacheKey,
    required SynthesizedAudioChunk chunk,
  });

  Future<void> clearBookAudioCache(String bookId);
}
