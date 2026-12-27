import AuthenticationServices
import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nativeHelper: CatatUangNativeBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "catatuang/native",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let helper = CatatUangNativeBridge()
    self.nativeHelper = helper
    channel.setMethodCallHandler { [weak helper] call, result in
      helper?.handle(call: call, result: result)
    }
  }
}

final class CatatUangNativeBridge: NSObject,
  UIImagePickerControllerDelegate,
  UINavigationControllerDelegate,
  ASWebAuthenticationPresentationContextProviding
{
  private var pendingReceiptResult: FlutterResult?
  private var webAuthSession: ASWebAuthenticationSession?

  func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "scanReceipt":
      let args = call.arguments as? [String: Any]
      let source = (args?["source"] as? String) ?? "camera"
      presentImagePicker(source: source, result: result)
    case "startWebAuth":
      let args = call.arguments as? [String: Any]
      guard
        let urlString = args?["url"] as? String,
        let url = URL(string: urlString),
        let scheme = args?["callbackScheme"] as? String
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "URL auth tidak valid", details: nil))
        return
      }
      startWebAuth(url: url, callbackScheme: scheme, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func activeWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
    if let key = scenes.first?.windows.first(where: { $0.isKeyWindow }) {
      return key
    }
    return scenes.first?.windows.first
  }

  private func topViewController() -> UIViewController? {
    var top = activeWindow()?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func presentImagePicker(source: String, result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard let presenter = self.topViewController() else {
        result(FlutterError(code: "NO_VC", message: "Tidak dapat membuka layar iOS", details: nil))
        return
      }

      let picker = UIImagePickerController()
      picker.delegate = self
      if source == "camera" && UIImagePickerController.isSourceTypeAvailable(.camera) {
        picker.sourceType = .camera
      } else if UIImagePickerController.isSourceTypeAvailable(.photoLibrary) {
        picker.sourceType = .photoLibrary
      } else {
        result(FlutterError(code: "UNAVAILABLE", message: "Kamera/Galeri tidak tersedia", details: nil))
        return
      }

      self.pendingReceiptResult = result
      presenter.present(picker, animated: true)
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    pendingReceiptResult?(nil)
    pendingReceiptResult = nil
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    picker.dismiss(animated: true)
    guard
      let image = info[.originalImage] as? UIImage,
      let cgImage = image.cgImage
    else {
      pendingReceiptResult?(FlutterError(code: "NO_IMAGE", message: "Gambar nota tidak terbaca", details: nil))
      pendingReceiptResult = nil
      return
    }

    let callback = pendingReceiptResult
    pendingReceiptResult = nil

    DispatchQueue.global(qos: .userInitiated).async {
      let request = VNRecognizeTextRequest { req, error in
        if let error = error {
          DispatchQueue.main.async {
            callback?(FlutterError(code: "OCR_ERROR", message: error.localizedDescription, details: nil))
          }
          return
        }
        let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        DispatchQueue.main.async {
          callback?(lines.joined(separator: "\n"))
        }
      }
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      request.recognitionLanguages = ["id-ID", "en-US"]

      let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          callback?(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func startWebAuth(url: URL, callbackScheme: String, result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      let session = ASWebAuthenticationSession(
        url: url,
        callbackURLScheme: callbackScheme
      ) { [weak self] callbackURL, error in
        self?.webAuthSession = nil
        if let error = error {
          if let asErr = error as? ASWebAuthenticationSessionError,
             asErr.code == .canceledLogin {
            result(nil)
          } else {
            result(FlutterError(code: "AUTH_ERROR", message: error.localizedDescription, details: nil))
          }
          return
        }
        result(callbackURL?.absoluteString)
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = false
      self.webAuthSession = session
      session.start()
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    return activeWindow() ?? ASPresentationAnchor()
  }
}
