import UIKit
import SpriteKit
import RoomPlan

final class FloorPlanViewController: UIViewController, UIGestureRecognizerDelegate {
  private let capturedRoom: CapturedRoom?
  private let surfaces: [FloorPlanSurface]
  private let objects: [FloorPlanObject]
  private lazy var objectById: [String: FloorPlanObject] = {
    Dictionary(uniqueKeysWithValues: objects.map { ($0.id, $0) })
  }()
  private let sceneSize = CGSize(width: 800, height: 800)
  private let minZoom: CGFloat = 0.1
  private let maxZoom: CGFloat = 6.0
  private var skView: SKView!
  private var cameraNode = SKCameraNode()
  var onObjectTapped: ((FloorPlanObject) -> Void)?

  convenience init(capturedRoom: CapturedRoom) {
    self.init(capturedRoom: capturedRoom, surfaces: [], objects: [])
  }

  init(capturedRoom: CapturedRoom?, surfaces: [FloorPlanSurface], objects: [FloorPlanObject]) {
    self.capturedRoom = capturedRoom
    self.surfaces = surfaces
    self.objects = objects
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .fullScreen
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .white

    skView = SKView(frame: view.bounds)
    skView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    skView.isMultipleTouchEnabled = true
    skView.ignoresSiblingOrder = true
    view.addSubview(skView)

    let scene = FloorPlanScene(
      capturedRoom: capturedRoom,
      surfaces: surfaces,
      objects: objects,
      size: sceneSize
    )
    scene.onObjectTapped = { [weak self] id in
      guard let self = self, let obj = self.objectById[id] else { return }
      self.onObjectTapped?(obj)
    }
    scene.camera = cameraNode
    scene.addChild(cameraNode)
    skView.presentScene(scene)
    centerAndFit(scene: scene)

    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
    let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
    doubleTap.numberOfTapsRequired = 2
    [pinch, pan, doubleTap].forEach {
      $0.delegate = self
      skView.addGestureRecognizer($0)
    }

    let zoomStack = UIStackView()
    zoomStack.axis = .vertical
    zoomStack.alignment = .fill
    zoomStack.spacing = 8
    zoomStack.translatesAutoresizingMaskIntoConstraints = false

    let zoomIn = UIButton(type: .system)
    zoomIn.setTitle("+", for: .normal)
    zoomIn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
    zoomIn.backgroundColor = UIColor(white: 0.95, alpha: 0.9)
    zoomIn.layer.cornerRadius = 8
    zoomIn.addTarget(self, action: #selector(zoomInTapped), for: .touchUpInside)

    let zoomOut = UIButton(type: .system)
    zoomOut.setTitle("-", for: .normal)
    zoomOut.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
    zoomOut.backgroundColor = UIColor(white: 0.95, alpha: 0.9)
    zoomOut.layer.cornerRadius = 8
    zoomOut.addTarget(self, action: #selector(zoomOutTapped), for: .touchUpInside)

    [zoomIn, zoomOut].forEach { btn in
      btn.heightAnchor.constraint(equalToConstant: 36).isActive = true
      btn.widthAnchor.constraint(equalToConstant: 44).isActive = true
      zoomStack.addArrangedSubview(btn)
    }
    view.addSubview(zoomStack)
    view.bringSubviewToFront(zoomStack)
    NSLayoutConstraint.activate([
      zoomStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
      zoomStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
    ])
  }

  @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
    let delta = g.scale
    let target = clamp(value: cameraNode.xScale / delta, min: minZoom, max: maxZoom)
    cameraNode.setScale(target)
    cameraNode.yScale = cameraNode.xScale
    g.scale = 1.0
  }

  @objc private func handlePan(_ g: UIPanGestureRecognizer) {
    let trans = g.translation(in: view)
    cameraNode.position.x -= trans.x
    cameraNode.position.y += trans.y
    g.setTranslation(.zero, in: view)
  }

  @objc private func handleDoubleTap(_ g: UITapGestureRecognizer) {
    centerAndFit(scene: skView.scene!)
  }

  @objc private func zoomInTapped() {
    applyZoom(factor: 0.8) // smaller scale = zoom in
  }

  @objc private func zoomOutTapped() {
    applyZoom(factor: 1.25)
  }

  private func applyZoom(factor: CGFloat) {
    let target = clamp(value: cameraNode.xScale * factor, min: minZoom, max: maxZoom)
    cameraNode.setScale(target)
    cameraNode.yScale = target
  }

  private func centerAndFit(scene: SKScene) {
    let contentRect = scene.calculateAccumulatedFrame()
    let center = CGPoint(x: contentRect.midX, y: contentRect.midY)
    cameraNode.position = center

    let scaleX = scene.size.width / max(contentRect.width, 1)
    let scaleY = scene.size.height / max(contentRect.height, 1)
    let fitScale = min(scaleX, scaleY) * 0.5 // start further zoomed out
    let clamped = clamp(value: fitScale, min: minZoom, max: maxZoom)
    cameraNode.setScale(clamped)
    cameraNode.yScale = clamped
  }

  private func clamp(value: CGFloat, min: CGFloat, max: CGFloat) -> CGFloat {
    return Swift.min(Swift.max(value, min), max)
  }

  // MARK: UIGestureRecognizerDelegate
  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    // Allow buttons to receive taps without gesture interference.
    if touch.view is UIButton { return false }
    return true
  }
}
