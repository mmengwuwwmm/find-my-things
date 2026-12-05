import SwiftUI
import ARKit

// MARK: - SwiftUI Wrapper for ARKit
struct ARCameraView: UIViewRepresentable {
    @Binding var targetItem: String
    @Binding var targetMemory: SemanticMemory? // The specific item we are verifying
    @Binding var detectedObjectName: String?
    @Binding var isItemFound: Bool
    @Binding var errorMessage: String? // Pass up network errors
    @Binding var boundingBoxes: [CGRect] // Pass up ALL the exact coordinates
    @Binding var capturedImages: [UIImage] // DEBUG: Pass up the actual cropped images EdgeSAM captured
    @Binding var foundItem3DPosition: SIMD3<Float>? // Passing up the 3D world coordinate
    @Binding var detectedSurface: String? // Passes back 'Floor', 'Table', 'Wall', etc.
    
    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView(frame: .zero)
        
        // We need to keep a reference to the view in the coordinator for raycasting later
        context.coordinator.arView = arView
        
        // Configure AR session
        let configuration = ARWorldTrackingConfiguration()
        // We use environment texturing if needed later for realistic rendering
        configuration.environmentTexturing = .automatic
        
        // **Phase 3: Plane Detection for Zoning**
        configuration.planeDetection = [.horizontal, .vertical]
        
        // **Phase 3: Enable LiDAR Scene Reconstruction if available on this device**
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            configuration.sceneReconstruction = .mesh
            // Optional: Show the mesh for debugging
            // arView.debugOptions.insert(.showSceneUnderstanding) 
        }
        
        // Start the session
        arView.session.run(configuration)
        arView.session.delegate = context.coordinator
        
        return arView
    }
    
    func updateUIView(_ uiView: ARSCNView, context: Context) {
        // Update logic if needed when state changes
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    // MARK: - Coordinator / ARSessionDelegate
    class Coordinator: NSObject, ARSessionDelegate {
        var parent: ARCameraView
        var arView: ARSCNView? // Reference to perform raycasts
        private var isProcessingFrame = false
        private var lastFlorenceQueryTime: Date = .distantPast
        private var lastProcessTime: TimeInterval = 0
        private let ciContext = CIContext(options: nil) // Reuse CIContext

        // Florence-2 casual-scan throttle: avoid flooding the server with
        // descriptions of the same scene every frame.
        private var isFlorenceBusy = false
        private var lastFlorenceScanTime: TimeInterval = 0
        private let florenceCooldown: TimeInterval = 5.0
        private let maxCropsPerFlorenceBatch = 3

        // Throttle to 1 frame every 1.5 seconds for network efficiency
        private let processingInterval: TimeInterval = 1.5
        
        init(_ parent: ARCameraView) {
            self.parent = parent
        }
        
        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            let currentTime = ProcessInfo.processInfo.systemUptime
            
            // Throttle frame processing to avoid spamming the YOLO backend
            guard !isProcessingFrame, (currentTime - lastProcessTime) >= processingInterval else { return }
            
            isProcessingFrame = true
            lastProcessTime = currentTime
            
            // Dispatch to background thread to process the image
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.processFrame(frame)
            }
        }
        
        /// Applies the camera's .right orientation to produce a portrait-oriented CGImage.
        /// The raw camera buffer is landscape; this bakes in the 90° rotation so EdgeSAM
        /// mask coordinates align directly with the portrait display.
        private func createOrientedCGImage(_ landscapeCGImage: CGImage) -> CGImage? {
            let uiImage = UIImage(cgImage: landscapeCGImage, scale: 1.0, orientation: .right)
            UIGraphicsBeginImageContextWithOptions(uiImage.size, true, 1.0)
            uiImage.draw(in: CGRect(origin: .zero, size: uiImage.size))
            let oriented = UIGraphicsGetImageFromCurrentImageContext()
            UIGraphicsEndImageContext()
            return oriented?.cgImage
        }

        private func processFrame(_ frame: ARFrame) {
            // 1. Convert ARFrame (CVPixelBuffer) to UIImage
            let pixelBuffer = frame.capturedImage
            let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            
            // Rotate the image to match portrait orientation if needed (typically right)
            guard let cgImage = self.ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                DispatchQueue.main.async {
                    self.parent.errorMessage = "Failed to process camera frame. ciContext error."
                }
                self.isProcessingFrame = false
                return
            }
            
            // Convert to UIImage
            let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
            
            // 2. Send the image to the local Unified Vision Engine
            Task {
                do {
                    let trimmedTarget = self.parent.targetItem.trimmingCharacters(in: .whitespacesAndNewlines)

                    if trimmedTarget.isEmpty {
                        // CASUAL SCAN: Class-Agnostic Object Detection (EdgeSAM)
                        // The raw cgImage is landscape (camera sensor orientation).
                        // Orient it to portrait so EdgeSAM mask coords match the screen.
                        let orientedCGImage = self.createOrientedCGImage(cgImage) ?? cgImage
                        let boundingBoxes = try await VisionManager.shared.findAnyObject(in: orientedCGImage)

                        if !boundingBoxes.isEmpty {
                            // Crop the raw CGImages off the main thread so Florence
                            // has something to chew on while the UI updates.
                            let imageWidth = CGFloat(orientedCGImage.width)
                            let imageHeight = CGFloat(orientedCGImage.height)

                            var cgCrops: [CGImage] = []
                            var uiCrops: [UIImage] = []
                            var keptBoxes: [CGRect] = []
                            for box in boundingBoxes {
                                let standardRect = CGRect(
                                    x: box.minX * imageWidth,
                                    y: box.minY * imageHeight,
                                    width: box.width * imageWidth,
                                    height: box.height * imageHeight
                                )
                                if let croppedCG = orientedCGImage.cropping(to: standardRect) {
                                    cgCrops.append(croppedCG)
                                    uiCrops.append(UIImage(cgImage: croppedCG))
                                    keptBoxes.append(box)
                                }
                            }

                            // Raycast each bounding box's center on the main
                            // actor so Florence gets a real surface label
                            // alongside the crop.
                            let surfaceLabels: [String?] = await MainActor.run {
                                keptBoxes.map { self.raycastSurfaceLabel(forNormalizedRect: $0) }
                            }

                            let cropsWithSurface: [(CGImage, String?)] = zip(cgCrops, surfaceLabels).map { ($0, $1) }

                            // Fire-and-forget: hand the crops to Florence-2 for
                            // description, DB persistence, and JSONL logging.
                            self.processCropsWithFlorence(cropsWithSurface)

                            DispatchQueue.main.async {
                                self.parent.detectedObjectName = "Object"
                                self.parent.isItemFound = true
                                self.parent.errorMessage = nil
                                self.isProcessingFrame = false

                                // Mask coords are in portrait space (y=0 at top),
                                // directly matching SwiftUI's coordinate system.
                                self.parent.boundingBoxes = boundingBoxes
                                self.parent.capturedImages = uiCrops
                            }
                        } else {
                            DispatchQueue.main.async {
                                self.isProcessingFrame = false
                                self.parent.isItemFound = false
                                self.parent.boundingBoxes = []
                                self.parent.capturedImages = []
                            }
                        }
                    } else {
                        // TARGETED SEARCH: YOLO Object Detection
                        let observations = try await VisionManager.shared.detectObjects(in: pixelBuffer)

                        let bestMatch = observations.first(where: { 
                            let label = $0.labels.first?.identifier.lowercased() ?? ""
                            return label.contains(trimmedTarget.lowercased()) 
                        })

                        if let object = bestMatch, let bestLabel = object.labels.first {

                            // Calculate Bounding Box (Vision framework normalized coordinates)
                            let visionRect = object.boundingBox
                            let normalizedRect = CGRect(
                                x: visionRect.minX,
                                y: 1.0 - visionRect.maxY, // Flip Y-axis
                                width: visionRect.width,
                                height: visionRect.height
                            )

                            // **Phase 4: Live Verification against Vector Fingerprint**
                            var isConfirmedMatch = true // Assume true unless we are verifying a specific memory
                            var aiGuidanceUpdate: String? = nil
                            var detectedSurfaceUpdate: String? = nil
                            var foundItem3DPositionUpdate: SIMD3<Float>? = nil

                        if let storedMemory = self.parent.targetMemory {
                            // Extract the image crop
                            let imageWidth = CGFloat(cgImage.width)
                            let imageHeight = CGFloat(cgImage.height)

                            let standardRect = CGRect(
                                x: visionRect.minX * imageWidth,
                                y: (1.0 - visionRect.maxY) * imageHeight,
                                width: visionRect.width * imageWidth,
                                height: visionRect.height * imageHeight
                            )

                            // Apply the same 3x crop used during passive indexing
                            let expandedRect = standardRect.insetBy(dx: -standardRect.width, dy: -standardRect.height)
                            let finalCropRect = expandedRect.intersection(CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight))

                            if let croppedCGImage = cgImage.cropping(to: finalCropRect) {
                                do {
                                    // Generate LIVE CLIP embedding for the object we just saw
                                    let liveEmbedding = try await VisionManager.shared.generateEmbedding(for: croppedCGImage)

                                    // Retrieve the STORED CLIP embedding from the database BLOB
                                    let storedVector = storedMemory.embedding.withUnsafeBytes { rawBufferPointer -> [Float] in
                                        let floatPointer = rawBufferPointer.bindMemory(to: Float.self)
                                        return Array(floatPointer)
                                    }

                                    // Compare them rapidly using Accelerate
                                    let similarityScore = await SearchService.shared.compare(liveEmbedding: liveEmbedding, storedEmbedding: storedVector)

                                    // High confidence threshold to ensure it's *the exact same* item
                                    if similarityScore < 0.75 {
                                        isConfirmedMatch = false
                                        print("Item failed vector verification. Score: \(similarityScore). Not the right \(bestLabel.identifier).")
                                    } else {
                                        print("✅ Fingerprint verified! Exact match score: \(similarityScore)")
                                    }
                                } catch {
                                    print("Failed to verify embedding during live scan: \(error)")
                                    isConfirmedMatch = false
                                }
                            }
                        }

                        // If it's the exact item we want, highlight it!
                        if isConfirmedMatch {

                            // **Phase 3: LiDAR Raycast** (Unchanged)
                            // We do this on the main thread because it interacts with the ARView session
                            await MainActor.run {
                                if let arView = self.arView {
                                    let centerPoint = CGPoint(
                                        x: normalizedRect.midX * arView.bounds.width,
                                        y: normalizedRect.midY * arView.bounds.height
                                    )

                                    guard let raycastQuery = arView.raycastQuery(from: centerPoint, allowing: .estimatedPlane, alignment: .any) else { return }

                                    let results = arView.session.raycast(raycastQuery)
                                    if let firstResult = results.first {
                                        let position = simd_make_float3(
                                            firstResult.worldTransform.columns.3.x,
                                            firstResult.worldTransform.columns.3.y,
                                            firstResult.worldTransform.columns.3.z
                                        )
                                        foundItem3DPositionUpdate = position

                                        if let planeAnchor = firstResult.anchor as? ARPlaneAnchor {
                                            if planeAnchor.alignment == .vertical {
                                                detectedSurfaceUpdate = "Wall / Vertical Surface"
                                            } else if planeAnchor.alignment == .horizontal {
                                                let cameraY = arView.session.currentFrame?.camera.transform.columns.3.y ?? 0
                                                if (cameraY - position.y) > 1.2 { 
                                                    detectedSurfaceUpdate = "Floor"
                                                } else {
                                                    detectedSurfaceUpdate = "Table / Shelf / Horizontal Surface"
                                                }
                                            }
                                        } else {
                                            detectedSurfaceUpdate = "Unknown Surface"
                                        }
                                    }
                                }
                            }

                            // **Phase 5: Live Spatial Guidance via Reasoner (Florence-2)**
                            if abs(self.lastFlorenceQueryTime.timeIntervalSinceNow) > 5.0 {
                                self.lastFlorenceQueryTime = Date()
                                do {
                                    let guidance = try await ReasonerService.shared.reason(
                                        about: cgImage, // Pass full frame for spatial awareness
                                        question: "Describe the exact position of the \(bestLabel.identifier) in this image relative to the camera center, giving directions like 'move left' or 'look down'."
                                    )
                                    aiGuidanceUpdate = guidance
                                } catch {
                                    print("Florence Guidance failed: \(error)")
                                }
                            }
                        }

                        // Push all UI state changes back to Main Thread
                        DispatchQueue.main.async {
                            self.isProcessingFrame = false
                            self.parent.errorMessage = nil

                            if isConfirmedMatch {
                                self.parent.isItemFound = true
                                self.parent.detectedObjectName = bestLabel.identifier
                                self.parent.boundingBoxes = [normalizedRect]
                                self.parent.foundItem3DPosition = foundItem3DPositionUpdate
                                self.parent.detectedSurface = detectedSurfaceUpdate

                                if let guidance = aiGuidanceUpdate {
                                    NotificationCenter.default.post(name: NSNotification.Name("LiveGuidanceUpdate"), object: guidance)
                                }
                            } else {
                                // It was a YOLO match but failed the exact Vector Fingerprint verify.
                                self.parent.isItemFound = false
                                self.parent.boundingBoxes = []
                                self.parent.capturedImages = []
                                self.parent.foundItem3DPosition = nil
                                self.parent.detectedSurface = nil
                            }
                        }

                        // Passive Indexing for Casual Scan (happens in background)
                        if trimmedTarget.isEmpty {
                            // We now use class-agnostic VNGenerateObjectnessBasedBoundingBoxRequest via RoomScan
                            // instead of passing every YOLO frame into indexMemory here.
                        }
                        
                    } else {
                        DispatchQueue.main.async {
                            self.isProcessingFrame = false
                            self.parent.errorMessage = nil
                            self.parent.isItemFound = false
                            self.parent.boundingBoxes = []
                            self.parent.capturedImages = []
                            self.parent.foundItem3DPosition = nil
                            self.parent.detectedSurface = nil
                        }
                        }
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.isProcessingFrame = false
                        // Ignore model errors since they may just be missing loading states for this prototype
                        self.parent.errorMessage = "VisionManager Error: \(error.localizedDescription)"
                    }
                }
            }
        }

        // MARK: - Florence-2 Casual-Scan Pipeline

        /// Sends the latest EdgeSAM crops to the Florence-2 HTTP server for
        /// description, persists the result to the semantic_memory table, and
        /// appends a JSONL entry to `Documents/Florence_Logs/descriptions.jsonl`
        /// for review in the Files app.
        ///
        /// The method is gated by `florenceCooldown` and `isFlorenceBusy` so
        /// the network path never piles up behind the frame pump.
        ///
        /// - Parameter cropsWithSurface: Each entry pairs a cropped CGImage
        ///   with the surface label derived from a LiDAR raycast against the
        ///   crop's center (or `nil` if the raycast missed). The user-supplied
        ///   zone tag (UserDefaults["current_zone_tag"]) is appended to make
        ///   the final `location_tag` like "Floor in Second floor stairs".
        private func processCropsWithFlorence(_ cropsWithSurface: [(CGImage, String?)]) {
            guard !cropsWithSurface.isEmpty else { return }

            let now = ProcessInfo.processInfo.systemUptime
            guard !isFlorenceBusy, (now - lastFlorenceScanTime) >= florenceCooldown else {
                return
            }
            isFlorenceBusy = true
            lastFlorenceScanTime = now

            // Rank crops largest-first so small noise regions get processed last.
            let snapshot = cropsWithSurface
                .sorted { lhs, rhs in
                    lhs.0.width * lhs.0.height > rhs.0.width * rhs.0.height
                }
                .prefix(maxCropsPerFlorenceBatch)
                .map { $0 }

            // Snapshot the manual zone tag once so the same value is used for
            // every crop in this batch.
            let zoneTag = UserDefaults.standard.string(forKey: "current_zone_tag")

            Task.detached(priority: .utility) { [weak self] in
                defer {
                    DispatchQueue.main.async {
                        self?.isFlorenceBusy = false
                    }
                }

                for (cgCrop, surfaceLabel) in snapshot {
                    let combinedTag = Self.combinedLocationTag(surface: surfaceLabel, zone: zoneTag)

                    let started = Date()
                    let describeResult: ReasonerService.FlorenceDescription
                    do {
                        describeResult = try await ReasonerService.shared.describe(
                            image: cgCrop,
                            locationTag: combinedTag
                        )
                    } catch {
                        print("⚠️ [Florence] describe failed: \(error.localizedDescription)")
                        continue
                    }
                    let latencyMs = Int(Date().timeIntervalSince(started) * 1000)
                    print("🧠 [Florence] (\(latencyMs)ms) [\(combinedTag ?? "no-loc")] \(describeResult.description)")

                    // CLIP embedding for future vector search. Non-fatal on failure.
                    var embedding: [Float] = []
                    do {
                        embedding = try await VisionManager.shared.generateEmbedding(for: cgCrop)
                    } catch {
                        print("⚠️ [Florence] embedding failed: \(error.localizedDescription)")
                    }

                    // Persist to SQLite semantic_memory.
                    do {
                        try await PersistenceService.shared.saveMemory(
                            label: describeResult.description,
                            embedding: embedding,
                            contextImage: cgCrop,
                            locationTag: combinedTag
                        )
                    } catch {
                        print("⚠️ [Florence] DB save failed: \(error.localizedDescription)")
                    }

                    // Append a JSONL line + save the crop so the user can
                    // scroll through results in Files.app.
                    do {
                        _ = try await DescriptionLogService.shared.log(
                            description: describeResult.description,
                            task: describeResult.task,
                            image: cgCrop,
                            locationTag: combinedTag,
                            latencyMs: latencyMs
                        )
                    } catch {
                        print("⚠️ [Florence] log write failed: \(error.localizedDescription)")
                    }

                    // Broadcast to any listening view (e.g. BackgroundScanView).
                    let payload: [String: Any] = [
                        "description": describeResult.description,
                        "task": describeResult.task,
                        "latencyMs": latencyMs,
                        "locationTag": combinedTag ?? "",
                    ]
                    await MainActor.run {
                        NotificationCenter.default.post(
                            name: .florenceDescribedItem,
                            object: nil,
                            userInfo: payload
                        )
                    }
                }
            }
        }

        /// Synthesize a single human-readable location tag from a raycasted
        /// surface label and a user-typed zone tag.
        private static func combinedLocationTag(surface: String?, zone: String?) -> String? {
            let trimmedZone = zone?.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedSurface = surface?.trimmingCharacters(in: .whitespacesAndNewlines)
            let zoneOK = !(trimmedZone?.isEmpty ?? true)
            let surfaceOK = !(trimmedSurface?.isEmpty ?? true)

            switch (surfaceOK, zoneOK) {
            case (true, true):  return "\(trimmedSurface!) in \(trimmedZone!)"
            case (true, false): return trimmedSurface
            case (false, true): return trimmedZone
            case (false, false): return nil
            }
        }

        /// Run a single LiDAR/plane raycast against the center of `rect` and
        /// describe what surface the camera is pointing at.
        ///
        /// Must be called on the main actor because it touches `ARSCNView`.
        @MainActor
        fileprivate func raycastSurfaceLabel(forNormalizedRect rect: CGRect) -> String? {
            guard let arView = self.arView else { return nil }
            let centerPoint = CGPoint(
                x: rect.midX * arView.bounds.width,
                y: rect.midY * arView.bounds.height
            )
            guard let raycastQuery = arView.raycastQuery(
                from: centerPoint,
                allowing: .estimatedPlane,
                alignment: .any
            ) else { return nil }

            let results = arView.session.raycast(raycastQuery)
            guard let firstResult = results.first else { return nil }

            if let planeAnchor = firstResult.anchor as? ARPlaneAnchor {
                if planeAnchor.alignment == .vertical {
                    return "Wall"
                }
                if planeAnchor.alignment == .horizontal {
                    let cameraY = arView.session.currentFrame?.camera.transform.columns.3.y ?? 0
                    let position = firstResult.worldTransform.columns.3
                    if (cameraY - position.y) > 1.2 {
                        return "Floor"
                    } else {
                        return "Table / Shelf"
                    }
                }
            }
            return "Surface"
        }
    }
}

extension Notification.Name {
    /// Posted after Florence-2 finishes describing a crop from the casual-scan pipeline.
    /// `userInfo` contains "description" (String), "task" (String), "latencyMs" (Int).
    static let florenceDescribedItem = Notification.Name("FlorenceDescribedItem")
}
