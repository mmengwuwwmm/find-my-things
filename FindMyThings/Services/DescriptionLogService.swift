import Foundation
import UIKit
import CoreGraphics

/// Writes Florence-2 descriptions + the originating crop JPEGs to the app's
/// Documents folder so the user can review them via the Files app.
///
/// Layout inside `Documents/`:
///   Florence_Logs/
///     descriptions.jsonl          — one JSON object per line
///     crops/
///       2026-04-10T09-31-22Z_ab12cd.jpg
actor DescriptionLogService {
    static let shared = DescriptionLogService()

    private let fileManager = FileManager.default
    private let folderName = "Florence_Logs"
    private let cropsFolderName = "crops"
    private let logFileName = "descriptions.jsonl"

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private init() {}

    struct LogEntry: Codable {
        var timestamp: String
        var description: String
        var task: String
        var locationTag: String?
        var cropFile: String
        var source: String
        var latencyMs: Int?

        enum CodingKeys: String, CodingKey {
            case timestamp
            case description
            case task
            case locationTag = "location_tag"
            case cropFile = "crop_file"
            case source
            case latencyMs = "latency_ms"
        }
    }

    /// Save a crop JPEG and append its Florence-2 description to the JSONL log.
    /// - Returns: The absolute URL of the log file on success.
    @discardableResult
    func log(
        description: String,
        task: String,
        image: CGImage,
        locationTag: String?,
        latencyMs: Int?
    ) throws -> URL {
        let (logsDir, cropsDir) = try prepareDirectories()

        // 1. Save the crop JPEG so each description has a visual counterpart.
        let tsStamp = isoFormatter.string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let cropFilename = "\(tsStamp)_\(UUID().uuidString.prefix(6)).jpg"
        let cropURL = cropsDir.appendingPathComponent(cropFilename)

        let ui = UIImage(cgImage: image)
        if let jpeg = ui.jpegData(compressionQuality: 0.85) {
            try jpeg.write(to: cropURL, options: .atomic)
        }

        // 2. Append a JSON line to descriptions.jsonl.
        let entry = LogEntry(
            timestamp: isoFormatter.string(from: Date()),
            description: description,
            task: task,
            locationTag: locationTag,
            cropFile: "\(cropsFolderName)/\(cropFilename)",
            source: "iOS",
            latencyMs: latencyMs
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        var data = try encoder.encode(entry)
        data.append(Data("\n".utf8))

        let logURL = logsDir.appendingPathComponent(logFileName)
        if fileManager.fileExists(atPath: logURL.path) {
            let handle = try FileHandle(forWritingTo: logURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: logURL, options: .atomic)
        }

        return logURL
    }

    /// Expose the log file URL so the UI can show a "Reveal in Files" hint.
    func logFileURL() throws -> URL {
        try prepareDirectories().logs.appendingPathComponent(logFileName)
    }

    private func prepareDirectories() throws -> (logs: URL, crops: URL) {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw CocoaError(.fileNoSuchFile)
        }
        let logsDir = documents.appendingPathComponent(folderName, isDirectory: true)
        if !fileManager.fileExists(atPath: logsDir.path) {
            try fileManager.createDirectory(at: logsDir, withIntermediateDirectories: true)
        }
        let cropsDir = logsDir.appendingPathComponent(cropsFolderName, isDirectory: true)
        if !fileManager.fileExists(atPath: cropsDir.path) {
            try fileManager.createDirectory(at: cropsDir, withIntermediateDirectories: true)
        }
        return (logsDir, cropsDir)
    }
}
