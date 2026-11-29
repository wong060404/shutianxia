import AVFoundation
import Flutter
import MediaPlayer
import UIKit

/// Native iOS audiobook engine bridging:
/// - `AVAudioSession` background playback + interruption / headphone-unplug handling
/// - `AVSpeechSynthesizer` zero-download Chinese speech synthesis with live word offsets,
///   expressive pitch, volume, and pre/post utterance cadence delays
/// - Zero-FFT, studio-clean local WAV/MP3 playback:
///   - At standard 1.0x user speed: `AVAudioEngine` -> `AVAudioPlayerNode` ->
///     `AVAudioUnitVarispeed` -> `mainMixerNode` (pure polynomial resampling with
///     true bypass on neutral narration and sample-accurate silence buffers —
///     ZERO FFT phase-vocoder room echo or metallic ringing!)
///   - At custom user speeds (!= 1.0x): `AVAudioPlayer` (`enableRate = true`,
///     Apple's native time-domain WSOLA voice scaler — ZERO FFT room echo!)
///     with clean cadence pause scheduling.
/// - `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` for Lock Screen & AirPods controls
final class AudiobookBridge: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate, FlutterStreamHandler {
  static let methodChannelName = "app.shutianxia/audiobook"
  static let eventChannelName = "app.shutianxia/audiobook_events"

  private static var shared: AudiobookBridge?

  private struct PreparedEngineClip {
    let playbackId: String
    let path: String
    let audioFile: AVAudioFile
    let rate: Double
    let userRate: Double
    let pitchCents: Double
    let gainDb: Double
    let leadPauseMs: Int
    let trailPauseMs: Int
  }

  private let synthesizer = AVSpeechSynthesizer()

  // FFT-free AVAudioEngine + AVAudioUnitVarispeed graph for 1.0x playback.
  // Never uses AVAudioUnitTimePitch (which applies an FFT phase vocoder that
  // makes dry Chinese speech sound hollow/echoey like a poor microphone).
  private let audioEngine = AVAudioEngine()
  private let playerNode = AVAudioPlayerNode()
  private let varispeed = AVAudioUnitVarispeed()
  private var engineGraphAttached = false
  private var connectedFormat: AVAudioFormat?
  private var engineModeActive = false
  private var enginePaused = false
  private var engineGeneration: Int = 0
  private var activeEngineClipDuration: Double = 0
  private var activeEngineClipStartedAt: Date?
  private var activeEngineRate: Double = 1.0
  private var preparedNextClip: PreparedEngineClip?

  // Native time-domain WSOLA AVAudioPlayer path for custom speeds (!= 1.0x)
  // and automatic fallback if AVAudioEngine fails to start.
  private var audioPlayer: AVAudioPlayer?
  private var queuedAudioPlayer: AVAudioPlayer?
  private var activeFallbackTrailPauseMs: Int = 0
  private var queuedFallbackLeadPauseMs: Int = 0
  private var queuedFallbackTrailPauseMs: Int = 0
  private var fallbackPauseWorkItem: DispatchWorkItem?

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
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleEngineConfigChange(_:)),
      name: .AVAudioEngineConfigurationChange,
      object: audioEngine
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
      let gainDb = (args["gainDb"] as? NSNumber)?.doubleValue ?? 0.0
      let leadPauseMs = (args["leadPauseMs"] as? NSNumber)?.intValue ?? 0
      let trailPauseMs = (args["trailPauseMs"] as? NSNumber)?.intValue ?? 0
      speakSystemText(
        playbackId: playbackId,
        text: text,
        voiceId: voiceId,
        gender: gender,
        speechLanguage: speechLanguage,
        rate: rate,
        pitch: pitch,
        gainDb: gainDb,
        leadPauseMs: leadPauseMs,
        trailPauseMs: trailPauseMs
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
      let userRate = (args["userRate"] as? NSNumber)?.doubleValue ?? rate
      let pitchCents = (args["pitchCents"] as? NSNumber)?.doubleValue ?? 0.0
      let gainDb = (args["gainDb"] as? NSNumber)?.doubleValue ?? 0.0
      let leadPauseMs = (args["leadPauseMs"] as? NSNumber)?.intValue ?? 0
      let trailPauseMs = (args["trailPauseMs"] as? NSNumber)?.intValue ?? 0
      do {
        try playAudioFile(
          playbackId: playbackId,
          path: path,
          rate: rate,
          userRate: userRate,
          pitchCents: pitchCents,
          gainDb: gainDb,
          leadPauseMs: leadPauseMs,
          trailPauseMs: trailPauseMs
        )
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
      let userRate = (args["userRate"] as? NSNumber)?.doubleValue ?? rate
      let pitchCents = (args["pitchCents"] as? NSNumber)?.doubleValue ?? 0.0
      let gainDb = (args["gainDb"] as? NSNumber)?.doubleValue ?? 0.0
      let leadPauseMs = (args["leadPauseMs"] as? NSNumber)?.intValue ?? 0
      let trailPauseMs = (args["trailPauseMs"] as? NSNumber)?.intValue ?? 0
      queueNextAudioFile(
        playbackId: playbackId,
        path: path,
        rate: rate,
        userRate: userRate,
        pitchCents: pitchCents,
        gainDb: gainDb,
        leadPauseMs: leadPauseMs,
        trailPauseMs: trailPauseMs
      )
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

  @objc private func handleEngineConfigChange(_ notification: Notification) {
    connectedFormat = nil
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
    pitch: Double,
    gainDb: Double,
    leadPauseMs: Int,
    trailPauseMs: Int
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
    let linearVol = pow(10.0, min(max(gainDb, -6.0), 0.0) / 20.0)
    utterance.volume = Float(min(max(linearVol, 0.45), 1.0))
    utterance.preUtteranceDelay = max(0.0, Double(min(leadPauseMs, 1500)) / 1000.0)
    utterance.postUtteranceDelay = trailPauseMs > 0
      ? Double(min(trailPauseMs, 2000)) / 1000.0
      : 0.08
    activeSystemUtteranceId = playbackId
    activeSystemUtterance = utterance
    if wasSynthesizerActive {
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

  // MARK: - Studio-Clean File Playback (AVAudioEngine + Varispeed at 1.0x, WSOLA AVAudioPlayer at custom speeds)

  private func shouldUseVarispeedEngine(userRate: Double) -> Bool {
    return abs(userRate - 1.0) < 0.01
  }

  private func ensureEngineGraph(for format: AVAudioFormat) throws {
    if !engineGraphAttached {
      audioEngine.attach(playerNode)
      audioEngine.attach(varispeed)
      engineGraphAttached = true
    }
    let formatChanged = connectedFormat == nil
      || connectedFormat!.sampleRate != format.sampleRate
      || connectedFormat!.channelCount != format.channelCount
    if formatChanged {
      if audioEngine.isRunning {
        playerNode.stop()
        audioEngine.stop()
      }
      audioEngine.disconnectNodeOutput(playerNode)
      audioEngine.disconnectNodeOutput(varispeed)
      // Direct playerNode -> varispeed -> mainMixerNode (ZERO FFT phase vocoder).
      audioEngine.connect(playerNode, to: varispeed, format: format)
      audioEngine.connect(varispeed, to: audioEngine.mainMixerNode, format: format)
      connectedFormat = format
    }
    if !audioEngine.isRunning {
      audioEngine.prepare()
      try audioEngine.start()
    }
  }

  private func makeSilenceBuffer(format: AVAudioFormat, durationMs: Int) -> AVAudioPCMBuffer? {
    let clampedMs = min(max(durationMs, 0), 2000)
    guard clampedMs > 0 else { return nil }
    let frameCount = AVAudioFrameCount(format.sampleRate * (Double(clampedMs) / 1000.0))
    guard frameCount > 0,
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
      return nil
    }
    buffer.frameLength = frameCount
    if let floatChannels = buffer.floatChannelData {
      let chCount = Int(format.channelCount)
      let byteCount = Int(frameCount) * MemoryLayout<Float>.size
      for ch in 0..<chCount {
        memset(floatChannels[ch], 0, byteCount)
      }
    }
    return buffer
  }

  private func linearGain(forDb gainDb: Double) -> Float {
    let clamped = min(max(gainDb, -6.0), 0.0)
    return Float(pow(10.0, clamped / 20.0))
  }

  /// Computes a pure-resampling varispeed factor in [0.92, 1.08] from expressive
  /// pitchCents / rateMul. Zero FFT means zero metallic or hollow room echo.
  private func computeVarispeedRate(pitchCents: Double, rateMul: Double) -> Float {
    let clampedCents = min(max(pitchCents, -140.0), 140.0)
    if abs(clampedCents) >= 1.0 {
      let fromPitch = pow(2.0, clampedCents / 1200.0)
      return Float(min(max(fromPitch, 0.92), 1.08))
    }
    if abs(rateMul - 1.0) >= 0.005 {
      return Float(min(max(rateMul, 0.94), 1.06))
    }
    return 1.0
  }

  private func scheduleClipOnEngine(_ clip: PreparedEngineClip) throws {
    let format = clip.audioFile.processingFormat
    try ensureEngineGraph(for: format)

    engineGeneration += 1
    let gen = engineGeneration

    playerNode.stop()
    let vsRate = computeVarispeedRate(pitchCents: clip.pitchCents, rateMul: clip.rate)
    varispeed.rate = vsRate
    // True bypass for all neutral narration -> 100% untouched bit-clean PCM.
    varispeed.bypass = abs(vsRate - 1.0) < 0.002
    playerNode.volume = linearGain(forDb: clip.gainDb)

    let hasTrail = clip.trailPauseMs > 0
    if let leadBuffer = makeSilenceBuffer(format: format, durationMs: clip.leadPauseMs) {
      playerNode.scheduleBuffer(leadBuffer, at: nil, options: [])
    }

    if hasTrail, let trailBuffer = makeSilenceBuffer(format: format, durationMs: clip.trailPauseMs) {
      playerNode.scheduleFile(clip.audioFile, at: nil)
      playerNode.scheduleBuffer(
        trailBuffer,
        at: nil,
        options: [],
        completionCallbackType: .dataPlayedBack
      ) { [weak self] _ in
        DispatchQueue.main.async {
          self?.handleEngineClipFinished(playbackId: clip.playbackId, generation: gen)
        }
      }
    } else {
      playerNode.scheduleFile(
        clip.audioFile,
        at: nil,
        completionCallbackType: .dataPlayedBack
      ) { [weak self] _ in
        DispatchQueue.main.async {
          self?.handleEngineClipFinished(playbackId: clip.playbackId, generation: gen)
        }
      }
    }

    playerNode.play()
    engineModeActive = true
    enginePaused = false
    activeFilePlaybackId = clip.playbackId
    activeEngineRate = Double(vsRate)
    let fileDuration = Double(clip.audioFile.length) / max(format.sampleRate, 1.0)
    activeEngineClipDuration = fileDuration
    activeEngineClipStartedAt = Date()

    syncNowPlayingMetrics(
      isPlaying: true,
      rate: Double(vsRate),
      duration: fileDuration,
      elapsed: 0.0
    )
  }

  private func handleEngineClipFinished(playbackId: String, generation: Int) {
    guard engineModeActive,
          generation == engineGeneration,
          activeFilePlaybackId == playbackId else {
      return
    }
    if let next = preparedNextClip, next.playbackId == queuedFilePlaybackId {
      preparedNextClip = nil
      queuedFilePlaybackId = nil
      queuedFilePath = nil
      do {
        if shouldUseVarispeedEngine(userRate: next.userRate) {
          try scheduleClipOnEngine(next)
          emit([
            "type": "queuedStarted",
            "playbackId": next.playbackId,
            "previousPlaybackId": playbackId,
          ])
          return
        }
      } catch {
        // Fall through to completed so Dart retries cleanly.
      }
    }
    engineModeActive = false
    enginePaused = false
    activeFilePlaybackId = nil
    emit(["type": "completed", "playbackId": playbackId, "success": true])
  }

  private func playAudioFile(
    playbackId: String,
    path: String,
    rate: Double,
    userRate: Double,
    pitchCents: Double,
    gainDb: Double,
    leadPauseMs: Int,
    trailPauseMs: Int
  ) throws {
    activateAudioSession()
    configureRemoteCommandsIfNeeded()
    stopPlayback(clearNowPlaying: false)

    let url = URL(fileURLWithPath: path)
    if shouldUseVarispeedEngine(userRate: userRate) {
      do {
        let audioFile = try AVAudioFile(forReading: url)
        guard audioFile.length > 0 else {
          throw NSError(
            domain: "app.shutianxia.audiobook",
            code: -2,
            userInfo: [NSLocalizedDescriptionKey: "空白音訊檔案。"]
          )
        }
        let clip = PreparedEngineClip(
          playbackId: playbackId,
          path: path,
          audioFile: audioFile,
          rate: rate,
          userRate: userRate,
          pitchCents: pitchCents,
          gainDb: gainDb,
          leadPauseMs: leadPauseMs,
          trailPauseMs: trailPauseMs
        )
        try scheduleClipOnEngine(clip)
        return
      } catch {
        teardownEnginePlayback()
      }
    }

    // Custom user playback speed (!= 1.0x) or fallback: Apple's native
    // time-domain WSOLA AVAudioPlayer (clean voice scaling, zero FFT echo).
    try playAudioFileFallback(
      playbackId: playbackId,
      url: url,
      rate: rate,
      gainDb: gainDb,
      trailPauseMs: trailPauseMs
    )
  }

  private func playAudioFileFallback(
    playbackId: String,
    url: URL,
    rate: Double,
    gainDb: Double,
    trailPauseMs: Int
  ) throws {
    let player = try AVAudioPlayer(contentsOf: url)
    player.delegate = self
    player.enableRate = true
    let clampedRate = Float(min(max(rate, 0.5), 2.0))
    player.rate = clampedRate
    player.volume = min(linearGain(forDb: gainDb), 1.0)
    guard player.prepareToPlay(), player.play() else {
      throw NSError(
        domain: "app.shutianxia.audiobook",
        code: -1,
        userInfo: [NSLocalizedDescriptionKey: "無法啟動音訊播放裝置。"]
      )
    }
    engineModeActive = false
    activeFilePlaybackId = playbackId
    activeFallbackTrailPauseMs = min(max(trailPauseMs, 0), 1500)
    audioPlayer = player
    syncNowPlayingMetrics(
      isPlaying: true,
      rate: Double(clampedRate),
      duration: player.duration,
      elapsed: player.currentTime
    )
  }

  private func queueNextAudioFile(
    playbackId: String,
    path: String,
    rate: Double,
    userRate: Double,
    pitchCents: Double,
    gainDb: Double,
    leadPauseMs: Int,
    trailPauseMs: Int
  ) {
    let clampedRate = Float(min(max(rate, 0.5), 2.0))
    if engineModeActive && shouldUseVarispeedEngine(userRate: userRate) {
      if let existing = preparedNextClip,
         existing.playbackId == playbackId,
         existing.path == path {
        preparedNextClip = PreparedEngineClip(
          playbackId: playbackId,
          path: path,
          audioFile: existing.audioFile,
          rate: rate,
          userRate: userRate,
          pitchCents: pitchCents,
          gainDb: gainDb,
          leadPauseMs: leadPauseMs,
          trailPauseMs: trailPauseMs
        )
        return
      }
      preparedNextClip = nil
      queuedFilePlaybackId = playbackId
      queuedFilePath = path
      let url = URL(fileURLWithPath: path)
      queuePrepQueue.async { [weak self] in
        guard let nextFile = try? AVAudioFile(forReading: url), nextFile.length > 0 else {
          return
        }
        let prepared = PreparedEngineClip(
          playbackId: playbackId,
          path: path,
          audioFile: nextFile,
          rate: rate,
          userRate: userRate,
          pitchCents: pitchCents,
          gainDb: gainDb,
          leadPauseMs: leadPauseMs,
          trailPauseMs: trailPauseMs
        )
        DispatchQueue.main.async { [weak self] in
          guard let self = self,
                self.engineModeActive,
                self.queuedFilePlaybackId == playbackId,
                self.queuedFilePath == path else {
            return
          }
          self.preparedNextClip = prepared
        }
      }
      return
    }

    // AVAudioPlayer WSOLA pre-queueing path.
    if queuedFilePlaybackId == playbackId &&
       queuedFilePath == path,
       let existing = queuedAudioPlayer {
      existing.rate = clampedRate
      queuedFallbackLeadPauseMs = min(max(leadPauseMs, 0), 1000)
      queuedFallbackTrailPauseMs = min(max(trailPauseMs, 0), 1500)
      return
    }
    queuedAudioPlayer?.delegate = nil
    queuedAudioPlayer?.stop()
    queuedAudioPlayer = nil
    queuedFilePlaybackId = playbackId
    queuedFilePath = path
    queuedFallbackLeadPauseMs = min(max(leadPauseMs, 0), 1000)
    queuedFallbackTrailPauseMs = min(max(trailPauseMs, 0), 1500)

    let url = URL(fileURLWithPath: path)
    queuePrepQueue.async { [weak self] in
      guard let nextPlayer = try? AVAudioPlayer(contentsOf: url) else {
        return
      }
      nextPlayer.enableRate = true
      nextPlayer.rate = clampedRate
      nextPlayer.volume = min(self?.linearGain(forDb: gainDb) ?? 1.0, 1.0)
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
    let pauseMs = flag ? activeFallbackTrailPauseMs : 0
    if flag,
       let nextPlayer = queuedAudioPlayer,
       let nextId = queuedFilePlaybackId {
      let totalPauseMs = min(pauseMs + queuedFallbackLeadPauseMs, 1500)
      let nextTrailMs = queuedFallbackTrailPauseMs
      queuedAudioPlayer = nil
      queuedFilePlaybackId = nil
      queuedFilePath = nil
      queuedFallbackLeadPauseMs = 0
      queuedFallbackTrailPauseMs = 0

      let startNext = { [weak self] in
        guard let self = self, self.activeFilePlaybackId == id else { return }
        self.audioPlayer = nextPlayer
        self.activeFilePlaybackId = nextId
        self.activeFallbackTrailPauseMs = nextTrailMs
        if nextPlayer.play() {
          self.syncNowPlayingMetrics(
            isPlaying: true,
            rate: Double(nextPlayer.rate),
            duration: nextPlayer.duration,
            elapsed: nextPlayer.currentTime
          )
          self.emit([
            "type": "queuedStarted",
            "playbackId": nextId,
            "previousPlaybackId": id,
          ])
        } else {
          self.activeFilePlaybackId = nil
          self.audioPlayer = nil
          self.emit(["type": "completed", "playbackId": id, "success": true])
        }
      }

      if totalPauseMs > 20 {
        fallbackPauseWorkItem?.cancel()
        let work = DispatchWorkItem(block: startNext)
        fallbackPauseWorkItem = work
        DispatchQueue.main.asyncAfter(
          deadline: .now() + Double(totalPauseMs) / 1000.0,
          execute: work
        )
      } else {
        startNext()
      }
      return
    }

    activeFilePlaybackId = nil
    audioPlayer = nil
    if pauseMs > 20 {
      fallbackPauseWorkItem?.cancel()
      let work = DispatchWorkItem { [weak self] in
        self?.emit(["type": "completed", "playbackId": id, "success": flag])
      }
      fallbackPauseWorkItem = work
      DispatchQueue.main.asyncAfter(
        deadline: .now() + Double(pauseMs) / 1000.0,
        execute: work
      )
    } else {
      emit(["type": "completed", "playbackId": id, "success": flag])
    }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === audioPlayer else { return }
    fallbackPauseWorkItem?.cancel()
    fallbackPauseWorkItem = nil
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

  private func teardownEnginePlayback() {
    engineGeneration += 1
    preparedNextClip = nil
    if engineGraphAttached {
      playerNode.stop()
    }
    engineModeActive = false
    enginePaused = false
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
    fallbackPauseWorkItem?.cancel()
    fallbackPauseWorkItem = nil
    if synthesizer.isSpeaking {
      synthesizer.pauseSpeaking(at: .immediate)
    }
    if engineModeActive && playerNode.isPlaying {
      playerNode.pause()
      enginePaused = true
      let elapsed = activeEngineClipStartedAt.map { Date().timeIntervalSince($0) * activeEngineRate } ?? 0
      syncNowPlayingMetrics(
        isPlaying: false,
        rate: activeEngineRate,
        duration: activeEngineClipDuration,
        elapsed: min(elapsed, activeEngineClipDuration)
      )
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
    if engineModeActive {
      guard connectedFormat != nil else {
        teardownEnginePlayback()
        return false
      }
      if !audioEngine.isRunning {
        do {
          try audioEngine.start()
        } catch {
          teardownEnginePlayback()
          return false
        }
      }
      if !playerNode.isPlaying {
        playerNode.play()
        enginePaused = false
        syncNowPlayingMetrics(
          isPlaying: true,
          rate: activeEngineRate,
          duration: activeEngineClipDuration,
          elapsed: nil
        )
      }
      return true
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
    if engineModeActive {
      // Never chipmunk-shift varispeed for global speed changes; the next
      // segment seamlessly switches to WSOLA AVAudioPlayer at the new rate.
      return
    }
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
    fallbackPauseWorkItem?.cancel()
    fallbackPauseWorkItem = nil
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
    activeFilePlaybackId = nil
    queuedFilePlaybackId = nil
    queuedFilePath = nil
    activeFallbackTrailPauseMs = 0
    queuedFallbackLeadPauseMs = 0
    queuedFallbackTrailPauseMs = 0
    teardownEnginePlayback()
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
      if audioEngine.isRunning {
        audioEngine.stop()
      }
      audioSessionActive = false
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
  }
}
