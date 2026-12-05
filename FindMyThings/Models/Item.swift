import Foundation
import FirebaseFirestore

struct Item: Identifiable, Codable {
    @DocumentID var id: String?
    var name: String
    var locationDescription: String
    var timestamp: Date
    var isArchived: Bool = false
    
    // Spatial Data
    var arCoordinates: [Double]? // [x, y, z] in the ARKit world coordinate system
    var zone: String? // e.g., "Living Room", "Kitchen"
}
