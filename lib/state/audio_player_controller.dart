import 'package:flutter/foundation.dart';

import '../domain/models/audio_models.dart';
import '../domain/models/book.dart';
import '../domain/services/audiobook_interfaces.dart';
import '../domain/services/rule_dialogue_analyzer.dart';

/// Reserved multi-role AI audiobook controller.
///
/// In v1, audio synthesis / playback is intentionally deferred (so iOS does
/// NOT declare unused `UIBackgroundModes: audio` prior to review), while the
/// dialogue segmentation pipeline ([VoiceScriptAnalyzer]) and cast model
/// ([AudiobookCast]) are already live and testable.
class AudioPlayerController extends ChangeNotifier {
  AudioPlayerController({VoiceScriptAnalyzer? scriptAnalyzer})
    : _scriptAnalyzer = scriptAnalyzer ?? const RuleDialogueAnalyzer();

  final VoiceScriptAnalyzer _scriptAnalyzer;

  AudioPlaybackState _state = AudioPlaybackState.idle;
  ChapterAudioScript? _previewScript;
  String? _previewBookTitle;
  String? _previewChapterTitle;
  String? _previewChapterContent;
  AudiobookCast _activeCast = AudiobookCast.defaultCast();

  AudioPlaybackState get state => _state;
  ChapterAudioScript? get previewScript => _previewScript;
  String? get previewBookTitle => _previewBookTitle;
  String? get previewChapterTitle => _previewChapterTitle;
  String? get previewChapterContent => _previewChapterContent;
  AudiobookCast get activeCast => _activeCast;

  /// Analyzes [chapter] into verbatim narration + dialogue spans aligned to
  /// exact `charOffset` positions for future Tomato-novel style multi-role
  /// narration.
  Future<ChapterAudioScript> previewChapterScript({
    required Book book,
    required int chapterIndex,
  }) async {
    final safeIndex = chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeIndex];
    _activeCast = book.audiobookCast ?? AudiobookCast.defaultCast();
    final script = await _scriptAnalyzer.analyze(
      chapter: chapter,
      cast: _activeCast,
    );
    _previewScript = script;
    _previewBookTitle = book.title;
    _previewChapterTitle = chapter.title;
    _previewChapterContent = chapter.content;
    _state = _state.copyWith(
      bookId: book.id,
      chapterIndex: safeIndex,
      status: AudioPlaybackStatus.idle,
    );
    notifyListeners();
    return script;
  }

  void clearPreviewForBook(String bookId) {
    if (_state.bookId == bookId) {
      clearPreview();
    }
  }

  void clearPreview() {
    _previewScript = null;
    _previewBookTitle = null;
    _previewChapterTitle = null;
    _previewChapterContent = null;
    _state = AudioPlaybackState.idle;
    notifyListeners();
  }
}
