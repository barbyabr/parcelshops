import Foundation
import SceneKit
import simd

/// Builds simple footprints from a USDZ by using SceneKit bounding boxes.
/// Not as rich as CapturedRoom surfaces but works when only USDZ is available.
struct USDZFootprintBuilder {
  func build(from usdzPath: String) throws -> (surfaces: [FloorPlanSurface], objects: [FloorPlanObject]) {
    let url = URL(fileURLWithPath: usdzPath)
    let scene = try SCNScene(url: url, options: nil)

    // Scene bounds -> floor rectangle.
    var minVec = SCNVector3Zero
    var maxVec = SCNVector3Zero
    scene.rootNode.__getBoundingBoxMin(&minVec, max: &maxVec)
    let floorPoints: [simd_float3] = [
      simd_float3(Float(minVec.x), 0, Float(minVec.z)),
      simd_float3(Float(maxVec.x), 0, Float(minVec.z)),
      simd_float3(Float(maxVec.x), 0, Float(maxVec.z)),
      simd_float3(Float(minVec.x), 0, Float(maxVec.z)),
    ]
    let floorSurface = FloorPlanSurface(kind: .floor, points: floorPoints)

    var objects: [FloorPlanObject] = []
    scene.rootNode.enumerateChildNodes { node, _ in
      guard let geom = node.geometry else { return }
      let bounds = geom.boundingBox
      let min = bounds.min
      let max = bounds.max
      if min.x.isNaN || max.x.isNaN { return }

      let width = Double(max.x - min.x)
      let length = Double(max.z - min.z)
      let height = Double(max.y - min.y)

      let local = [
        SCNVector3(min.x, 0, min.z),
        SCNVector3(max.x, 0, min.z),
        SCNVector3(max.x, 0, max.z),
        SCNVector3(min.x, 0, max.z),
      ]
      let world = local.map { node.convertPosition($0, to: nil) }
      let pts = world.map { simd_float3(Float($0.x), 0, Float($0.z)) }
      if pts.count >= 3 {
        objects.append(
          FloorPlanObject(
            id: node.name ?? UUID().uuidString,
            points: pts,
            width: width,
            length: length,
            height: height
          )
        )
      }
    }

    return (surfaces: [floorSurface], objects: objects)
  }
}
