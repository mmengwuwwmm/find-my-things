import GRDB
import Foundation

// MARK: - Database Setup & Schema
struct AppDatabase {
    let dbWriter: any DatabaseWriter
    
    /// The shared database instance
    static let shared: AppDatabase = {
        do {
            // Get the application support directory
            let fileManager = FileManager.default
            let appSupportURL = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true)
            
            // Create the database file URL
            let dbURL = appSupportURL.appendingPathComponent("FindMyThings.sqlite")
            
            // Connect to the database
            let dbPool = try DatabasePool(path: dbURL.path)
            
            // Create the AppDatabase instance
            let appDatabase = try AppDatabase(dbPool)
            
            return appDatabase
        } catch {
            fatalError("Failed to initialize database: \(error)")
        }
    }()
    
    init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }
    
    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        
        migrator.registerMigration("v1") { db in
            try db.create(table: "semantic_memory") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("label", .text).notNull()
                // BLOB type for the vector embedding (e.g., from CLIP)
                t.column("embedding", .blob).notNull() 
                // BLOB type for the JPEG data (3x cropped bounding box)
                t.column("context_image", .blob).notNull() 
                t.column("timestamp", .datetime).notNull()
                t.column("location_tag", .text)
            }
        }
        return migrator
    }
}
