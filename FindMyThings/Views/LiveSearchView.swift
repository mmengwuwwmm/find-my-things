import SwiftUI
import ARKit

struct LiveSearchView: View {
    @Environment(\.dismiss) var dismiss
    
    // The item the user is actively looking for
    @State var targetItem: String = "Laptop"
    
    // Controlled by the ARCameraView when an object is detected
    @State private var isItemFound: Bool = false
    @State private var detectedBoundingBoxes: [CGRect] = []
    @State private var foundItem3DPosition: SIMD3<Float>? = nil
    @State private var detectedSurface: String? = nil
    @State private var errorMessage: String? = nil
    
    // The specific memory we are trying to find
    @State private var activeMemory: SemanticMemory? = nil
    @State private var aiGuidance: String? = nil
    
    // Semantic Memory matches from the local Vector DB
    @State private var historicalMatches: [(memory: SemanticMemory, score: Float)] = []

    // To prevent spamming the database with the same find
    @State private var hasLoggedItem: Bool = false

    var body: some View {
        ZStack {
            // ARKit Camera view acting as the background
            ARCameraView(targetItem: $targetItem, targetMemory: $activeMemory, detectedObjectName: .constant(nil), isItemFound: $isItemFound, errorMessage: $errorMessage, boundingBoxes: $detectedBoundingBoxes, capturedImages: .constant([]), foundItem3DPosition: $foundItem3DPosition, detectedSurface: $detectedSurface)
                .edgesIgnoringSafeArea(.all)
            
            // 2. AR Targeting Overlay (Appears when item is found)
            if isItemFound {
                GeometryReader { geometry in
                    if let bbox = detectedBoundingBoxes.first {
                        let width = bbox.width * geometry.size.width
                        let height = bbox.height * geometry.size.height
                        let x = bbox.minX * geometry.size.width
                        let y = bbox.minY * geometry.size.height
                        
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Theme.surfaceTint.opacity(0.8), lineWidth: 4)
                            .frame(width: width, height: height)
                            .position(x: x + (width / 2), y: y + (height / 2))
                            .shadow(color: Theme.surfaceTint.opacity(0.4), radius: 20)
                            .animation(.easeInOut(duration: 0.2), value: detectedBoundingBoxes)
                    }
                }
                .ignoresSafeArea()
            } else {
                // Scanning Indicator
                VStack {
                    Spacer()
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                        .padding(.bottom, 200)
                }
            }
            
            // Phase 5: Spatial AI Guidance Overlay
            if let guidance = aiGuidance {
                VStack {
                    Text(guidance)
                        .font(.custom("Inter", size: 14).weight(.medium))
                        .foregroundColor(.white)
                        .padding()
                        .background(Theme.primary.opacity(0.85))
                        .cornerRadius(12)
                        .padding(.top, 60)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .animation(.easeInOut, value: aiGuidance)
            }
            
            // 3. UI Overlay: Frosted Glass Bottom Bar
            VStack {
                Spacer()
                
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(isItemFound ? "Found it!" : "Scanning for...")
                                .font(.custom("Inter", size: 14))
                                .foregroundColor(Theme.onSurfaceVariant)
                            
                            TextField("Item to find...", text: $targetItem)
                                .font(.custom("Manrope", size: 28))
                                .fontWeight(.bold)
                                .foregroundColor(Theme.onSurface)
                        }
                        
                        Spacer()
                        
                        // Status Indicator
                        Circle()
                            .fill(isItemFound ? Theme.primary : Theme.outlineVariant.opacity(0.5))
                            .frame(width: 12, height: 12)
                            .shadow(color: isItemFound ? Theme.primary.opacity(0.5) : .clear, radius: 6)
                    }
                    
                    // Phase 3: Log Button
                    if isItemFound && !hasLoggedItem {
                        Button(action: {
                            // Using the dummy embeddings approach for manual logs right now 
                            // to avoid requiring full camera stream snapshot passing through bindings
                            Task {
                                do {
                                    let dummyEmbedding = try await VisionManager.shared.generateTextEmbedding(for: targetItem)
                                    let rect = CGRect(x: 0, y: 0, width: 1, height: 1)
                                    UIGraphicsBeginImageContextWithOptions(rect.size, false, 0)
                                    UIColor.lightGray.setFill()
                                    UIRectFill(rect)
                                    let dummyImage = UIGraphicsGetImageFromCurrentImageContext()?.cgImage
                                    UIGraphicsEndImageContext()
                                    
                                    if let cgImage = dummyImage {
                                        try await PersistenceService.shared.saveMemory(
                                            label: targetItem,
                                            embedding: dummyEmbedding,
                                            contextImage: cgImage,
                                            locationTag: detectedSurface ?? "Found during Live Search"
                                        )
                                    }
                                    
                                    DispatchQueue.main.async {
                                        self.hasLoggedItem = true
                                    }
                                } catch {
                                    print("Error logging item: \(error)")
                                }
                            }
                        }) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("Log Location")
                                        .font(.custom("Inter", size: 18).weight(.medium))
                                    if let surface = detectedSurface {
                                        Text("on \(surface)")
                                            .font(.custom("Inter", size: 12))
                                            .opacity(0.8)
                                    }
                                }
                                Spacer()
                                Image(systemName: "checkmark.circle.fill")
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Theme.signatureGradient)
                            .cornerRadius(16)
                        }
                    }
                    
                    if hasLoggedItem {
                        Text("Location Saved!")
                            .font(.custom("Inter", size: 16).weight(.medium))
                            .foregroundColor(Theme.primary)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Theme.primary.opacity(0.1))
                            .cornerRadius(16)
                    }
                    
                    if let error = errorMessage {
                        Text(error)
                            .font(.custom("Inter", size: 12))
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    
                    // Historical Matches from Vector DB
                    if !historicalMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Previously seen at:")
                                .font(.custom("Inter", size: 12))
                                .foregroundColor(Theme.onSurfaceVariant)
                            
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(historicalMatches, id: \.memory.id) { match in
                                        if let uiImage = UIImage(data: match.memory.contextImage) {
                                            Button(action: {
                                                self.activeMemory = match.memory
                                                // Provide haptic feedback when locking onto a specific memory
                                                let generator = UIImpactFeedbackGenerator(style: .medium)
                                                generator.impactOccurred()
                                            }) {
                                                VStack(alignment: .leading) {
                                                    Image(uiImage: uiImage)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 80, height: 80)
                                                        .clipped()
                                                        .cornerRadius(8)
                                                        // Highlight the active target memory
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 8)
                                                                .stroke(activeMemory?.id == match.memory.id ? Theme.primary : Color.clear, lineWidth: 3)
                                                        )
                                                    
                                                    Text(match.memory.locationTag ?? "Unknown")
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundColor(Theme.textMain)
                                                        .multilineTextAlignment(.leading)
                                                    Text(match.memory.timestamp.formatted(.relative(presentation: .named)))
                                                        .font(.system(size: 8))
                                                        .foregroundColor(Theme.textSoft)
                                                        .multilineTextAlignment(.leading)
                                                }
                                                .frame(width: 80)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    Button(action: {
                        dismiss() // Stop Search
                    }) {
                        Text("Stop Search")
                            .font(.custom("Inter", size: 16).weight(.medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(16)
                    }
                }
                .padding(24)
                .background(
                    RoundedRectangle(cornerRadius: 32)
                        .fill(.regularMaterial) // Frosted glass effect
                        .cardShadow()
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .navigationBarHidden(true)
        .onAppear {
            triggerLocalNetworkPrivacyPrompt()
            performVectorSearch(for: targetItem)
        }
        .onChange(of: targetItem) { newValue in
            performVectorSearch(for: newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LiveGuidanceUpdate"))) { notification in
            if let text = notification.object as? String {
                self.aiGuidance = text
                
                // Clear it after a few seconds so it doesn't block the screen forever
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    if self.aiGuidance == text {
                        self.aiGuidance = nil
                    }
                }
            }
        }
    }
    
    private func performVectorSearch(for query: String) {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            historicalMatches = []
            return
        }
        Task {
            do {
                let matches = try await SearchService.shared.search(query: query, topK: 3, threshold: 0.1) // Low threshold for demo text embedding
                DispatchQueue.main.async {
                    self.historicalMatches = matches
                }
            } catch {
                print("Vector search failed: \(error)")
            }
        }
    }
    
    private func triggerLocalNetworkPrivacyPrompt() {
        guard let url = URL(string: "http://192.168.86.31:8000/") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 2.0
        let session = URLSession(configuration: config)
        
        session.dataTask(with: request) { _, _, _ in }.resume()
    }
}

#Preview {
    LiveSearchView()
}
