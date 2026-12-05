import Foundation
import GRDB
import UIKit

/// Service responsible for handling data persistence into the local GRDB SQLite database.
/// Runs as an actor to ensure thread-safe database operations.
actor PersistenceService {
    static let shared = PersistenceService()
    
    private init() {}
    
    /// Saves a newly indexed item into the semantic memory database.
    func saveMemory(label: String, embedding: [Float], contextImage: CGImage, locationTag: String? = nil) async throws {
        // 1. Compress context image to JPEG Data
        let uiImage = UIImage(cgImage: contextImage)
        guard let jpegData = uiImage.jpegData(compressionQuality: 0.8) else {
            print("Failed to compress image to JPEG")
            return
        }
        
        // 2. Convert [Float] array (Vector Embedding) to raw Data (BLOB)
        let embeddingData = embedding.withUnsafeBufferPointer { Data(buffer: $0) }
        
        // 3. Create the Database Record
        var memory = SemanticMemory(
            label: label,
            embedding: embeddingData,
            contextImage: jpegData,
            timestamp: Date(),
            locationTag: locationTag
        )
        
        // 4. Insert into SQLite (Using GRDB's async write block)
        try await AppDatabase.shared.dbWriter.write { db in
            try memory.insert(db)
        }
    }
}
