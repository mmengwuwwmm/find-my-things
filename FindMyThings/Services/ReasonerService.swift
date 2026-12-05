import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Service responsible for running Florence-2 Vision-Language reasoning over cropped
/// context images.
///
/// Florence-2 uses a custom DaViT vision encoder and an autoregressive BART-style
/// decoder, neither of which converts cleanly to Core ML. Instead we run the model
/// in Python on the dev machine via `florence_server.py` and the iOS app POSTs
/// JPEG crops to `POST /describe`. The server also writes every description it
/// emits to `florence_logs/descriptions.jsonl` on the dev machine for review.
actor ReasonerService {
    static let shared = ReasonerService()

    // MARK: - Config

    /// Endpoint of the Florence-2 HTTP server.
    ///
    /// Resolution order:
    /// 1. UserDefaults key `florence_endpoint` (for runtime tweaks)
    /// 2. Info.plist key `FLORENCE_ENDPOINT`
    /// 3. Hard-coded default `http://127.0.0.1:8000` (works in the simulator;
    ///    on a real device set the dev machine's LAN IP).
    private var endpoint: URL {
        if let override = UserDefaults.standard.string(forKey: "florence_endpoint"),
           let url = URL(string: override) {
            return url
        }
        if let infoValue = Bundle.main.object(forInfoDictionaryKey: "FLORENCE_ENDPOINT") as? String,
           let url = URL(string: infoValue) {
            return url
        }
        return URL(string: "http://127.0.0.1:8000")!
    }

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private init() {}

    /// Kept for API compatibility with the old prototype; the real model now
    /// lives in a separate process so there's nothing to warm up here.
    func setupModels() async throws {
        // Optional: ping /health to surface a clear log if the server is down.
        var request = URLRequest(url: endpoint.appendingPathComponent("health"))
        request.httpMethod = "GET"
        request.timeoutInterval = 2
        do {
            let (_, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                print("🧠 [Reasoner] Florence-2 server reachable at \(endpoint)")
            } else {
                print("⚠️ [Reasoner] Florence-2 server responded with non-200 at \(endpoint)")
            }
        } catch {
            print("⚠️ [Reasoner] Florence-2 server not reachable at \(endpoint): \(error.localizedDescription)")
        }
    }

    // MARK: - Response model

    struct FlorenceDescription: Decodable, Sendable {
        let timestamp: String
        let task: String
        let description: String
        let locationTag: String?
        let source: String?
        let cropFile: String?
        let imageSize: [Int]?
        let latencyMs: Int?

        enum CodingKeys: String, CodingKey {
            case timestamp
            case task
            case description
            case locationTag = "location_tag"
            case source
            case cropFile = "crop_file"
            case imageSize = "image_size"
            case latencyMs = "latency_ms"
        }
    }

    // MARK: - Public API

    /// Describe a cropped object image via Florence-2.
    /// - Parameters:
    ///   - image: The cropped object image (typically one of the EdgeSAM crops).
    ///   - task: Florence-2 task prompt. Defaults to `<MORE_DETAILED_CAPTION>`.
    ///   - locationTag: Optional context tag (e.g., "second floor stairs").
    /// - Returns: Parsed response including the description string and metadata.
    func describe(
        image: CGImage,
        task: String = "<MORE_DETAILED_CAPTION>",
        locationTag: String? = nil
    ) async throws -> FlorenceDescription {
        guard let jpegData = Self.jpegData(from: image, quality: 0.85) else {
            throw ReasonerError.imageEncodingFailed
        }

        let url = endpoint.appendingPathComponent("describe")
        let boundary = "Boundary-\(UUID().uuidString)"

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append(Self.multipartField(name: "task", value: task, boundary: boundary))
        body.append(Self.multipartField(name: "source", value: "iOS", boundary: boundary))
        if let tag = locationTag, !tag.isEmpty {
            body.append(Self.multipartField(name: "location_tag", value: tag, boundary: boundary))
        }
        body.append(Self.multipartFile(
            name: "image",
            filename: "crop.jpg",
            mimeType: "image/jpeg",
            data: jpegData,
            boundary: boundary
        ))
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ReasonerError.serverError(-1)
            }
            guard (200..<300).contains(http.statusCode) else {
                throw ReasonerError.serverError(http.statusCode)
            }
            return try JSONDecoder().decode(FlorenceDescription.self, from: data)
        } catch let error as ReasonerError {
            throw error
        } catch {
            throw ReasonerError.transport(error)
        }
    }

    /// Back-compat wrapper used by older call-sites (`SearchStrategyViewModel`, the
    /// targeted-search path in `ARCameraView`). Maps free-form questions to a
    /// Florence-2 task token and returns just the description string.
    func reason(about image: CGImage, question: String) async throws -> String {
        let task = Self.taskForQuestion(question)
        let result = try await describe(image: image, task: task)
        return result.description
    }

    // MARK: - Private helpers

    private static func taskForQuestion(_ question: String) -> String {
        let lower = question.lowercased()
        if lower.contains("where") || lower.contains("position") || lower.contains("move") || lower.contains("direction") {
            return "<DETAILED_CAPTION>"
        }
        if lower.contains("detect") || lower.contains("bounding") || lower.contains("objects") {
            return "<OD>"
        }
        return "<MORE_DETAILED_CAPTION>"
    }

    private static func jpegData(from image: CGImage, quality: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    private static func multipartField(name: String, value: String, boundary: String) -> Data {
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
        body.append("\(value)\r\n".data(using: .utf8)!)
        return body
    }

    private static func multipartFile(
        name: String,
        filename: String,
        mimeType: String,
        data: Data,
        boundary: String
    ) -> Data {
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        return body
    }
}

enum ReasonerError: Error, LocalizedError {
    case imageEncodingFailed
    case serverError(Int)
    case transport(Error)

    var errorDescription: String? {
        switch self {
        case .imageEncodingFailed:
            return "Failed to encode crop to JPEG"
        case .serverError(let code):
            return "Florence-2 server returned HTTP \(code)"
        case .transport(let error):
            return "Florence-2 transport error: \(error.localizedDescription)"
        }
    }
}
