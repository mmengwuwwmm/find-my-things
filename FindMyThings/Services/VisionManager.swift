import CoreML
import Vision
import Foundation

/// Singleton manager for CoreML models, heavily optimized for the Apple Neural Engine (ANE).
/// Enforces the "Main Thread Rule" by running on a background Actor.
actor VisionManager {
    static let shared = VisionManager()
    
    // CoreML Model References (Lazy Loaded)
    private var yoloModel: VNCoreMLModel?
    private var clipModel: VNCoreMLModel?
    private var edgeSAMEncoderModel: VNCoreMLModel?
    private var edgeSAMDecoderMLModel: MLModel?
    private var edgeSAMDecoderModel: VNCoreMLModel?
    
    private var edgeSAMEncoderMLModel: MLModel?
    
    private init() {
        // Private initialization for Singleton
    }
    
    /// Loads models with ANE configuration
    func setupModels() async throws {
        // Models are now lazily loaded on demand to save RAM.
    }
    
    // MARK: - Lazy Loaders
    
    private func getYoloModel() async throws -> VNCoreMLModel {
        if let model = yoloModel { return model }
        
        let config = MLModelConfiguration()
        config.computeUnits = .all 
        let yolo = try YOLO26Nano(configuration: config)
        let vnModel = try VNCoreMLModel(for: yolo.model)
        self.yoloModel = vnModel
        return vnModel
    }
    
    private func getClipModel() async throws -> VNCoreMLModel {
        if let model = clipModel { return model }
        
        let config = MLModelConfiguration()
        config.computeUnits = .all 
        let clip = try MobileCLIP(configuration: config)
        let vnModel = try VNCoreMLModel(for: clip.model)
        self.clipModel = vnModel
        return vnModel
    }
    
    private func getEdgeSAMEncoderModel() async throws -> VNCoreMLModel {
        // Keep this signature for backwards compatibility if needed elsewhere
        if let model = edgeSAMEncoderModel { return model }
        let sam = try await getEdgeSAMEncoderMLModel()
        let vnModel = try VNCoreMLModel(for: sam)
        self.edgeSAMEncoderModel = vnModel
        return vnModel
    }

    private func getEdgeSAMEncoderMLModel() async throws -> MLModel {
        if let model = edgeSAMEncoderMLModel { return model }
        
        let config = MLModelConfiguration()
        config.computeUnits = .all
        
        guard let url = Bundle.main.url(forResource: "edge_sam_3x_encoder", withExtension: "mlmodelc") else {
            throw VisionError.modelsNotLoaded
        }
        
        let sam = try MLModel(contentsOf: url, configuration: config)
        self.edgeSAMEncoderMLModel = sam
        return sam
    }

    private func getEdgeSAMDecoderMLModel() async throws -> MLModel {
        if let model = edgeSAMDecoderMLModel { return model }
        
        let config = MLModelConfiguration()
        config.computeUnits = .all
        
        guard let url = Bundle.main.url(forResource: "edge_sam_3x_decoder", withExtension: "mlmodelc") else {
            throw VisionError.modelsNotLoaded
        }
        
        let sam = try MLModel(contentsOf: url, configuration: config)
        self.edgeSAMDecoderMLModel = sam
        return sam
    }
    
    // MARK: - Detection & Embedding
    
    func detectObjects(in frame: CVPixelBuffer) async throws -> [VNRecognizedObjectObservation] {
        let model = try await getYoloModel()
        
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        
        let handler = VNImageRequestHandler(cvPixelBuffer: frame, options: [:])
        try handler.perform([request])
        
        guard let results = request.results as? [VNRecognizedObjectObservation] else {
            return []
        }
        return results
    }
    
    func generateEmbedding(for image: CGImage) async throws -> [Float] {
        let model = try await getClipModel()
        
        let request = VNCoreMLRequest(model: model)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        
        try handler.perform([request])
        
        guard let results = request.results as? [VNCoreMLFeatureValueObservation],
              let multiArray = results.first?.featureValue.multiArrayValue else {
            throw VisionError.embeddingFailed
        }
        
        let length = multiArray.count
        let pointer = multiArray.dataPointer.bindMemory(to: Float.self, capacity: length)
        return Array(UnsafeBufferPointer(start: pointer, count: length))
    }
    
    func generateTextEmbedding(for query: String) async throws -> [Float] {
        print("⚠️ Using dummy text embedding for query: \(query)")
        return [Float](repeating: 0.1, count: 512) 
    }
    
    // MARK: - Passive Scanning (Class-Agnostic)
    
    private func cgImageToMLMultiArray(_ cgImage: CGImage) throws -> MLMultiArray {
        // EdgeSAM expects a 1x3x1024x1024 float32 tensor normalized 0-1
        let width = 1024
        let height = 1024
        
        // Context to draw the resized image
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        let bitsPerComponent = 8
        
        var rawData = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        guard let context = CGContext(data: &rawData, width: width, height: height,
                                      bitsPerComponent: bitsPerComponent, bytesPerRow: bytesPerRow,
                                      space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw VisionError.embeddingFailed
        }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        // Convert to MLMultiArray (Shape: 1x3x1024x1024)
        let multiArray = try MLMultiArray(shape: [1, 3, NSNumber(value: height), NSNumber(value: width)], dataType: .float32)
        
        // ImageNet normalization — SAM's preprocess() is NOT baked into the CoreML encoder.
        // The export uses forward_dummy_encoder which calls image_encoder(x) directly,
        // skipping preprocess(). We must apply it here.
        // SAM pixel_mean=[123.675, 116.28, 103.53], pixel_std=[58.395, 57.12, 57.375]
        let mean: [Float32] = [0.485, 0.456, 0.406]  // pixel_mean / 255
        let std: [Float32]  = [0.229, 0.224, 0.225]   // pixel_std / 255

        for y in 0..<height {
            for x in 0..<width {
                let pixelIndex = (y * width + x) * 4
                let r = (Float32(rawData[pixelIndex])     / 255.0 - mean[0]) / std[0]
                let g = (Float32(rawData[pixelIndex + 1]) / 255.0 - mean[1]) / std[1]
                let b = (Float32(rawData[pixelIndex + 2]) / 255.0 - mean[2]) / std[2]

                multiArray[[0, 0, NSNumber(value: y), NSNumber(value: x)]] = NSNumber(value: r)
                multiArray[[0, 1, NSNumber(value: y), NSNumber(value: x)]] = NSNumber(value: g)
                multiArray[[0, 2, NSNumber(value: y), NSNumber(value: x)]] = NSNumber(value: b)
            }
        }
        
        return multiArray
    }
    
    /// Finds bounding boxes for ANY object in the image using EdgeSAM's "Segment Everything" approach.
    /// Mirrors the logic in SamAutomaticMaskGenerator: grid prompts → filter → NMS.
    func findAnyObject(in image: CGImage) async throws -> [CGRect] {
        let encoderMLModel = try await getEdgeSAMEncoderMLModel()
        let decoderMLModel = try await getEdgeSAMDecoderMLModel()

        // 1. Run Image Encoder (with proper ImageNet normalization applied in cgImageToMLMultiArray)
        let inputTensor = try cgImageToMLMultiArray(image)
        let encoderProvider = try MLDictionaryFeatureProvider(dictionary: ["image": inputTensor])
        let encoderOutput = try await encoderMLModel.prediction(from: encoderProvider)

        guard let imageEmbeddings = encoderOutput.featureValue(for: "image_embeddings")?.multiArrayValue else {
            return []
        }

        // 2. Iterate a grid of point prompts through the decoder.
        // 8×8 = 64 points gives good coverage for cluttered home scenes.
        // The decoder must run per-point because the CoreML model lacks a batch dimension.
        let gridSize = 8
        let step = 1024.0 / Double(gridSize + 1)

        var candidates: [(box: CGRect, score: Float)] = []

        let maskH = 256
        let maskW = 256
        let maskPixels = maskH * maskW

        for row in 1...gridSize {
            for col in 1...gridSize {
                let x = Double(col) * step
                let y = Double(row) * step

                let singleCoord = try MLMultiArray(shape: [1, 1, 2], dataType: .float32)
                singleCoord[[0, 0, 0]] = NSNumber(value: x)
                singleCoord[[0, 0, 1]] = NSNumber(value: y)

                let singleLabel = try MLMultiArray(shape: [1, 1], dataType: .float32)
                singleLabel[[0, 0]] = NSNumber(value: 1.0) // positive prompt

                let decoderProvider = try MLDictionaryFeatureProvider(dictionary: [
                    "image_embeddings": imageEmbeddings,
                    "point_coords": singleCoord,
                    "point_labels": singleLabel
                ])

                let decoderOutput = try await decoderMLModel.prediction(from: decoderProvider)

                guard let maskArray = decoderOutput.featureValue(for: "masks")?.multiArrayValue,
                      let scoreArray = decoderOutput.featureValue(for: "scores")?.multiArrayValue else {
                    continue
                }

                // Process ALL 4 mask candidates per point (different granularity levels:
                // whole object, sub-part, larger region, etc.). NMS deduplicates overlaps.
                let scorePointer = scoreArray.dataPointer.bindMemory(to: Float32.self, capacity: 4)
                let pointer = maskArray.dataPointer.bindMemory(to: Float32.self, capacity: 4 * maskPixels)

                for maskIdx in 0..<4 {
                    let maskScore = scorePointer[maskIdx]

                    // pred_iou_thresh filter (matches reference default of 0.88)
                    if maskScore < 0.88 { continue }

                    let layerOffset = maskIdx * maskPixels
                    var minX = maskW, minY = maskH, maxX = 0, maxY = 0
                    var countBase = 0   // pixels > 0.0  (standard threshold)
                    var countHigh = 0   // pixels > 1.0  (shifted up by stability_score_offset)
                    var countLow  = 0   // pixels > -1.0 (shifted down by stability_score_offset)

                    for py in 0..<maskH {
                        for px in 0..<maskW {
                            let val = pointer[layerOffset + py * maskW + px]
                            if val > -1.0 { countLow += 1 }
                            if val > 0.0 {
                                countBase += 1
                                if px < minX { minX = px }
                                if px > maxX { maxX = px }
                                if py < minY { minY = py }
                                if py > maxY { maxY = py }
                            }
                            if val > 1.0 { countHigh += 1 }
                        }
                    }

                    // Stability score: IoU between mask@(thresh+offset) and mask@(thresh-offset)
                    let stabilityScore: Float = countLow > 0 ? Float(countHigh) / Float(countLow) : 0
                    if stabilityScore < 0.90 { continue }

                    // min_mask_region_area filter (reject tiny noise regions)
                    if countBase < 100 { continue }

                    // Max-area filter: reject masks that cover most of the image (background)
                    let areaRatio = Float(countBase) / Float(maskPixels)
                    if areaRatio > 0.80 { continue }

                    guard minX <= maxX && minY <= maxY else { continue }

                    let box = CGRect(
                        x: CGFloat(minX) / CGFloat(maskW),
                        y: CGFloat(minY) / CGFloat(maskH),
                        width: CGFloat(maxX - minX) / CGFloat(maskW),
                        height: CGFloat(maxY - minY) / CGFloat(maskH)
                    )
                    candidates.append((box: box, score: maskScore))
                }
            }
        }

        // 3. Non-Maximum Suppression to remove duplicate overlapping boxes
        return applyNMS(candidates, iouThreshold: 0.7)
    }

    // MARK: - Non-Maximum Suppression

    /// Greedy NMS: keep highest-score box, suppress overlapping boxes above iouThreshold.
    private func applyNMS(_ detections: [(box: CGRect, score: Float)], iouThreshold: Float) -> [CGRect] {
        let sorted = detections.sorted { $0.score > $1.score }
        var kept: [CGRect] = []

        for detection in sorted {
            let dominated = kept.contains { existing in
                computeIoU(existing, detection.box) > iouThreshold
            }
            if !dominated {
                kept.append(detection.box)
            }
        }
        return kept
    }

    private func computeIoU(_ a: CGRect, _ b: CGRect) -> Float {
        let intersection = a.intersection(b)
        guard !intersection.isNull else { return 0 }
        let interArea = intersection.width * intersection.height
        let unionArea = a.width * a.height + b.width * b.height - interArea
        guard unionArea > 0 else { return 0 }
        return Float(interArea / unionArea)
    }
}

enum VisionError: Error {
    case modelsNotLoaded
    case embeddingFailed
}
