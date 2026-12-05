import SwiftUI

struct MemoEntryView: View {
    @Environment(\.dismiss) var dismiss
    @State private var itemName = ""
    @State private var location = ""
    @State private var isSaving = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Item Details")
                            .font(.custom("Inter", size: 14).weight(.medium))
                            .foregroundColor(Theme.onSurfaceVariant)
                            .padding(.leading, 8)
                        
                        VStack(spacing: 16) {
                            TextField("What are you storing?", text: $itemName)
                                .font(.custom("Inter", size: 16))
                                .foregroundColor(Theme.onSurface)
                                .padding()
                                .background(Theme.surfaceContainerLowest)
                                .cornerRadius(16)
                                .cardShadow()
                            
                            TextField("Where did you put it?", text: $location)
                                .font(.custom("Inter", size: 16))
                                .foregroundColor(Theme.onSurface)
                                .padding()
                                .background(Theme.surfaceContainerLowest)
                                .cornerRadius(16)
                                .cardShadow()
                        }
                    }
                    
                    Spacer()
                }
                .padding(24)
            }
            .background(Theme.surface.ignoresSafeArea())
            .navigationTitle("New Memo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .font(.custom("Inter", size: 16))
                    .foregroundColor(Theme.onSurfaceVariant)
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            saveMemo()
                        }
                        .font(.custom("Inter", size: 16).weight(.bold))
                        .foregroundColor(Theme.primary)
                        .disabled(itemName.isEmpty || location.isEmpty)
                    }
                }
            }
        }
    }
    
    private func saveMemo() {
        isSaving = true
        
        // Convert text input to a dummy semantic memory entry for now
        // since memo entries don't have an image or real embedding yet.
        Task {
            do {
                let dummyEmbedding = try await VisionManager.shared.generateTextEmbedding(for: itemName)
                // Create a blank 1x1 image since a memo has no camera feed
                let rect = CGRect(x: 0, y: 0, width: 1, height: 1)
                UIGraphicsBeginImageContextWithOptions(rect.size, false, 0)
                UIColor.lightGray.setFill()
                UIRectFill(rect)
                let dummyImage = UIGraphicsGetImageFromCurrentImageContext()?.cgImage
                UIGraphicsEndImageContext()
                
                if let cgImage = dummyImage {
                    try await PersistenceService.shared.saveMemory(
                        label: itemName,
                        embedding: dummyEmbedding,
                        contextImage: cgImage,
                        locationTag: location
                    )
                }
                
                DispatchQueue.main.async {
                    self.isSaving = false
                    self.itemName = ""
                    self.location = ""
                    self.dismiss()
                }
            } catch {
                DispatchQueue.main.async {
                    self.isSaving = false
                    print("Error saving memo: \(error)")
                }
            }
        }
    }
}

#Preview {
    MemoEntryView()
}
