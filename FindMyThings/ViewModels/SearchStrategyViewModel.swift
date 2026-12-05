import Foundation
import GRDB
import UIKit

struct ChatMessage: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
}

class SearchStrategyViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isTyping = false
    
    // Internal state to hold the API request history
    private var conversationHistory: [GeminiContent] = []
    
    // Call this when the chat view appears
    func startConversation() {
        guard messages.isEmpty else { return }
        
        isTyping = true
        
        // Fetch recent context from Semantic Memory
        Task {
            do {
                let memories = try await AppDatabase.shared.dbWriter.read { db in
                    try SemanticMemory
                        .order(Column("timestamp").desc)
                        .limit(20)
                        .fetchAll(db)
                }
                
                var contextString = "The user has no recorded behavioral history yet."
                
                if !memories.isEmpty {
                    let historyDescriptions = memories.map { memory in
                        let location = memory.locationTag ?? "unknown surface"
                        return "- \(memory.label) was seen near \(location) around \(memory.timestamp.formatted())"
                    }.joined(separator: "\n")
                    
                    contextString = "Here is a log of recent memory snapshots from their environment:\n\(historyDescriptions)"
                    
                    // Trigger the Reasoner for the top 1 result to get more semantic context
                    if let topMemory = memories.first, let image = UIImage(data: topMemory.contextImage)?.cgImage {
                        do {
                            let reason = try await ReasonerService.shared.reason(
                                about: image,
                                question: "What is this object sitting on?"
                            )
                            contextString += "\n\nAdditionally, visual analysis of the last seen location reveals: \(reason)"
                        } catch {
                            print("Reasoner failed: \(error)")
                        }
                    }
                }
                
                let systemPrompt = """
                You are the "Digital Curator", an AI investigator helping the user find lost items.
                The user will tell you what they lost. Act as a detective. Use the context below to ask them a question to narrow down the location, or suggest the top 3 places to look based on their actual scanned habits or general human habits.
                Keep your responses short, conversational, and helpful. You are greeting the user right now, ask them what they are looking for.
                
                Context Data:
                \(contextString)
                """
                
                let initMessage = GeminiContent(role: "user", parts: [GeminiPart(text: systemPrompt)])
                
                DispatchQueue.main.async {
                    self.conversationHistory.append(initMessage)
                    self.generateGreeting()
                }
                
            } catch {
                print("Failed to fetch memories for LLM context: \(error)")
                DispatchQueue.main.async {
                    self.generateGreeting()
                }
            }
        }
    }
    
    private func generateGreeting() {
        // Let the LLM generate the first greeting
        LLMService.shared.generateReply(history: self.conversationHistory) { [weak self] replyText in
            guard let self = self else { return }
            
            if let reply = replyText {
                self.conversationHistory.append(GeminiContent(role: "model", parts: [GeminiPart(text: reply)]))
                self.messages.append(ChatMessage(text: reply, isUser: false))
            } else {
                let fallbackText = "Hello! I'm your Digital Curator. What item have you lost? I can help you find it based on your past habits."
                self.conversationHistory.append(GeminiContent(role: "model", parts: [GeminiPart(text: fallbackText)]))
                self.messages.append(ChatMessage(text: fallbackText, isUser: false))
            }
            
            self.isTyping = false
        }
    }
    
    func sendMessage(_ text: String) {
        let userMessage = ChatMessage(text: text, isUser: true)
        messages.append(userMessage)
        
        let newContent = GeminiContent(role: "user", parts: [GeminiPart(text: text)])
        conversationHistory.append(newContent)
        
        isTyping = true
        
        LLMService.shared.generateReply(history: conversationHistory) { [weak self] replyText in
            guard let self = self else { return }
            
            if let reply = replyText {
                self.conversationHistory.append(GeminiContent(role: "model", parts: [GeminiPart(text: reply)]))
                self.messages.append(ChatMessage(text: reply, isUser: false))
            } else {
                self.messages.append(ChatMessage(text: "Sorry, I am having trouble connecting to my brain right now.", isUser: false))
            }
            
            self.isTyping = false
        }
    }
}
