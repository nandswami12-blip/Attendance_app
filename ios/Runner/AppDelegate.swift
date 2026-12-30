import AVFoundation
import CoreImage
import Flutter
import LocalAuthentication
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioRecorder: AVAudioRecorder?
  private var currentRecordPath: String?
  private var audioPlayer: AVPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()

    FlutterMethodChannel(name: "mandal/device_settings", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "isIgnoringBatteryOptimizations":
          result(true)
        case "requestIgnoreBatteryOptimizations":
          result(true)
        case "openAppNotificationSettings":
          DispatchQueue.main.async {
            let targetUrlString: String
            if #available(iOS 16.0, *) {
              targetUrlString = UIApplication.openNotificationSettingsURLString
            } else {
              targetUrlString = UIApplication.openSettingsURLString
            }
            if let url = URL(string: targetUrlString), UIApplication.shared.canOpenURL(url) {
              UIApplication.shared.open(url, options: [:]) { success in
                result(success)
              }
            } else {
              result(false)
            }
          }
        case "authenticateBiometric":
          let args = call.arguments as? [String: Any]
          let subtitle = (args?["subtitle"] as? String) ?? "Unlock with Face ID, Touch ID, or Passcode"
          self?.authenticateBiometric(reason: subtitle, result: result)
        default:
          result(FlutterMethodNotImplemented)
        }
      }

    FlutterMethodChannel(name: "mandal/voice_note", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "startRecording":
          self?.startVoiceRecording(result: result)
        case "stopRecording":
          self?.stopVoiceRecording(result: result)
        case "playAudioUrl":
          let args = call.arguments as? [String: Any]
          let url = (args?["url"] as? String) ?? ""
          self?.playAudioFromUrl(url, result: result)
        case "stopAudio":
          self?.audioPlayer?.pause()
          self?.audioPlayer = nil
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }

    FlutterMethodChannel(name: "mandal/photo_processor", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        if call.method == "processProfilePhoto" {
          let args = call.arguments as? [String: Any]
          guard let typed = args?["bytes"] as? FlutterStandardTypedData, !typed.data.isEmpty else {
            result(args?["bytes"])
            return
          }
          let rawData = typed.data
          DispatchQueue.global(qos: .userInitiated).async {
            let processed = self?.processProfilePhotoData(rawData) ?? rawData
            DispatchQueue.main.async {
              result(FlutterStandardTypedData(bytes: processed))
            }
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func authenticateBiometric(reason: String, result: @escaping FlutterResult) {
    let context = LAContext()
    var authError: NSError?
    if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) {
      result(true)
      return
    }
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
      DispatchQueue.main.async {
        result(success)
      }
    }
  }

  private func startVoiceRecording(result: @escaping FlutterResult) {
    let session = AVAudioSession.sharedInstance()
    session.requestRecordPermission { [weak self] granted in
      DispatchQueue.main.async {
        guard let self = self, granted else {
          result(nil)
          return
        }
        do {
          self.audioRecorder?.stop()
          self.audioRecorder = nil

          try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
          try session.setActive(true)

          let fileName = "voice_\(Int(Date().timeIntervalSince1970 * 1000)).m4a"
          let outUrl = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
          let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 22050,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64000,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
          ]
          let recorder = try AVAudioRecorder(url: outUrl, settings: settings)
          recorder.prepareToRecord()
          if recorder.record() {
            self.audioRecorder = recorder
            self.currentRecordPath = outUrl.path
            result(outUrl.path)
          } else {
            self.currentRecordPath = nil
            result(nil)
          }
        } catch {
          self.currentRecordPath = nil
          result(nil)
        }
      }
    }
  }

  private func stopVoiceRecording(result: @escaping FlutterResult) {
    audioRecorder?.stop()
    audioRecorder = nil
    let path = currentRecordPath
    currentRecordPath = nil
    result(path)
  }

  private func playAudioFromUrl(_ urlString: String, result: @escaping FlutterResult) {
    guard let url = URL(string: urlString), !urlString.isEmpty else {
      result(false)
      return
    }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default)
      try session.setActive(true)
      audioPlayer?.pause()
      let player = AVPlayer(url: url)
      audioPlayer = player
      player.play()
      result(true)
    } catch {
      result(false)
    }
  }

  private func processProfilePhotoData(_ data: Data) -> Data {
    guard let original = UIImage(data: data) else { return data }

    // Normalize orientation
    let rendererFormat = UIGraphicsImageRendererFormat()
    rendererFormat.scale = 1.0
    let normalized = UIGraphicsImageRenderer(size: original.size, format: rendererFormat).image { _ in
      original.draw(in: CGRect(origin: .zero, size: original.size))
    }

    guard let cgImage = normalized.cgImage else { return data }
    let w = cgImage.width
    let h = cgImage.height
    let cropSide = min(w, h)
    var left = (w - cropSide) / 2
    var top = (h - cropSide) / 2

    if let ciImage = Optional(CIImage(cgImage: cgImage)),
       let detector = CIDetector(
         ofType: CIDetectorTypeFace,
         context: nil,
         options: [CIDetectorAccuracy: CIDetectorAccuracyLow]
       ) {
      let faces = detector.features(in: ciImage)
      if let face = faces.first as? CIFaceFeature {
        let bounds = face.bounds
        // CIImage origin is bottom-left; convert centerY to top-left CGImage coordinates
        let centerX = bounds.midX
        let centerY = CGFloat(h) - bounds.midY - bounds.height * 0.08
        left = Int((centerX - CGFloat(cropSide) / 2.0).rounded())
          .clamped(to: 0...(max(0, w - cropSide)))
        top = Int((centerY - CGFloat(cropSide) / 2.0).rounded())
          .clamped(to: 0...(max(0, h - cropSide)))
      }
    }

    let cropRect = CGRect(x: left, y: top, width: cropSide, height: cropSide)
    guard let croppedCg = cgImage.cropping(to: cropRect) else { return data }
    let croppedImg = UIImage(cgImage: croppedCg)

    let targetSide = min(cropSide, 512)
    let targetSize = CGSize(width: targetSide, height: targetSide)
    let finalImg = UIGraphicsImageRenderer(size: targetSize, format: rendererFormat).image { _ in
      croppedImg.draw(in: CGRect(origin: .zero, size: targetSize))
    }

    return finalImg.jpegData(compressionQuality: 0.88) ?? data
  }
}

private extension Comparable {
  func clamped(to limits: ClosedRange<Self>) -> Self {
    return min(max(self, limits.lowerBound), limits.upperBound)
  }
}
