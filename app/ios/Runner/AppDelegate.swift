import AVFAudio
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // audioplayers_darwin 6.5.0 selects .playback in its initializer, even
    // without the lab. Restore silent-mode behavior before Dart can play.
    // Ambient mixes implicitly. Leave activation to the first actual sound.
    do {
      try AVAudioSession.sharedInstance().setCategory(.ambient, options: [])
    } catch {
      NSLog("Could not configure ambient sound (%ld)", (error as NSError).code)
    }
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Earth")!
    registrar.register(EarthFactory(registrar.messenger()), withId: "earth")
    registrar.register(PullDownFactory(registrar.messenger()), withId: "pull-down-menu")
    WeatherRequest.register(with: registrar)
    ResultShare.register(with: registrar)
    DeviceContext.register(with: registrar)
    LabAudio.register(with: registrar)
  }
}

/// The lab stops its players before releasing the shared iOS session.
/// Complete the request inline so a delayed release cannot mute a new lab.
enum LabAudio {
  static let channel = "fantasy_weather/audio"

  static func register(with registrar: FlutterPluginRegistrar) {
    let audio = FlutterMethodChannel(name: channel, binaryMessenger: registrar.messenger())
    audio.setMethodCallHandler { call, reply in
      reply(response(to: call) { try AVAudioSession.sharedInstance().setActive($0) })
    }
  }

  static func response(to call: FlutterMethodCall, setActive: (Bool) throws -> Void) -> Any? {
    guard call.method == "release" else { return FlutterMethodNotImplemented }
    guard call.arguments == nil || call.arguments is NSNull else {
      return FlutterError(code: "audio_arguments", message: "Expected null", details: nil)
    }
    do {
      try setActive(false)
      return nil
    } catch {
      return FlutterError(code: "audio_release", message: "Could not release audio",
                          details: (error as NSError).code)
    }
  }
}

/// One channel for the lifetime of each Flutter engine, including
/// onboarding and error reports before a globe view is attached.
enum DeviceContext {
  static let channel = "fantasy_weather/device"

  static func register(with registrar: FlutterPluginRegistrar) {
    let info = FlutterMethodChannel(name: channel, binaryMessenger: registrar.messenger())
    info.setMethodCallHandler { call, reply in reply(response(to: call)) }
  }

  static func response(to call: FlutterMethodCall) -> Any {
    guard call.method == "info" else { return FlutterMethodNotImplemented }
    guard call.arguments == nil || call.arguments is NSNull else {
      return FlutterError(code: "device_arguments", message: "Expected null", details: nil)
    }
    let bundle = Bundle.main
    let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    // The product family code is shared by every device of that model.
    return [
      "platform": "ios", "os_version": UIDevice.current.systemVersion,
      "device_model": FrameProbe.hardwareModel,
      "app_version": version + "+" + build, "app_build": build
    ]
  }
}
