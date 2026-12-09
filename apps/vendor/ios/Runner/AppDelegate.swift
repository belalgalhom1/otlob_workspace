import AVFoundation
import AudioToolbox
import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioChannel: FlutterMethodChannel?
  private var pushActionsChannel: FlutterMethodChannel?
  private var pendingPushActions: [[String: Any]] = []
  private var pushActionsBridgeReady = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OtlobAudioSession") {
      let channel = FlutterMethodChannel(
        name: "com.otlobegy/audio_session",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        let session = AVAudioSession.sharedInstance()
        do {
          switch call.method {
          case "configurePlayback":
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            result(nil)
          case "configurePlayAndRecord":
            try session.setCategory(
              .playAndRecord,
              mode: .default,
              options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetooth]
            )
            try session.setActive(true)
            result(nil)
          case "playAlertSound":
            AudioServicesPlaySystemSound(1007)
            result(nil)
          default:
            result(FlutterMethodNotImplemented)
          }
        } catch {
          result(
            FlutterError(
              code: "AUDIO_SESSION_ERROR",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
      audioChannel = channel
    }

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OtlobPushActions") {
      let actionsChannel = FlutterMethodChannel(
        name: "com.otlobegy/push_actions",
        binaryMessenger: registrar.messenger()
      )
      actionsChannel.setMethodCallHandler { [weak self] call, result in
        if call.method == "getPendingPushAction" {
          self?.pushActionsBridgeReady = true
          let pending = self?.pendingPushActions ?? []
          self?.pendingPushActions.removeAll()
          result(pending)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
      pushActionsChannel = actionsChannel
    }
  }

  @available(iOS 10.0, *)
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let actionId = response.actionIdentifier
    let userInfo = response.notification.request.content.userInfo
    let isLocal = userInfo["payload"] != nil && userInfo["PresentAlert"] != nil

    if !isLocal &&
        actionId != UNNotificationDefaultActionIdentifier &&
        actionId != UNNotificationDismissActionIdentifier {
      var dataPayload: [String: Any] = [:]
      for (key, value) in userInfo {
        if let stringKey = key as? String {
          dataPayload[stringKey] = value
        }
      }
      var args: [String: Any] = [
        "actionId": actionId,
        "payload": dataPayload,
      ]
      if let textResponse = response as? UNTextInputNotificationResponse {
        args["input"] = textResponse.userText
      }

      if let channel = pushActionsChannel, pushActionsBridgeReady {
        var didComplete = false
        let finish: () -> Void = {
          if !didComplete {
            didComplete = true
            completionHandler()
          }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
          finish()
        }
        DispatchQueue.main.async {
          channel.invokeMethod("onPushAction", arguments: args) { [weak self] result in
            if (result as AnyObject?) === (FlutterMethodNotImplemented as AnyObject) {
              self?.pendingPushActions.append(args)
            }
            finish()
          }
        }
      } else {
        pendingPushActions.append(args)
        completionHandler()
      }
      return
    }

    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }
}
