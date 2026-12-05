import SwiftUI
import ARKit

struct BackgroundScanView: View {
    @Environment(\.dismiss) var dismiss
    
    // Empty target item means "Casual Scan" mode (detect everything)
    @State private var targetItem: String = "" 
    @State private var detectedObjectName: String? = nil
    
    // Controlled by the ARCameraView when an object is detected
    @State private var isItemFound: Bool = false
    @State private var detectedBoundingBoxes: [CGRect] = []
    @State private var capturedImages: [UIImage] = []
    @State private var foundItem3DPosition: SIMD3<Float>? = nil
    @State private var detectedSurface: String? = nil
    @State private var errorMessage: String? = nil
    
    // A list of recently logged items to avoid spamming the database with the same object every frame
    @State private var recentlyLoggedItems: Set<String> = []
    @State private var lastLoggedItemName: String? = nil

    // Most recent Florence-2 description (shown in the bottom card so the user
    // can verify what the model saw).
    @State private var lastFlorenceDescription: String? = nil
    @State private var lastFlorenceLatencyMs: Int? = nil
    @State private var lastFlorenceLocationTag: String? = nil

    // User-typed zone label (e.g. "Second floor stairs"). Read by the
    // ARCameraView coordinator out of UserDefaults so we don't have to thread
    // a new binding through ARCameraView's signature.
    @AppStorage("current_zone_tag") private var currentZoneTag: String = ""
    
    var body: some View {
        ZStack {
            // 1. The Full-Screen AR Camera Background
            ARCameraView(
            targetItem: $targetItem,
            targetMemory: .constant(nil),
            detectedObjectName: $detectedObjectName,
            isItemFound: $isItemFound,
            errorMessage: $errorMessage,
            boundingBoxes: $detectedBoundingBoxes,
            capturedImages: $capturedImages,
            foundItem3DPosition: $foundItem3DPosition,
            detectedSurface: $detectedSurface
        )
        .ignoresSafeArea()
            .onChange(of: detectedObjectName) { newName in
                // Automatically log the item if it hasn't been logged recently
                if let name = newName, isItemFound {
                    logItemIfNew(name: name)
                }
            }
            .onChange(of: capturedImages) { images in
                // Debug: Save the crops to the Files App
                if !images.isEmpty {
                    saveCropsToFilesApp(images: images)
                }
            }
            
            // 2. AR Targeting Overlay (Appears when any item is found)
            if isItemFound {
                GeometryReader { geometry in
                    ForEach(0..<detectedBoundingBoxes.count, id: \.self) { i in
                        let bbox = detectedBoundingBoxes[i]
                        let width = bbox.width * geometry.size.width
                        let height = bbox.height * geometry.size.height
                        
                        let x = bbox.minX * geometry.size.width
                        let y = bbox.minY * geometry.size.height
                        
                        // Overlay box for casually scanned item
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Theme.secondary.opacity(0.8), lineWidth: 3) // Using secondary for casual finding
                                .frame(width: width, height: height)
                            
                            if i == 0, let name = detectedObjectName {
                                Text(name)
                                    .font(.custom("Inter", size: 12).weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Theme.secondary.opacity(0.9))
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                                    .offset(y: -24)
                            }
                        }
                        .position(x: x + (width / 2), y: y + (height / 2))
                        .animation(.easeInOut(duration: 0.2), value: detectedBoundingBoxes)
                    }
                }
                .ignoresSafeArea()
            }
            
            // 3. UI Overlay: Frosted Glass Bottom Bar
            VStack {
                Spacer()
                
                if !capturedImages.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(0..<capturedImages.count, id: \.self) { i in
                                Image(uiImage: capturedImages[i])
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 60)
                                    .cornerRadius(8)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.white, lineWidth: 2)
                                    )
                            }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                
                HStack {
                    Spacer()
                    // Scanning Indicator for Casual Mode
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.secondary)
                            .frame(width: 8, height: 8)
                            // A simple blinking effect could go here
                        Text("Active")
                            .font(.custom("Inter", size: 12).weight(.bold))
                            .foregroundColor(Theme.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial)
                    .cornerRadius(16)
                    .padding()
                }
                
                Spacer()
                
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Background Indexing")
                                .font(.custom("Inter", size: 14))
                                .foregroundColor(Theme.onSurfaceVariant)

                            Text("Learning environment...")
                                .font(.custom("Manrope", size: 24))
                                .fontWeight(.bold)
                                .foregroundColor(Theme.onSurface)
                        }
                        Spacer()
                    }

                    // Manual zone tag — combined with the per-crop surface
                    // label (Floor / Table / Wall) before being attached to
                    // each Florence description.
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundColor(Theme.onSurfaceVariant)
                        TextField("Current zone (e.g. Second floor stairs)", text: $currentZoneTag)
                            .font(.custom("Inter", size: 14))
                            .foregroundColor(Theme.onSurface)
                            .textFieldStyle(.plain)
                            .autocorrectionDisabled()
                        if !currentZoneTag.isEmpty {
                            Button(action: { currentZoneTag = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(Theme.onSurfaceVariant.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Theme.onSurface.opacity(0.05))
                    )
                    
                    if let lastLogged = lastLoggedItemName {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(Theme.secondary)
                            Text("Logged \(lastLogged)")
                                .font(.custom("Inter", size: 14))
                                .foregroundColor(Theme.onSurfaceVariant)
                            Spacer()
                        }
                        .transition(.opacity)
                    }

                    if let florence = lastFlorenceDescription {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: "brain.head.profile")
                                    .foregroundColor(Theme.secondary)
                                Text("Florence-2")
                                    .font(.custom("Inter", size: 12).weight(.bold))
                                    .foregroundColor(Theme.onSurfaceVariant)
                                if let ms = lastFlorenceLatencyMs {
                                    Text("• \(ms) ms")
                                        .font(.custom("Inter", size: 11))
                                        .foregroundColor(Theme.onSurfaceVariant.opacity(0.7))
                                }
                                Spacer()
                            }
                            Text(florence)
                                .font(.custom("Inter", size: 13))
                                .foregroundColor(Theme.onSurface)
                                .fixedSize(horizontal: false, vertical: true)
                                .lineLimit(3)
                            if let tag = lastFlorenceLocationTag, !tag.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 9))
                                        .foregroundColor(Theme.onSurfaceVariant.opacity(0.7))
                                    Text(tag)
                                        .font(.custom("Inter", size: 11))
                                        .foregroundColor(Theme.onSurfaceVariant)
                                }
                                .padding(.top, 2)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Theme.secondary.opacity(0.10))
                        )
                        .transition(.opacity)
                    }
                    
                    if let error = errorMessage {
                        Text(error)
                            .font(.custom("Inter", size: 12))
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    
                    Button(action: {
                        dismiss() // Stop Search
                    }) {
                        Text("Stop Scanning")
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
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("CasualScanDidDetectExtraItem"))) { notification in
            if let extraName = notification.object as? String {
                logItemIfNew(name: extraName)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .florenceDescribedItem)) { notification in
            guard let info = notification.userInfo,
                  let description = info["description"] as? String else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                lastFlorenceDescription = description
                lastFlorenceLatencyMs = info["latencyMs"] as? Int
                lastFlorenceLocationTag = info["locationTag"] as? String
                lastLoggedItemName = description
            }
        }
    }
    
    private func logItemIfNew(name: String) {
        guard !recentlyLoggedItems.contains(name) else { return }
        
        recentlyLoggedItems.insert(name)
        lastLoggedItemName = name
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            self.recentlyLoggedItems.remove(name)
        }
        
        // Note: The actual 3x cropping, embedding generation, Florence-2 analysis, 
        // and SQLite database saving is now natively handled asynchronously inside ARCameraView.swift 
        // to prevent UI freezing and ensure accurate context image cropping.
    }
    
    /// Debug function to save the exact `UIImage` crops to the iOS 'Files' app so the user can verify them.
    private func saveCropsToFilesApp(images: [UIImage]) {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let edgeSAMFolder = documentsDirectory.appendingPathComponent("EdgeSAM_Crops")
        
        do {
            if !FileManager.default.fileExists(atPath: edgeSAMFolder.path) {
                try FileManager.default.createDirectory(at: edgeSAMFolder, withIntermediateDirectories: true, attributes: nil)
            }
            
            for (index, image) in images.enumerated() {
                if let jpegData = image.jpegData(compressionQuality: 0.8) {
                    let timestamp = Int(Date().timeIntervalSince1970 * 1000)
                    let fileURL = edgeSAMFolder.appendingPathComponent("crop_\(timestamp)_\(index).jpg")
                    try jpegData.write(to: fileURL)
                }
            }
            print("📸 Saved \(images.count) crops to Files App (Documents/EdgeSAM_Crops)")
        } catch {
            print("Failed to save crops: \(error)")
        }
    }
}

#Preview {
    BackgroundScanView()
}
