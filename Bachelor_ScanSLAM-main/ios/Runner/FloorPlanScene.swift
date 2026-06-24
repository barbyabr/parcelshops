import SpriteKit
import RoomPlan
import simd

final class FloorPlanScene: SKScene {
  private let params = DrawParameters()
  private let providedSurfaces: [FloorPlanSurface]?
  private let providedObjects: [FloorPlanObject]?
  var onObjectTapped: ((String) -> Void)?
  private weak var selectedNode: SKShapeNode?
  private var selectedLabel: SKLabelNode?

  convenience init(capturedRoom: CapturedRoom, size: CGSize) {
    self.init(capturedRoom: capturedRoom, surfaces: nil, objects: nil, size: size)
  }

  init(capturedRoom: CapturedRoom?, surfaces: [FloorPlanSurface]?, objects: [FloorPlanObject]?, size: CGSize) {
    self.providedSurfaces = surfaces
    self.providedObjects = objects
    super.init(size: size)
    scaleMode = .resizeFill
    backgroundColor = .white
    if let room = capturedRoom {
      buildScene(fromCapturedRoom: room)
    } else {
      buildScene(
        fromSurfaces: surfaces ?? [],
        objects: objects ?? []
      )
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private func buildScene(fromCapturedRoom room: CapturedRoom) {
    let (surfaces, objects) = extract(room: room)
    buildScene(fromSurfaces: surfaces, objects: objects)
  }

  private func buildScene(fromSurfaces surfaces: [FloorPlanSurface], objects: [FloorPlanObject]) {
    let allPts = surfaces.flatMap { $0.points } + objects.flatMap { $0.points }
    guard let bounds = bounds(for: allPts) else { return }

    let pad: CGFloat = 0.3
    let width = CGFloat(bounds.width) + pad * 2
    let height = CGFloat(bounds.height) + pad * 2
    let scaleX = size.width / width
    let scaleY = size.height / height
    let scale = min(scaleX, scaleY)

    func toPoint(_ p: simd_float3) -> CGPoint {
      let nx = (CGFloat(p.x - bounds.minX) + pad) * scale
      let ny = (CGFloat(p.z - bounds.minZ) + pad) * scale
      return CGPoint(x: nx, y: size.height - ny)
    }

    for surface in surfaces where surface.kind == .floor {
      guard surface.points.count >= 3 else { continue }
      let pts = surface.points.map(toPoint)
      let path = CGMutablePath()
      path.addLines(between: pts)
      path.closeSubpath()
      let node = SKShapeNode(path: path)
      node.fillColor = params.floorFill
      node.strokeColor = params.wallStroke.withAlphaComponent(0.4)
      node.lineWidth = 1.0
      addChild(node)
    }

    for surface in surfaces where surface.kind == .wall {
      guard surface.points.count >= 2 else { continue }
      let pts = surface.points.map(toPoint)
      let path = CGMutablePath()
      path.addLines(between: pts)
      let node = SKShapeNode(path: path)
      node.strokeColor = params.wallStroke
      node.lineWidth = params.lineWidth
      addChild(node)
    }

    for obj in objects {
      guard obj.points.count >= 3 else { continue }
      let pts = obj.points.map(toPoint)
      let path = CGMutablePath()
      path.addLines(between: pts)
      path.closeSubpath()
      let node = SKShapeNode(path: path)
      node.fillColor = params.objectFill
      node.strokeColor = params.objectStroke
      node.lineWidth = 1.5
      node.name = obj.id

      // Always-visible label centered on the footprint
      let label = SKLabelNode(text: obj.id)
      label.fontSize = 12
      label.fontColor = UIColor.black
      label.fontName = "Helvetica-Bold"
      label.verticalAlignmentMode = .center
      label.horizontalAlignmentMode = .center
      label.position = CGPoint(x: node.frame.midX, y: node.frame.midY)
      node.addChild(label)

      addChild(node)
    }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let touch = touches.first, let onTap = onObjectTapped else { return }
    let location = touch.location(in: self)
    let nodesAtPoint = nodes(at: location)
    for node in nodesAtPoint {
      if let id = node.name, let shape = node as? SKShapeNode {
        highlight(node: shape)
        onTap(id)
        break
      }
    }
  }

  private func highlight(node: SKShapeNode) {
    selectedNode?.fillColor = params.objectFill
    // Keep existing labels; don't remove.
    node.fillColor = UIColor.systemYellow.withAlphaComponent(0.35)
    selectedNode = node

    if let existingLabel = node.children.compactMap({ $0 as? SKLabelNode }).first {
      selectedLabel = existingLabel
    }
  }

  private func bounds(for pts: [simd_float3]) -> (minX: Float, minZ: Float, width: Float, height: Float)? {
    guard let first = pts.first else { return nil }
    var minX = first.x, maxX = first.x
    var minZ = first.z, maxZ = first.z
    for p in pts {
      minX = min(minX, p.x); maxX = max(maxX, p.x)
      minZ = min(minZ, p.z); maxZ = max(maxZ, p.z)
    }
    return (minX, minZ, maxX - minX, maxZ - minZ)
  }

  private func extract(room: CapturedRoom) -> ([FloorPlanSurface], [FloorPlanObject]) {
    // If building against an SDK without surfaces (iOS 16), leave empty.
    let surfaces: [FloorPlanSurface] = []

    var objects: [FloorPlanObject] = []
    for obj in room.objects {
      let footprint = footprintForObject(obj)
      if footprint.count >= 3 {
        let width = Double(obj.dimensions.x)
        let length = Double(obj.dimensions.z)
        let height = Double(obj.dimensions.y)
        objects.append(
          FloorPlanObject(
            id: obj.identifier.uuidString,
            points: footprint,
            width: width,
            length: length,
            height: height
          )
        )
      }
    }

    return (surfaces, objects)
  }

  private func footprintForObject(_ obj: CapturedRoom.Object) -> [simd_float3] {
    let w = obj.dimensions.x
    let d = obj.dimensions.z
    let hw = w / 2
    let hd = d / 2
    let local: [simd_float3] = [
      simd_float3(hw, 0, hd),
      simd_float3(-hw, 0, hd),
      simd_float3(-hw, 0, -hd),
      simd_float3(hw, 0, -hd),
    ]
    return local.map { p in
      let v = simd_float4(p.x, p.y, p.z, 1)
      let t = obj.transform * v
      return simd_float3(t.x, t.y, t.z)
    }
  }
}
