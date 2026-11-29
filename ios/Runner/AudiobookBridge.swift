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
  private var eventSink: FlutterEventSink?
  private var remoteCommandsConfigured = false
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
    case "pause":
      pausePlayback()
      result(true)
    case "resume":
      let rate = ((call.arguments as? [String: Any])?["rate"] as? NSNumber)?.doubleValue
      resumePlayback(rate: rate)
      result(true)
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
    do {
      try session.setCategory(
        .playback,
        mode: .spokenAudio,
        options: [.allowBluetoothA2DP, .allowAirPlay]
      )
      try session.setActive(true)
    } catch {
      emit(["type": "error", "message": "音訊工作階段啟動失敗：\(error.localizedDescription)"])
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
    let allZhVoices = AVSpeechSynthesisVoice.speechVoices().filter {
      let lower = $0.language.lowercased()
      return lower.hasPrefix("zh") || lower.hasPrefix("yue")
    }
    // Strictly isolate dialects so Mandarin and Cantonese never cross-fallback
    // when the iOS device language differs from the user's chosen speech dialect.
    let dialectVoices = allZhVoices.filter {
      Self.isCantoneseLocale($0.language) == wantCantonese
    }
    let targetGender: AVSpeechSynthesisVoiceGender?
    if gender == "female" {
      targetGender = .female
    } else if gender == "male" {
      targetGender = .male
    } else {
      targetGender = nil
    }
    let matching = dialectVoices.filter { v in
      if let g = targetGender {
        return v.gender == g
      }
      return true
    }.sorted { lhs, rhs in
      if lhs.quality != rhs.quality {
        return lhs.quality.rawValue > rhs.quality.rawValue
      }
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
      return lhs.language < rhs.language
    }
    if let best = matching.first ?? dialectVoices.first {
      return best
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
    synthesizer.speak(utterance)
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
    player.rate = Float(min(max(rate, 0.5), 2.0))
    player.prepareToPlay()
    activeFilePlaybackId = playbackId
    audioPlayer = player
    player.play()
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === audioPlayer,
          let id = activeFilePlaybackId else { return }
    activeFilePlaybackId = nil
    audioPlayer = nil
    emit(["type": "completed", "playbackId": id, "success": flag])
  }

  // MARK: - Playback Controls

  private func pausePlayback() {
    if synthesizer.isSpeaking {
      synthesizer.pauseSpeaking(at: .immediate)
    }
    if let player = audioPlayer, player.isPlaying {
      player.pause()
    }
  }

  private func resumePlayback(rate: Double?) {
    activateAudioSession()
    if synthesizer.isPaused {
      synthesizer.continueSpeaking()
    } else if let player = audioPlayer, !player.isPlaying {
      if let rate = rate {
        player.rate = Float(min(max(rate, 0.5), 2.0))
      }
      player.play()
    }
  }

  private func applyRate(_ rate: Double) {
    if let player = audioPlayer {
      player.rate = Float(min(max(rate, 0.5), 2.0))
    }
  }

  private func stopPlayback(clearNowPlaying: Bool) {
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
    activeFilePlaybackId = nil
    if synthesizer.isSpeaking || synthesizer.isPaused {
      synthesizer.stopSpeaking(at: .immediate)
    }
    if let player = audioPlayer {
      player.delegate = nil
      player.stop()
      audioPlayer = nil
    }
    if clearNowPlaying {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
  }
}
