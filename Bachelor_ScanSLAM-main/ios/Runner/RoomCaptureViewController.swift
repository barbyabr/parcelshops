import UIKit
import Flutter
import RoomPlan
import Foundation

@available(iOS 16.0, *)
class RoomCaptureViewController: UIViewController, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {

    private var captureView: RoomCaptureView!
    var completionHandler: ((String?,String?, FlutterError?) -> Void)?
    private var didComplete: Bool = false
    private var lastKnownRoom: CapturedRoom?

    private lazy var qualityFeedbackLabel: UILabel = {
        let label = UILabel()
        label.text = "Scanning... ⏳"
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        label.textAlignment = .center
        label.layer.cornerRadius = 10
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private lazy var doneButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Done Scanning", for: .normal)
        button.backgroundColor = UIColor.systemIndigo
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 10
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(handleDoneScanning(_:)), for: .touchUpInside)
        return button
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        captureView = RoomCaptureView(frame: view.bounds)
        captureView.captureSession.delegate = self
        captureView.delegate = self
        view.addSubview(captureView)
        view.addSubview(doneButton)
        view.addSubview(qualityFeedbackLabel)
        
        NSLayoutConstraint.activate([
            doneButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            doneButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            doneButton.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.8),
            doneButton.heightAnchor.constraint(equalToConstant: 50),
            
            qualityFeedbackLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            qualityFeedbackLabel.bottomAnchor.constraint(equalTo: doneButton.topAnchor, constant: -10),
            qualityFeedbackLabel.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.8),
            qualityFeedbackLabel.heightAnchor.constraint(equalToConstant: 40)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startSession()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        captureView.captureSession.stop()
    }

    private func startSession() {
        didComplete = false
        let configuration = RoomCaptureSession.Configuration()
        captureView.captureSession.run(configuration: configuration)
    }

    @objc func handleDoneScanning(_ sender: UIButton) {
      finishScanning()
    }

    // MARK: - Delegate Methods

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        self.lastKnownRoom = room
        DispatchQueue.main.async {
            let qualityThreshold = 5
            if room.objects.count >= qualityThreshold {
                self.qualityFeedbackLabel.text = "Good Scan! ✅"
                self.qualityFeedbackLabel.backgroundColor = .systemGreen
            } else {
                self.qualityFeedbackLabel.text = "Keep Scanning... ⏳ (\(room.objects.count)/\(qualityThreshold))"
                self.qualityFeedbackLabel.backgroundColor = UIColor.black.withAlphaComponent(0.5)
            }
        }
    }

    func finishScanning() {
        guard !didComplete else { return }
        didComplete = true
        
        guard let roomToProcess = self.lastKnownRoom else {
            DispatchQueue.main.async {
                self.completionHandler?("{\"objects\":[]}","", nil)
                self.dismiss(animated: true)
            }
            return
        }  
        exportRoom(roomToProcess)
        }
        private func exportRoom(_ room: CapturedRoom){
            DispatchQueue.main.async{
        do {


            let usdzURL = FileManager.default.temporaryDirectory.appendingPathComponent("Room-\(UUID().uuidString).usdz")
                try room.export(to: usdzURL, exportOptions: .parametric)
                print("--- SWIFT: USDZ export successful. ---")

            let encoder = JSONEncoder()
            let capturedRoomData = try encoder.encode(room)

            if let jsonObject = try JSONSerialization.jsonObject(with: capturedRoomData, options: []) as? [String: Any] {
                let objectsArray = jsonObject["objects"] as? [[String: Any]] ?? []
                print("--- SWIFT: Processing \(objectsArray.count) objects from last known room. ---")

                // ✅ CORRECTED DATA MAPPING LOGIC
                let dartPayload: [String: Any] = [
                    "objects": objectsArray.map { rawObject in
                        let identifier = rawObject["identifier"] as? String ?? UUID().uuidString
                        let classification = rawObject["classification"] as? String ?? "unknown"
                        
                        // Read dimensions as an array [width, height, length]
                        let dimsArray = rawObject["dimensions"] as? [Double] ?? [0.0, 0.0, 0.0]
                        
                        // Read transform as an array of 16 numbers
                        let transformMatrix = rawObject["transform"] as? [Double] ?? Array(repeating: 0.0, count: 16)

                        return [
                            "id": identifier,
                            "type": classification.lowercased(),
                            "dimensions": [
                                "length": dimsArray.count > 2 ? dimsArray[2] : 0.0,
                                "width": dimsArray.count > 0 ? dimsArray[0] : 0.0,
                                "height": dimsArray.count > 1 ? dimsArray[1] : 0.0,
                            ],
                            "transformMatrix": transformMatrix,
                            "manualId": ""
                        ]
                    }
                ]
                
                let finalJsonData = try JSONSerialization.data(withJSONObject: dartPayload, options: [])
                let jsonString = String(data: finalJsonData, encoding: .utf8) ?? "{\"objects\":[]}"
                self.completionHandler?(jsonString, usdzURL.path, nil)
            }
            else
            {

                throw NSError(domain: "Serialization", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create JSON object."])
            }
              
            
        } catch {
           self.completionHandler?(nil, nil, FlutterError(code: "EXPORT_FAILED", message: "Failed to export room data.", details: error.localizedDescription))
        }
        self.dismiss(animated: true)
    }
    }
    
    // --- Fallback Delegate Methods ---
    
    func captureView(_ view: RoomCaptureView, didPresent capturedRoom: CapturedRoom) {
        self.lastKnownRoom = capturedRoom
        finishScanning()
    }
    
    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: Error?) {
        finishScanning()
    }
}