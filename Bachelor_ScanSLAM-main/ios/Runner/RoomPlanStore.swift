import Foundation
import RoomPlan

/// Stores the last captured RoomPlan result delivered by the plugin via notification.
final class RoomPlanStore {
  static let shared = RoomPlanStore()
  private init() {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleRoom(_:)),
      name: Notification.Name("RoomPlanCapturedRoomNotification"),
      object: nil
    )
  }

  private(set) var lastCapturedRoom: CapturedRoom?

  @objc private func handleRoom(_ note: Notification) {
    if let room = note.object as? CapturedRoom {
      lastCapturedRoom = room
    }
  }
}
