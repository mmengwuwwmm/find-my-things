import UIKit
import SwiftUI

struct SearchStrategyView: View {
    @StateObject private var viewModel = SearchStrategyViewModel()
    @State private var inputText = ""
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                ScrollViewReader { proxy in
                    VStack(spacing: 16) {
                        ForEach(viewModel.messages) { message in
                            ChatBubble(message: message)
                                .id(message.id)
                        }
                        
                        if viewModel.isTyping {
                            HStack {
                                Text("The Curator is typing...")
                                    .font(.custom("Inter", size: 14))
                                    .foregroundColor(Theme.onSurfaceVariant)
                                    .padding(.leading, 8)
                                Spacer()
                            }
                            .id("typingIndicator")
                        }
                    }
                    .padding(24)
                    .onChange(of: viewModel.messages.count) { _ in
                        if let lastMessage = viewModel.messages.last {
                            withAnimation {
                                proxy.scrollTo(lastMessage.id, anchor: .bottom)
                            }
                        }
                    }
                }
            }
            .background(Theme.surface)
            
            // Input Area
            VStack {
                HStack(spacing: 12) {
                    TextField("What did you lose?", text: $inputText)
                        .font(.custom("Inter", size: 16))
                        .foregroundColor(Theme.onSurface)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(Theme.surfaceContainerLowest)
                        .cornerRadius(24)
                        .cardShadow()
                        .disabled(viewModel.isTyping)
                    
                    Button(action: {
                        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        inputText = ""
                        viewModel.sendMessage(text)
                    }) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 56, height: 56)
                            .background(inputText.isEmpty ? Theme.outlineVariant.opacity(0.5) : Theme.primary)
                            .background(inputText.isEmpty ? AnyView(Color.clear) : AnyView(Theme.signatureGradient))
                            .clipShape(Circle())
                            .cardShadow()
                    }
                    .disabled(inputText.isEmpty || viewModel.isTyping)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .background(Theme.surfaceContainerLow.edgesIgnoringSafeArea(.bottom))
        }
        .navigationTitle("Digital Curator")
        .navigationBarTitleDisplayMode(.inline)
        .background(Theme.surface.ignoresSafeArea())
        .onAppear {
            viewModel.startConversation()
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if message.isUser {
                Spacer()
                Text(message.text)
                    .font(.custom("Inter", size: 16))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(Theme.signatureGradient)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    // Intentional asymmetry for chat bubbles
                    .cornerRadius(4, corners: [.bottomRight])
                    .cardShadow()
            } else {
                Text(message.text)
                    .font(.custom("Inter", size: 16))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(Theme.surfaceContainerLowest)
                    .foregroundColor(Theme.onSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .cornerRadius(4, corners: [.bottomLeft])
                    .cardShadow()
                Spacer()
            }
        }
    }
}

// Extension to help round specific corners for chat bubbles
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape( RoundedCorner(radius: radius, corners: corners) )
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners
    
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}

#Preview {
    NavigationView {
        SearchStrategyView()
    }
}
