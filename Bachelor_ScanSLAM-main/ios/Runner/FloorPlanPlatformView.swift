import Flutter
import UIKit
import SceneKit
import SpriteKit
import RoomPlan

/// A platform view hosting the SpriteKit floor plan.
final class FloorPlanPlatformView: NSObject, FlutterPlatformView {
  private let container: UIView
  private let eventChannel: FlutterMethodChannel
  private var skView: SKView?
  private let logPrefix = "[FloorPlanPlatformView]"
  private weak var hostVC: UIViewController?
  private var childVC: UIViewController?

  init(frame: CGRect,
       viewIdentifier viewId: Int64,
       arguments args: Any?,
       binaryMessenger messenger: FlutterBinaryMessenger) {
    self.container = UIView(frame: frame)
    self.eventChannel = FlutterMethodChannel(
      name: "slam/roomplan/floorplan_view_events_\(viewId)",
      binaryMessenger: messenger
    )
    self.hostVC = UIApplication.shared.delegate?.window??.rootViewController
    super.init()
    container.backgroundColor = .white
    print("\(logPrefix) init viewId=\(viewId)")
    setup(args: args)
  }

  func view() -> UIView {
    return container
  }

  private func setup(args: Any?) {
    guard let dict = args as? [String: Any] else {
      eventChannel.invokeMethod("onError", arguments: ["message": "No args provided"])
      print("\(logPrefix) no args provided")
      return
    }
    let urlStr = dict["url"] as? String
    let pathStr = dict["path"] as? String

    let complete: (FloorPlanViewController) -> Void = { [weak self] vc in
      guard let self = self else { return }
      DispatchQueue.main.async {
        self.embed(controller: vc)
      }
    }

    if let path = pathStr, !path.isEmpty {
      print("\(logPrefix) presenting from path=\(path)")
      presentFromPath(path, complete: complete)
    } else if let urlStr = urlStr, let url = URL(string: urlStr) {
      print("\(logPrefix) downloading from url=\(urlStr)")
      downloadUsdz(from: url) { [weak self] local, _ in
        guard let local = local else { return }
        self?.presentFromPath(local.path, complete: complete)
      }
    } else {
      print("\(logPrefix) no url/path provided")
      eventChannel.invokeMethod("onError", arguments: ["message": "Missing url/path"])
    }
  }

  private func presentFromPath(_ path: String, complete: @escaping (FloorPlanViewController) -> Void) {
    do {
      let footprint = try USDZFootprintBuilder().build(from: path)
      let vc = FloorPlanViewController(
        capturedRoom: nil,
        surfaces: footprint.surfaces,
        objects: footprint.objects
      )
      vc.onObjectTapped = { [weak self] obj in
        self?.eventChannel.invokeMethod("onObjectTap", arguments: [
          "id": obj.id,
          "dimensions": [
            "width": obj.width,
            "length": obj.length,
            "height": obj.height,
          ],
        ])
      }
      complete(vc)
    } catch {
      print("\(logPrefix) failed to build footprint: \(error)")
      eventChannel.invokeMethod("onError", arguments: ["message": "USDZ parse failed"])
    }
  }

  private func embed(controller: FloorPlanViewController) {
    controller.view.frame = container.bounds
    controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    container.addSubview(controller.view)
    container.setNeedsLayout()

    if let host = hostVC {
      host.addChild(controller)
      controller.didMove(toParent: host)
    }
    childVC = controller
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
}

final class FloorPlanPlatformViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return FloorPlanPlatformView(
      frame: frame,
      viewIdentifier: viewId,
      arguments: args,
      binaryMessenger: messenger
    )
  }
}
