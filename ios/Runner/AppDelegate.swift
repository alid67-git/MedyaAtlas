import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var scopedFolderURLs: [String: URL] = [:]
  private var folderPickerDelegate: FolderPickerDelegate?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "mediaatlas/ios_folder",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "gone", message: "AppDelegate released", details: nil))
        return
      }
      switch call.method {
      case "pickFolder":
        self.pickSecurityScopedFolder(result: result)
      case "stopAccess":
        let path = (call.arguments as? [String: Any])?["path"] as? String
        self.stopSecurityScopedAccess(path: path)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func pickSecurityScopedFolder(result: @escaping FlutterResult) {
    guard let presenter = topViewController() else {
      result(
        FlutterError(
          code: "no_ui",
          message: "Klasör seçici açılamadı (pencere yok).",
          details: nil
        )
      )
      return
    }

    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder])
    } else {
      picker = UIDocumentPickerViewController(
        documentTypes: ["public.folder"],
        in: .open
      )
    }
    picker.allowsMultipleSelection = false
    picker.shouldShowFileExtensions = true

    let delegate = FolderPickerDelegate { [weak self] urls in
      self?.folderPickerDelegate = nil
      guard let self else {
        result(nil)
        return
      }
      guard let url = urls?.first else {
        result(nil)
        return
      }
      let accessing = url.startAccessingSecurityScopedResource()
      if !accessing {
        // Bazı konumlar zaten erişilebilir; yine de yolu döndür.
      }
      let path = url.path
      self.scopedFolderURLs[path] = url
      result(path)
    }
    folderPickerDelegate = delegate
    picker.delegate = delegate
    presenter.present(picker, animated: true)
  }

  private func stopSecurityScopedAccess(path: String?) {
    if let path, let url = scopedFolderURLs.removeValue(forKey: path) {
      url.stopAccessingSecurityScopedResource()
      return
    }
    for (_, url) in scopedFolderURLs {
      url.stopAccessingSecurityScopedResource()
    }
    scopedFolderURLs.removeAll()
  }

  private func topViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    let key = windows.first(where: \.isKeyWindow) ?? windows.first
    var top = key?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}

private final class FolderPickerDelegate: NSObject, UIDocumentPickerDelegate {
  private let onPicked: ([URL]?) -> Void

  init(onPicked: @escaping ([URL]?) -> Void) {
    self.onPicked = onPicked
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    onPicked(urls)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    onPicked(nil)
  }
}
