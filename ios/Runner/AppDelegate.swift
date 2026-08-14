import Flutter
import UIKit
import VisionKit

@main
@objc class AppDelegate: FlutterAppDelegate,
                          VNDocumentCameraViewControllerDelegate {
  private var scannerResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions:
      [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    guard
      let controller = window?.rootViewController
        as? FlutterViewController
    else {
      return super.application(
        application,
        didFinishLaunchingWithOptions: launchOptions
      )
    }

    let scannerChannel = FlutterMethodChannel(
      name: "au.com.seraphcode.yezor/document_scanner",
      binaryMessenger: controller.binaryMessenger
    )

    scannerChannel.setMethodCallHandler {
      [weak self] call, result in

      guard call.method == "scanDocument" else {
        result(FlutterMethodNotImplemented)
        return
      }

      self?.openDocumentScanner(result: result)
    }

    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  private func openDocumentScanner(
    result: @escaping FlutterResult
  ) {
    guard VNDocumentCameraViewController.isSupported else {
      result(
        FlutterError(
          code: "scanner-unavailable",
          message: "Document scanning is not supported on this device.",
          details: nil
        )
      )
      return
    }

    guard scannerResult == nil else {
      result(
        FlutterError(
          code: "scanner-busy",
          message: "A document scan is already in progress.",
          details: nil
        )
      )
      return
    }

    guard let presenter = topViewController() else {
      result(
        FlutterError(
          code: "scanner-presenter-missing",
          message: "Unable to open the document scanner.",
          details: nil
        )
      )
      return
    }

    scannerResult = result

    let scanner = VNDocumentCameraViewController()
    scanner.delegate = self
    presenter.present(scanner, animated: true)
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFinishWith scan: VNDocumentCameraScan
  ) {
    var paths: [String] = []

    do {
      for index in 0..<scan.pageCount {
        let image = scan.imageOfPage(at: index)

        guard let data = image.jpegData(
          compressionQuality: 0.92
        ) else {
          continue
        }

        let fileURL = FileManager.default.temporaryDirectory
          .appendingPathComponent(
            "yezor_document_\(UUID().uuidString).jpg"
          )

        try data.write(
          to: fileURL,
          options: .atomic
        )

        paths.append(fileURL.path)
      }

      controller.dismiss(animated: true) {
        self.scannerResult?(paths)
        self.scannerResult = nil
      }
    } catch {
      controller.dismiss(animated: true) {
        self.scannerResult?(
          FlutterError(
            code: "scanner-save-failed",
            message: error.localizedDescription,
            details: nil
          )
        )

        self.scannerResult = nil
      }
    }
  }

  func documentCameraViewControllerDidCancel(
    _ controller: VNDocumentCameraViewController
  ) {
    controller.dismiss(animated: true) {
      self.scannerResult?([])
      self.scannerResult = nil
    }
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFailWithError error: Error
  ) {
    controller.dismiss(animated: true) {
      self.scannerResult?(
        FlutterError(
          code: "scanner-failed",
          message: error.localizedDescription,
          details: nil
        )
      )

      self.scannerResult = nil
    }
  }

  private func topViewController() -> UIViewController? {
    var current = window?.rootViewController

    while let presented = current?.presentedViewController {
      current = presented
    }

    if let navigation = current as? UINavigationController {
      return navigation.visibleViewController
    }

    if let tabs = current as? UITabBarController {
      return tabs.selectedViewController
    }

    return current
  }
}
