import Foundation
import simd

enum FloorPlanSurfaceKind {
  case wall
  case floor
}

struct FloorPlanSurface {
  let kind: FloorPlanSurfaceKind
  let points: [simd_float3]
}
