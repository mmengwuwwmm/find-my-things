import Foundation
import GRDB

// MARK: - Model
struct SemanticMemory: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "semantic_memory"
    
    var id: Int64?
    var label: String
    var embedding: Data
    var contextImage: Data
    var timestamp: Date
    var locationTag: String?
}
