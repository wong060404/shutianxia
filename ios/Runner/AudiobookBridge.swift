import AVFoundation
import Flutter
import MediaPlayer
import UIKit

/// Native iOS audiobook engine bridging:
/// - `AVAudioSession` background playback + interruption / headphone-unplug handling
/// - `AVSpeechSynthesizer` zero-download Chinese speech synthesis with live word offsets,
///   expressive pitch, volume, and pre/post utterance cadence delays
/// - `AVAudioEngine` + `AVAudioPlayerNode` + `AVAudioUnitTimePitch` real-time
///   pitch-shifted, variable-rate, pause-scheduled playback (with automatic
///   `AVAudioPlayer` fallback if engine startup ever fails)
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
    let pitchCents: Double
    let gainDb: Double
    let leadPauseMs: Int
    let trailPauseMs: Int
  }

  private let synthesizer = AVSpeechSynthesizer()

  // Primary AVAudioEngine + TimePitch graph for expressive neural/cloud clips.
  // A dedicated preMixer upsamples 22.05/24 kHz TTS clips to 48 kHz BEFORE
  // AVAudioUnitTimePitch so FFT phase-vocoder frames stay short (~42 ms instead
  // of ~93 ms), eliminating hollow/echoey room artifacts on speech.
  private let audioEngine = AVAudioEngine()
  private let playerNode = AVAudioPlayerNode()
  private let preMixer = AVAudioMixerNode()
  private let timePitch = AVAudioUnitTimePitch()
  private var engineGraphAttached = false
  private var connectedFormat: AVAudioFormat?
  private var engineModeActive = false
  private var enginePaused = false
  private var engineGeneration: Int = 0
  private var activeEngineClipDuration: Double = 0
  private var activeEngineClipStartedAt: Date?
  private var activeEngineRate: Double = 1.0
  private var preparedNextClip: PreparedEngineClip?

  // Proven AVAudioPlayer fallback path if AVAudioEngine fails to start.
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
      let pitchCents = (args["pitchCents"] as? NSNumber)?.doubleValue ?? 0.0
      let gainDb = (args["gainDb"] as? NSNumber)?.doubleValue ?? 0.0
      let leadPauseMs = (args["leadPauseMs"] as? NSNumber)?.intValue ?? 0
      let trailPauseMs = (args["trailPauseMs"] as? NSNumber)?.intValue ?? 0
      do {
        try playAudioFile(
          playbackId: playbackId,
          path: path,
          rate: rate,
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
      let pitchCents = (args["pitchCents"] as? NSNumber)?.doubleValue ?? 0.0
      let gainDb = (args["gainDb"] as? NSNumber)?.doubleValue ?? 0.0
      let leadPauseMs = (args["leadPauseMs"] as? NSNumber)?.intValue ?? 0
      let trailPauseMs = (args["trailPauseMs"] as? NSNumber)?.intValue ?? 0
      queueNextAudioFile(
        playbackId: playbackId,
        path: path,
        rate: rate,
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

  @objc private func handleEngineConfigChange(_ notification: Notification) {
    // Hardware route/sample-rate changed; mark format stale so next start/resume reconnects cleanly.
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

  // MARK: - Expressive File Playback (AVAudioEngine + TimePitch with AVAudioPlayer Fallback)

  private func ensureEngineGraph(for format: AVAudioFormat) throws {
    if !engineGraphAttached {
      audioEngine.attach(playerNode)
      audioEngine.attach(preMixer)
      audioEngine.attach(timePitch)
      // Lower overlap (4.0 vs default 8.0) keeps consonant transients tight
      // and avoids phase-vocoder room/echo smearing on human speech.
      timePitch.overlap = 4.0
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
      audioEngine.disconnectNodeOutput(preMixer)
      audioEngine.disconnectNodeOutput(timePitch)
      // Upsample 22.05/24 kHz TTS to 48 kHz before AVAudioUnitTimePitch so its
      // fixed-sample FFT window stays ~2.2x shorter in milliseconds (no slapback echo).
      let hiResRate = max(format.sampleRate, 48000.0)
      let hiResFormat = AVAudioFormat(
        standardFormatWithSampleRate: hiResRate,
        channels: format.channelCount
      ) ?? format
      audioEngine.connect(playerNode, to: preMixer, format: format)
      audioEngine.connect(preMixer, to: timePitch, format: hiResFormat)
      audioEngine.connect(timePitch, to: audioEngine.mainMixerNode, format: hiResFormat)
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
    // Never boost above 0.0 dB (1.0 linear) because neural WAVs are already
    // mastered to -0.5 dBFS; keeping <= 1.0 prevents harsh DAC peak clipping.
    let clamped = min(max(gainDb, -6.0), 0.0)
    return Float(pow(10.0, clamped / 20.0))
  }

  private func updateTimePitch(rate: Float, pitchCents: Float) {
    timePitch.rate = rate
    timePitch.pitch = pitchCents
    // True bypass when pitch is 0 and rate is 1.0x gives narrator & neutral
    // lines 100% bit-clean PCM audio with zero phase-vocoder coloration.
    let needsProcessing = abs(pitchCents) >= 1.0 || abs(rate - 1.0) >= 0.005
    timePitch.bypass = !needsProcessing
  }

  private func scheduleClipOnEngine(_ clip: PreparedEngineClip) throws {
    let format = clip.audioFile.processingFormat
    try ensureEngineGraph(for: format)

    engineGeneration += 1
    let gen = engineGeneration

    playerNode.stop()
    let clampedRate = Float(min(max(clip.rate, 0.5), 2.0))
    let clampedPitch = Float(min(max(clip.pitchCents, -180.0), 180.0))
    updateTimePitch(rate: clampedRate, pitchCents: clampedPitch)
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
    activeEngineRate = Double(clampedRate)
    let fileDuration = Double(clip.audioFile.length) / max(format.sampleRate, 1.0)
    activeEngineClipDuration = fileDuration
    activeEngineClipStartedAt = Date()

    syncNowPlayingMetrics(
      isPlaying: true,
      rate: Double(clampedRate),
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
        try scheduleClipOnEngine(next)
        emit([
          "type": "queuedStarted",
          "playbackId": next.playbackId,
          "previousPlaybackId": playbackId,
        ])
        return
      } catch {
        // If engine transition failed unexpectedly, emit completed so Dart retries cleanly.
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
    pitchCents: Double,
    gainDb: Double,
    leadPauseMs: Int,
    trailPauseMs: Int
  ) throws {
    activateAudioSession()
    configureRemoteCommandsIfNeeded()
    stopPlayback(clearNowPlaying: false)

    let url = URL(fileURLWithPath: path)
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
        pitchCents: pitchCents,
        gainDb: gainDb,
        leadPauseMs: leadPauseMs,
        trailPauseMs: trailPauseMs
      )
      try scheduleClipOnEngine(clip)
      return
    } catch {
      // Automatic fallback to proven AVAudioPlayer if AVAudioEngine fails.
      teardownEnginePlayback()
      try playAudioFileFallback(
        playbackId: playbackId,
        url: url,
        rate: rate,
        gainDb: gainDb
      )
    }
  }

  private func playAudioFileFallback(
    playbackId: String,
    url: URL,
    rate: Double,
    gainDb: Double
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
    pitchCents: Double,
    gainDb: Double,
    leadPauseMs: Int,
    trailPauseMs: Int
  ) {
    let clampedRate = Float(min(max(rate, 0.5), 2.0))
    if engineModeActive {
      if let existing = preparedNextClip,
         existing.playbackId == playbackId,
         existing.path == path {
        preparedNextClip = PreparedEngineClip(
          playbackId: playbackId,
          path: path,
          audioFile: existing.audioFile,
          rate: rate,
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

    // Fallback AVAudioPlayer pre-queueing path.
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
      if let rate = rate {
        let clamped = Float(min(max(rate, 0.5), 2.0))
        updateTimePitch(rate: clamped, pitchCents: timePitch.pitch)
        activeEngineRate = Double(clamped)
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
      updateTimePitch(rate: clamped, pitchCents: timePitch.pitch)
      activeEngineRate = Double(clamped)
      syncNowPlayingMetrics(
        isPlaying: playerNode.isPlaying,
        rate: Double(clamped),
        duration: activeEngineClipDuration,
        elapsed: nil
      )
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
    activeSystemUtteranceId = nil
    activeSystemUtterance = nil
    activeFilePlaybackId = nil
    queuedFilePlaybackId = nil
    queuedFilePath = nil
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
