import Foundation
import SceneKit
import Flutter

  /// Lightweight channel that extracts a top-down footprint (floors + walls)
  /// and object footprints from a USDZ file. Uses SceneKit to read the USDZ
  /// so the 2D view matches the 3D mesh even if RoomPlan JSON is sparse.
class RoomFootprintChannel {
  static let channelName = "slam/roomplan/footprint"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "extractFootprint" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let args = call.arguments as? [String: Any],
        let path = args["path"] as? String
      else {
        result(FlutterError(
          code: "bad_args",
          message: "Missing 'path' for extractFootprint",
          details: nil
        ))
        return
      }
      do {
        let footprint = try extractFootprint(usdzPath: path)
        result(footprint)
      } catch {
        result(FlutterError(
          code: "footprint_error",
          message: "Failed to extract footprint: \(error)",
          details: nil
        ))
      }
    }
  }

  private static func extractFootprint(usdzPath: String) throws -> [String: Any] {
    let url = URL(fileURLWithPath: usdzPath)
    let scene = try SCNScene(url: url, options: nil)

    var minVec = SCNVector3Zero
    var maxVec = SCNVector3Zero
    scene.rootNode.__getBoundingBoxMin(&minVec, max: &maxVec)

    // Build floor rectangle from scene bounding box on XZ plane.
    let points: [[String: Double]] = [
      ["x": Double(minVec.x), "z": Double(minVec.z)],
      ["x": Double(maxVec.x), "z": Double(minVec.z)],
      ["x": Double(maxVec.x), "z": Double(maxVec.z)],
      ["x": Double(minVec.x), "z": Double(maxVec.z)],
    ]

    // Walls as rectangle segments around the box.
    let walls: [[String: Any]] = [
      ["id": "w0", "start": points[0], "end": points[1]],
      ["id": "w1", "start": points[1], "end": points[2]],
      ["id": "w2", "start": points[2], "end": points[3]],
      ["id": "w3", "start": points[3], "end": points[0]],
    ]

    let floors: [[String: Any]] = [
      ["points": points]
    ]

    // Objects: traverse nodes with geometry, compute world-space footprint from bounding box.
    var objects: [[String: Any]] = []
    scene.rootNode.enumerateChildNodes { node, _ in
      guard let geom = node.geometry else { return }
      var (minObj, maxObj) = geom.boundingBox
      if minObj.x.isNaN || maxObj.x.isNaN { return }

      // Local corners (x,z), y ignored for top-down.
      let localCorners: [SCNVector3] = [
        SCNVector3(minObj.x, 0, minObj.z),
        SCNVector3(maxObj.x, 0, minObj.z),
        SCNVector3(maxObj.x, 0, maxObj.z),
        SCNVector3(minObj.x, 0, maxObj.z),
      ]

      let worldCorners = localCorners.map { node.convertPosition($0, to: nil) }
      let objPoints: [[String: Double]] = worldCorners.map {
        ["x": Double($0.x), "z": Double($0.z)]
      }

      let objId = node.name ?? UUID().uuidString
      objects.append([
        "id": objId,
        "points": objPoints,
      ])
    }

    return ["floors": floors, "walls": walls, "objects": objects]
  }
}
