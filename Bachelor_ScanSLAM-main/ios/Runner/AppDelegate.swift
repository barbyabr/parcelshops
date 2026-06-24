import UIKit
import Flutter
import RoomPlan
import SceneKit
@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = self.registrar(forPlugin: "RoomFootprintChannel") {
      RoomFootprintChannel.register(with: registrar)
    }
    registerFloorPlanChannel()
    registerFloorPlanPlatformView()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerFloorPlanChannel() {
    guard let messenger = self.window?.rootViewController as? FlutterBinaryMessenger else { return }
    let channel = FlutterMethodChannel(name: "slam/roomplan/floorplan", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "presentFloorPlan":
        guard let room = RoomPlanStore.shared.lastCapturedRoom else {
          result(FlutterError(code: "NO_ROOM", message: "No captured room available", details: nil))
          return
        }
        guard let root = self?.window?.rootViewController else {
          result(FlutterError(code: "NO_ROOT", message: "No root view controller", details: nil))
          return
        }
        DispatchQueue.main.async {
          let vc = FloorPlanViewController(capturedRoom: room)
          vc.modalPresentationStyle = .fullScreen
          root.present(vc, animated: true)
          result(nil)
        }
      case "presentFloorPlanFromUsdz":
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing arguments", details: nil)); return
        }
        let pathArg = args["path"] as? String
        let urlArg = args["url"] as? String
        let present: (String) -> Void = { [weak self] localPath in
          do {
            let footprint = try USDZFootprintBuilder().build(from: localPath)
            guard let root = self?.window?.rootViewController else {
              result(FlutterError(code: "NO_ROOT", message: "No root view controller", details: nil))
              return
            }
            DispatchQueue.main.async {
              let vc = FloorPlanViewController(
                capturedRoom: nil,
                surfaces: footprint.surfaces,
                objects: footprint.objects
              )
              vc.modalPresentationStyle = .fullScreen
              root.present(vc, animated: true)
              result(nil)
            }
          } catch {
            result(FlutterError(code: "USDZ_READ", message: "Failed to read USDZ", details: error.localizedDescription))
          }
        }

        if let path = pathArg, !path.isEmpty {
          present(path)
        } else if let urlStr = urlArg, let url = URL(string: urlStr) {
          self?.downloadUsdz(from: url) { local, error in
            if let local = local {
              present(local.path)
            } else {
              result(FlutterError(code: "USDZ_DL", message: "Failed to download USDZ", details: error?.localizedDescription))
            }
          }
        } else {
          result(FlutterError(code: "BAD_ARGS", message: "Provide 'path' or 'url'", details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func downloadUsdz(from url: URL, completion: @escaping (URL?, Error?) -> Void) {
    let task = URLSession.shared.downloadTask(with: url) { tmp, _, error in
      if let tmp = tmp {
        let dest = URL(fileURLWithPath: NSTemporaryDirectory())
          .appendingPathComponent(UUID().uuidString)
          .appendingPathExtension("usdz")
        do {
          try FileManager.default.moveItem(at: tmp, to: dest)
          completion(dest, nil)
        } catch {
          completion(nil, error)
        }
      } else {
        completion(nil, error)
      }
    }
    task.resume()
  }

  private func registerFloorPlanPlatformView() {
    guard let registrar = self.registrar(forPlugin: "FloorPlanPlatformView") else {
      print("[FloorPlanPlatformView] registrar unavailable")
      return
    }
    let factory = FloorPlanPlatformViewFactory(messenger: registrar.messenger())
    registrar.register(factory, withId: "slam/roomplan/floorplan_view")
    print("[FloorPlanPlatformView] registered view factory")
  }
}
