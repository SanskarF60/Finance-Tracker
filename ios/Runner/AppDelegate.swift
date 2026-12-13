import ContactsUI
import Flutter
import LocalAuthentication
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, CNContactPickerDelegate {
  private static var quickAccessChannel: FlutterMethodChannel?
  private static var notificationsChannel: FlutterMethodChannel?
  private static var initialDeepLink: String?
  private var pendingContactResult: FlutterResult?

  static func handleIncomingURL(_ url: URL) {
    let raw = url.absoluteString
    if let channel = quickAccessChannel {
      DispatchQueue.main.async {
        channel.invokeMethod("onDeepLink", arguments: raw)
      }
    } else {
      initialDeepLink = raw
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      Self.initialDeepLink = url.absoluteString
    }
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if url.scheme == "myexpensebook" {
      Self.handleIncomingURL(url)
      return true
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let backupChannel = FlutterMethodChannel(
      name: "com.myexpensebook.app/storage_backup",
      binaryMessenger: messenger
    )
    backupChannel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup",
            let args = call.arguments as? [String: Any],
            let path = args["path"] as? String else {
        result(FlutterMethodNotImplemented)
        return
      }

      var url = URL(fileURLWithPath: path)
      var resourceValues = URLResourceValues()
      resourceValues.isExcludedFromBackup = true
      do {
        try url.setResourceValues(resourceValues)
        result(nil)
      } catch {
        result(
          FlutterError(
            code: "BACKUP_EXCLUSION_FAILED",
            message: error.localizedDescription,
            details: nil
          )
        )
      }
    }

    let qaChannel = FlutterMethodChannel(
      name: "com.myexpensebook.app/quick_access",
      binaryMessenger: messenger
    )
    Self.quickAccessChannel = qaChannel

    qaChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "writeWidgetSnapshot":
        guard let args = call.arguments as? [String: Any],
              let json = args["snapshot"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing snapshot", details: nil))
          return
        }
        do {
          try QuickAccessSharedStore.shared.writeSnapshotJson(json)
          if #available(iOS 14.0, *) {
            WidgetCenter.shared.reloadAllTimelines()
          }
          result(nil)
        } catch {
          result(
            FlutterError(
              code: "SNAPSHOT_WRITE_FAILED",
              message: error.localizedDescription,
              details: nil
            )
          )
        }

      case "readPendingOperations":
        result(QuickAccessSharedStore.shared.readPendingOperationsJson())

      case "acknowledgeOperation":
        guard let args = call.arguments as? [String: Any],
              let opId = args["operationId"] as? String else {
          result(nil)
          return
        }
        QuickAccessSharedStore.shared.acknowledgeOperation(id: opId)
        result(nil)

      case "getInitialDeepLink":
        let link = Self.initialDeepLink
        Self.initialDeepLink = nil
        result(link)

      case "openShortcutsApp":
        DispatchQueue.main.async {
          if let url = URL(string: "shortcuts://"),
             UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:]) { ok in
              result(ok)
            }
          } else {
            result(false)
          }
        }

      case "openSystemSettings":
        DispatchQueue.main.async {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url, options: [:]) { ok in
              result(ok)
            }
          } else {
            result(false)
          }
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let contactsChannel = FlutterMethodChannel(
      name: "com.myexpensebook.app/contacts",
      binaryMessenger: messenger
    )
    contactsChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pickPhoneContact" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.presentPhoneContactPicker(result: result)
    }

    let biometricsChannel = FlutterMethodChannel(
      name: "my_expense_book/biometrics",
      binaryMessenger: messenger
    )
    biometricsChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "isAvailable":
        let context = LAContext()
        var error: NSError?
        let available = context.canEvaluatePolicy(
          .deviceOwnerAuthenticationWithBiometrics,
          error: &error
        )
        result(available)

      case "authenticate":
        let args = call.arguments as? [String: Any]
        let reason = (args?["reason"] as? String) ?? "Unlock My Expense Book"
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(
          .deviceOwnerAuthenticationWithBiometrics,
          error: &error
        ) else {
          result(false)
          return
        }
        context.evaluatePolicy(
          .deviceOwnerAuthenticationWithBiometrics,
          localizedReason: reason
        ) { success, _ in
          DispatchQueue.main.async {
            result(success)
          }
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let notificationsChannel = FlutterMethodChannel(
      name: "my_expense_book/local_notifications",
      binaryMessenger: messenger
    )
    Self.notificationsChannel = notificationsChannel
    notificationsChannel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "requestPermission":
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async {
            result(granted)
          }
        }

      case "show":
        let id = (args?["id"] as? Int) ?? 0
        let title = (args?["title"] as? String) ?? "My Expense Book"
        let body = (args?["body"] as? String) ?? ""
        let routePayload = (args?["routePayload"] as? String) ?? ""
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["routePayload": routePayload]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        let req = UNNotificationRequest(identifier: "meb_\(id)", content: content, trigger: trigger)
        center.add(req) { error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "NOTIF_SHOW_FAILED", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }

      case "schedule":
        let id = (args?["id"] as? Int) ?? 0
        let title = (args?["title"] as? String) ?? "My Expense Book"
        let body = (args?["body"] as? String) ?? ""
        let routePayload = (args?["routePayload"] as? String) ?? ""
        let epochMs = args?["scheduledEpochMs"] as? Int64
        let repeatDaily = (args?["repeatDaily"] as? Bool) ?? false
        let repeatWeekly = (args?["repeatWeekly"] as? Bool) ?? false

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["routePayload": routePayload]

        let targetDate = epochMs != nil
          ? Date(timeIntervalSince1970: Double(epochMs!) / 1000.0)
          : Date().addingTimeInterval(60)
        let comps: DateComponents
        if repeatDaily {
          comps = Calendar.current.dateComponents([.hour, .minute], from: targetDate)
        } else if repeatWeekly {
          comps = Calendar.current.dateComponents([.weekday, .hour, .minute], from: targetDate)
        } else {
          comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: targetDate)
        }
        let trigger = UNCalendarNotificationTrigger(
          dateMatching: comps,
          repeats: repeatDaily || repeatWeekly
        )
        let req = UNNotificationRequest(identifier: "meb_\(id)", content: content, trigger: trigger)
        center.add(req) { error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "NOTIF_SCHEDULE_FAILED", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }

      case "cancel":
        let id = (args?["id"] as? Int) ?? 0
        let identifier = "meb_\(id)"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        result(nil)

      case "cancelAll":
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let route = response.notification.request.content.userInfo["routePayload"] as? String,
       !route.isEmpty {
      if let channel = Self.notificationsChannel {
        DispatchQueue.main.async {
          channel.invokeMethod("onNotificationTap", arguments: route)
        }
      } else {
        Self.initialDeepLink = "myexpensebook://app" + route
      }
    }
    completionHandler()
  }

  private func presentPhoneContactPicker(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard self.pendingContactResult == nil else {
        result(nil)
        return
      }
      guard let rootVC = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .flatMap({ $0.windows })
        .first(where: { $0.isKeyWindow })?.rootViewController else {
        result(nil)
        return
      }
      var topVC = rootVC
      while let presented = topVC.presentedViewController {
        topVC = presented
      }
      self.pendingContactResult = result
      let picker = CNContactPickerViewController()
      picker.delegate = self
      topVC.present(picker, animated: true)
    }
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    pendingContactResult?(nil)
    pendingContactResult = nil
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    let fullName = [contact.givenName, contact.familyName]
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
    let name = fullName.isEmpty ? contact.organizationName : fullName
    let phone = contact.phoneNumbers.first?.value.stringValue
    let email = contact.emailAddresses.first?.value as String?
    pendingContactResult?([
      "name": name,
      "phone": phone ?? "",
      "email": email ?? "",
    ])
    pendingContactResult = nil
  }
}
