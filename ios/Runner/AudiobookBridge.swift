import AVFoundation
import Flutter
import MediaPlayer
import UIKit

/// Native iOS audiobook engine bridging:
/// - `AVAudioSession` background playback + interruption / headphone-unplug handling
/// - `AVSpeechSynthesizer` zero-download Chinese speech synthesis with live word offsets
/// - `AVAudioPlayer` variable-rate local WAV/MP3 playback (for Kokoro & Cloud TTS clips)
/// - `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` for Lock Screen & AirPods controls
final class AudiobookBridge: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate, FlutterStreamHandler {
  static let methodChannelName = "app.shutianxia/audiobook"
  static let eventChannelName = "app.shutianxia/audiobook_events"

  private static var shared: AudiobookBridge?

  private let synthesizer = AVSpeechSynthesizer()
  private var audioPlayer: AVAudioPlayer?
  private var queuedAudioPlayer: AVAudioPlayer?
  private var queuedFilePlaybackId: String?
  private var queuedFilePath: String?
  private let queuePrepQueue = DispatchQueue(
    label: "app.shutianxia.audiobook.prep",
    qos: .userInitiated
  )
  private var eventSink: FlutterEventSink?
  private var remoteCommandsConfigured = false
  private var audioSessionActive = false
  private var activeSystemUtteranceId: String?
  private var activeSystemUtterance: AVSpeechUtterance?
  private var activeFilePlaybackId: String?

  static func register(with messenger: FlutterBinaryMessenger) {
    let instance = AudiobookBridge()
    shared = instance
    let methodChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: messenger
    )
    let eventChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(instance)
    methodChannel.setMethodCallHandler { call, result in
      instance.handle(call: call, result: result)
    }
  }

  override init() {
    super.init()
    synthesizer.delegate = self
    synthesizer.usesApplicationAudioSession = true
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleRouteChange(_:)),
      name: AVAudioSession.routeChangeNotification,
      object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  // MARK: - FlutterStreamHandler

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  private func emit(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(payload)
    }
  }

  // MARK: - MethodCall Router

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "listSystemVoices":
      result(listChineseSystemVoices())
    case "configureSession":
      activateAudioSession()
      configureRemoteCommandsIfNeeded()
      result(true)
    case "updateNowPlaying":
      if let args = call.arguments as? [String: Any] {
        updateNowPlayingInfo(args)
      }
      result(true)
    case "speakSystemText":
      guard let args = call.arguments as? [String: Any],
            let text = args["text"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing text", details: nil))
        return
      }
      let playbackId = (args["playbackId"] as? String) ?? UUID().uuidString
      let voiceId = args["voiceId"] as? String
      let gender = (args["gender"] as? String) ?? "unspecified"
      let speechLanguage = (args["speechLanguage"] as? String) ?? "mandarin"
      let rate = (args["rate"] as? NSNumber)?.doubleValue ?? 1.0
      let pitch = (args["pitch"] as? NSNumber)?.doubleValue ?? 1.0
      speakSystemText(
        playbackId: playbackId,
        text: text,
        voiceId: voiceId,
        gender: gender,
        speechLanguage: speechLanguage,
        rate: rate,
        pitch: pitch
      )
      result(true)
    case "playAudioFile":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing path", details: nil))
        return
      }
      let playbackId = (args["playbackId"] as? String) ?? UUID().uuidString
      let rate = (args["rate"] as? NSNumber)?.doubleValue ?? 1.0
      do {
        try playAudioFile(playbackId: playbackId, path: path, rate: rate)
        result(true)
      } catch {
        result(FlutterError(code: "AUDIO_PLAY_ERROR", message: error.localizedDescription, details: path))
      }
    case "queueNextAudioFile":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String,
            let playbackId = args["playbackId"] as? String else {
        result(false)
        return
      }
      let rate = (args["rate"] as? NSNumber)?.doubleValue ?? 1.0
      queueNextAudioFile(playbackId: playbackId, path: path, rate: rate)
      result(true)
    case "pause":
      pausePlayback()
      result(true)
    case "resume":
      let rate = ((call.arguments as? [String: Any])?["rate"] as? NSNumber)?.doubleValue
      let resumed = resumePlayback(rate: rate)
      result(resumed)
    case "setRate":
      if let rate = ((call.arguments as? [String: Any])?["rate"] as? NSNumber)?.doubleValue {
        applyRate(rate)
      }
      result(true)
    case "stop":
      stopPlayback(clearNowPlaying: true)
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - AVAudioSession & Remote Controls

  private func activateAudioSession() {
    let session = AVAudioSession.sharedInstance()
    if audioSessionActive && session.category == .playback && session.mode == .spokenAudio {
      return
    }
    do {
      if session.category != .playback || session.mode != .spokenAudio {
        try session.setCategory(
          .playback,
          mode: .spokenAudio,
          options: [.allowBluetoothA2DP, .allowAirPlay]
        )
      }
      try session.setActive(true)
      audioSessionActive = true
    } catch {
      audioSessionActive = false
      // Only surface session activation errors if category itself cannot be configured.
      if session.category != .playback {
        emit(["type": "error", "message": "音訊工作階段啟動失敗：\(error.localizedDescription)"])
      }
    }
  }

  private func configureRemoteCommandsIfNeeded() {
    guard !remoteCommandsConfigured else { return }
    remoteCommandsConfigured = true
    DispatchQueue.main.async {
      UIApplication.shared.beginReceivingRemoteControlEvents()
    }
    let center = MPRemoteCommandCenter.shared()
    center.playCommand.isEnabled = true
    center.playCommand.addTarget { [weak self] _ in
      self?.emit(["type": "remote", "command": "play"])
      return .success
    }
    center.pauseCommand.isEnabled = true
    center.pauseCommand.addTarget { [weak self] _ in
      self?.emit(["type": "remote", "command": "pause"])
      return .success
    }
    center.togglePlayPauseCommand.isEnabled = true
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.emit(["type": "remote", "command": "toggle"])
      return .success
    }
    center.nextTrackCommand.isEnabled = true
    center.nextTrackCommand.addTarget { [weak self] _ in
      self?.emit(["type": "remote", "command": "next"])
      return .success
    }
    center.previousTrackCommand.isEnabled = true
    center.previousTrackCommand.addTarget { [weak self] _ in
      self?.emit(["type": "remote", "command": "previous"])
      return .success
    }
  }

  private func updateNowPlayingInfo(_ args: [String: Any]) {
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: (args["chapterTitle"] as? String) ?? "有聲聽書",
      MPMediaItemPropertyAlbumTitle: (args["bookTitle"] as? String) ?? "書天下",
      MPMediaItemPropertyArtist: (args["speakerName"] as? String) ?? "書天下朗讀",
      MPNowPlayingInfoPropertyPlaybackRate: (args["isPlaying"] as? Bool == true)
        ? ((args["rate"] as? NSNumber)?.doubleValue ?? 1.0)
        : 0.0,
    ]
    if let duration = (args["duration"] as? NSNumber)?.doubleValue, duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
    }
    if let elapsed = (args["elapsed"] as? NSNumber)?.doubleValue {
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  @objc private func handleInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
      return
    }
    if type == .began {
      audioSessionActive = false
      pausePlayback()
      emit(["type": "remote", "command": "pause"])
    } else if type == .ended,
              let rawOpt = info[AVAudioSessionInterruptionOptionKey] as? UInt {
      let options = AVAudioSession.InterruptionOptions(rawValue: rawOpt)
      if options.contains(.shouldResume) {
        emit(["type": "remote", "command": "play"])
      }
    }
  }

  @objc private func handleRouteChange(_ notification: Notification) {
    guard let info = notification.userInfo,
          let rawReason = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else {
      return
    }
    if reason == .oldDeviceUnavailable {
      pausePlayback()
      emit(["type": "remote", "command": "pause"])
    }
  }

  // MARK: - iOS System Voices (AVSpeechSynthesizer)

  private func listChineseSystemVoices() -> [[String: Any]] {
    var byId: [String: AVSpeechSynthesisVoice] = [:]
    for voice in AVSpeechSynthesisVoice.speechVoices() {
      let lower = voice.language.lowercased()
      if lower.hasPrefix("zh") || lower.hasPrefix("yue") {
        byId[voice.identifier] = voice
      }
    }
    // Always include built-in compact Mandarin & Cantonese system voices even
    // when the user's iOS device language hasn't pre-cached optional packs.
    for langCode in ["zh-CN", "zh-TW", "zh-HK", "yue-HK"] {
      if let builtin = AVSpeechSynthesisVoice(language: langCode) {
        byId[builtin.identifier] = builtin
      }
    }
    let sorted = byId.values.sorted { lhs, rhs in
      if lhs.quality != rhs.quality {
        return lhs.quality.rawValue > rhs.quality.rawValue
      }
      let lhsCantonese = Self.isCantoneseLocale(lhs.language)
      let rhsCantonese = Self.isCantoneseLocale(rhs.language)
      if lhsCantonese != rhsCantonese {
        return !lhsCantonese
      }
      let lhsCn = lhs.language.lowercased().hasPrefix("zh-cn")
      let rhsCn = rhs.language.lowercased().hasPrefix("zh-cn")
      if lhsCn != rhsCn {
        return lhsCn
      }
      return lhs.name < rhs.name
    }
    return sorted.map { v in
      let genderString: String
      switch v.gender {
      case .female:
        genderString = "female"
      case .male:
        genderString = "male"
      default:
        genderString = "unspecified"
      }
      let qualityLabel: String
      if #available(iOS 16.0, *), v.quality == .premium {
        qualityLabel = "premium"
      } else if v.quality == .enhanced {
        qualityLabel = "enhanced"
      } else {
        qualityLabel = "default"
      }
      return [
        "identifier": v.identifier,
        "name": v.name,
        "language": v.language,
        "quality": qualityLabel,
        "gender": genderString,
      ]
    }
  }

  private static func isCantoneseLocale(_ language: String) -> Bool {
    let lower = language.lowercased()
    return lower.contains("hk") || lower.hasPrefix("yue")
  }

  private func resolveSystemVoice(
    voiceId: String?,
    gender: String,
    speechLanguage: String
  ) -> AVSpeechSynthesisVoice? {
    let wantCantonese = speechLanguage == "cantonese"
    if let voiceId = voiceId, !voiceId.isEmpty,
       let explicit = AVSpeechSynthesisVoice(identifier: voiceId),
       Self.isCantoneseLocale(explicit.language) == wantCantonese {
      return explicit
    }

    var poolById: [String: AVSpeechSynthesisVoice] = [:]
    for v in AVSpeechSynthesisVoice.speechVoices() {
      let lower = v.language.lowercased()
      guard lower.hasPrefix("zh") || lower.hasPrefix("yue") else { continue }
      if Self.isCantoneseLocale(v.language) == wantCantonese {
        poolById[v.identifier] = v
      }
    }
    // Always seed built-in dialect voices into the pool so Traditional iOS devices
    // (zh-TW / zh-HK) still resolve standard zh-CN Putonghua and zh-HK Cantonese.
    let seedCodes = wantCantonese ? ["zh-HK", "yue-HK"] : ["zh-CN", "zh-TW"]
    for code in seedCodes {
      if let builtin = AVSpeechSynthesisVoice(language: code),
         Self.isCantoneseLocale(builtin.language) == wantCantonese {
        poolById[builtin.identifier] = builtin
      }
    }

    let dialectVoices = Array(poolById.values)
    let targetGender: AVSpeechSynthesisVoiceGender?
    if gender == "female" {
      targetGender = .female
    } else if gender == "male" {
      targetGender = .male
    } else {
      targetGender = nil
    }

    let sortByDialect: (AVSpeechSynthesisVoice, AVSpeechSynthesisVoice) -> Bool = { lhs, rhs in
      if !wantCantonese {
        let lhsCn = lhs.language.lowercased().hasPrefix("zh-cn")
        let rhsCn = rhs.language.lowercased().hasPrefix("zh-cn")
        if lhsCn != rhsCn {
          return lhsCn
        }
      } else {
        let lhsHk = lhs.language.lowercased() == "zh-hk"
        let rhsHk = rhs.language.lowercased() == "zh-hk"
        if lhsHk != rhsHk {
          return lhsHk
        }
      }
      if lhs.quality != rhs.quality {
        return lhs.quality.rawValue > rhs.quality.rawValue
      }
      return lhs.language < rhs.language
    }

    let genderMatched = dialectVoices.filter { v in
      if let g = targetGender {
        return v.gender == g
      }
      return true
    }.sorted(by: sortByDialect)

    if let best = genderMatched.first {
      return best
    }
    if let fallback = dialectVoices.sorted(by: sortByDialect).first {
      return fallback
    }
    if wantCantonese {
      return AVSpeechSynthesisVoice(language: "zh-HK")
        ?? AVSpeechSynthesisVoice(language: "yue-HK")
    }
    return AVSpeechSynthesisVoice(language: "zh-CN")
      ?? AVSpeechSynthesisVoice(language: "zh-TW")
  }

  private func mapLogicalRateToAvSpeech(_ logicalRate: Double) -> Float {
    let clamped = min(max(logicalRate, 0.5), 2.0)
    // AVSpeechUtteranceDefaultSpeechRate (~0.5) maps to 1.0x;
    // scale gently in [0.36, 0.66] so 1.5x–2.0x stays crisp and intelligible.
    let mapped = Float(AVSpeechUtteranceDefaultSpeechRate) + Float(clamped - 1.0) * 0.14
    return min(max(mapped, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
  }

  private func speakSystemText(
    playbackId: String,
    text: String,
    voiceId: String?,
    gender: String,
    speechLanguage: String,
    rate: Double,
    pitch: Double
  ) {
    activateAudioSession()
    configureRemoteCommandsIfNeeded()
    let wasSynthesizerActive = synthesizer.isSpeaking || synthesizer.isPaused
    stopPlayback(clearNowPlaying: false)

    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = resolveSystemVoice(
      voiceId: voiceId,
      gender: gender,
      speechLanguage: speechLanguage
    )
    utterance.rate = mapLogicalRateToAvSpeech(rate)
    utterance.pitchMultiplier = Float(min(max(pitch, 0.75), 1.35))
    utterance.postUtteranceDelay = 0.08
    activeSystemUtteranceId = playbackId
    activeSystemUtterance = utterance
    if wasSynthesizerActive {
      // Allow AVSpeechSynthesizer teardown to complete cleanly before enqueuing
      // the next utterance when switching languages live.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
        guard let self = self,
              self.activeSystemUtterance === utterance else { return }
        self.synthesizer.speak(utterance)
      }
    } else {
      synthesizer.speak(utterance)
    }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    willSpeakRangeOfSpeechString characterRange: NSRange,
    utterance: AVSpeechUtterance
  ) {
    guard utterance === activeSystemUtterance,
          let id = activeSystemUtteranceId else { return }
    emit([
      "type": "wordRange",
      "playbackId": id,
      "location": characterRange.location,
      "length": characterRange.length,
    ])
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    didFinish utterance: AVSpeechUtterance
  ) {
    guard utterance === activeSystemUtterance,
          let id = activeSystemUtteranceId else { return }
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
    emit(["type": "completed", "playbackId": id])
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    didCancel utterance: AVSpeechUtterance
  ) {
    guard utterance === activeSystemUtterance else { return }
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
  }

  // MARK: - File Playback (Kokoro WAV & Cloud BYOK MP3/WAV)

  private func playAudioFile(playbackId: String, path: String, rate: Double) throws {
    activateAudioSession()
    configureRemoteCommandsIfNeeded()
    stopPlayback(clearNowPlaying: false)

    let url = URL(fileURLWithPath: path)
    let player = try AVAudioPlayer(contentsOf: url)
    player.delegate = self
    player.enableRate = true
    let clampedRate = Float(min(max(rate, 0.5), 2.0))
    player.rate = clampedRate
    guard player.prepareToPlay(), player.play() else {
      throw NSError(
        domain: "app.shutianxia.audiobook",
        code: -1,
        userInfo: [NSLocalizedDescriptionKey: "無法啟動音訊播放裝置。"]
      )
    }
    activeFilePlaybackId = playbackId
    audioPlayer = player
    syncNowPlayingMetrics(
      isPlaying: true,
      rate: Double(clampedRate),
      duration: player.duration,
      elapsed: player.currentTime
    )
  }

  private func queueNextAudioFile(playbackId: String, path: String, rate: Double) {
    let clampedRate = Float(min(max(rate, 0.5), 2.0))
    if queuedFilePlaybackId == playbackId &&
       queuedFilePath == path,
       let existing = queuedAudioPlayer {
      existing.rate = clampedRate
      return
    }
    queuedAudioPlayer?.delegate = nil
    queuedAudioPlayer?.stop()
    queuedAudioPlayer = nil
    queuedFilePlaybackId = playbackId
    queuedFilePath = path

    let url = URL(fileURLWithPath: path)
    queuePrepQueue.async { [weak self] in
      guard let nextPlayer = try? AVAudioPlayer(contentsOf: url) else {
        return
      }
      nextPlayer.enableRate = true
      nextPlayer.rate = clampedRate
      guard nextPlayer.prepareToPlay() else {
        return
      }
      DispatchQueue.main.async { [weak self] in
        guard let self = self,
              self.queuedFilePlaybackId == playbackId,
              self.queuedFilePath == path,
              self.audioPlayer != nil else {
          return
        }
        nextPlayer.delegate = self
        self.queuedAudioPlayer = nextPlayer
      }
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === audioPlayer,
          let id = activeFilePlaybackId else { return }
    if flag,
       let nextPlayer = queuedAudioPlayer,
       let nextId = queuedFilePlaybackId {
      queuedAudioPlayer = nil
      queuedFilePlaybackId = nil
      queuedFilePath = nil
      audioPlayer = nextPlayer
      activeFilePlaybackId = nextId
      if nextPlayer.play() {
        syncNowPlayingMetrics(
          isPlaying: true,
          rate: Double(nextPlayer.rate),
          duration: nextPlayer.duration,
          elapsed: nextPlayer.currentTime
        )
        emit([
          "type": "queuedStarted",
          "playbackId": nextId,
          "previousPlaybackId": id,
        ])
        return
      }
    }
    activeFilePlaybackId = nil
    audioPlayer = nil
    emit(["type": "completed", "playbackId": id, "success": flag])
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === audioPlayer else { return }
    activeFilePlaybackId = nil
    audioPlayer = nil
    queuedAudioPlayer?.delegate = nil
    queuedAudioPlayer = nil
    queuedFilePlaybackId = nil
    queuedFilePath = nil
    emit([
      "type": "error",
      "message": "音訊解碼失敗：\(error?.localizedDescription ?? "未知格式錯誤")",
    ])
  }

  private func syncNowPlayingMetrics(
    isPlaying: Bool,
    rate: Double,
    duration: Double?,
    elapsed: Double?
  ) {
    guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else {
      return
    }
    info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? rate : 0.0
    if let duration = duration, duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
    }
    if let elapsed = elapsed, elapsed >= 0 {
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  // MARK: - Playback Controls

  private func pausePlayback() {
    if synthesizer.isSpeaking {
      synthesizer.pauseSpeaking(at: .immediate)
    }
    if let player = audioPlayer, player.isPlaying {
      player.pause()
      syncNowPlayingMetrics(
        isPlaying: false,
        rate: Double(player.rate),
        duration: player.duration,
        elapsed: player.currentTime
      )
    }
  }

  private func resumePlayback(rate: Double?) -> Bool {
    activateAudioSession()
    if synthesizer.isPaused {
      return synthesizer.continueSpeaking()
    }
    if let player = audioPlayer {
      if let rate = rate {
        let clamped = Float(min(max(rate, 0.5), 2.0))
        player.rate = clamped
        queuedAudioPlayer?.rate = clamped
      }
      if !player.isPlaying {
        let ok = player.play()
        if ok {
          syncNowPlayingMetrics(
            isPlaying: true,
            rate: Double(player.rate),
            duration: player.duration,
            elapsed: player.currentTime
          )
        }
        return ok
      }
      return true
    }
    return false
  }

  private func applyRate(_ rate: Double) {
    let clamped = Float(min(max(rate, 0.5), 2.0))
    queuedAudioPlayer?.rate = clamped
    if let player = audioPlayer {
      player.rate = clamped
      syncNowPlayingMetrics(
        isPlaying: player.isPlaying,
        rate: Double(clamped),
        duration: player.duration,
        elapsed: player.currentTime
      )
    }
  }

  private func stopPlayback(clearNowPlaying: Bool) {
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
    activeFilePlaybackId = nil
    queuedFilePlaybackId = nil
    queuedFilePath = nil
    if let queued = queuedAudioPlayer {
      queued.delegate = nil
      queued.stop()
      queuedAudioPlayer = nil
    }
    if synthesizer.isSpeaking || synthesizer.isPaused {
      synthesizer.stopSpeaking(at: .immediate)
    }
    if let player = audioPlayer {
      player.delegate = nil
      player.stop()
      audioPlayer = nil
    }
    if clearNowPlaying {
      audioSessionActive = false
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
  }
}
