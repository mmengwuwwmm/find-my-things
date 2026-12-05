import Foundation

struct GeminiRequest: Codable {
    let contents: [GeminiContent]
}

struct GeminiContent: Codable {
    let role: String
    let parts: [GeminiPart]
}

struct GeminiPart: Codable {
    let text: String
}

struct GeminiResponse: Codable {
    let candidates: [GeminiCandidate]
}

struct GeminiCandidate: Codable {
    let content: GeminiContent
}

class LLMService {
    static let shared = LLMService()
    
    // WARNING: For prototype only. In production, use Firebase Cloud Functions to hide this key!
    // Replace with a valid Gemini API key from https://aistudio.google.com/
    private let apiKey = "YOUR_GEMINI_API_KEY" 
    
    func generateReply(history: [GeminiContent], completion: @escaping (String?) -> Void) {
        let urlString = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=\(apiKey)"
        guard let url = URL(string: urlString) else {
            completion(nil)
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let payload = GeminiRequest(contents: history)
        do {
            request.httpBody = try JSONEncoder().encode(payload)
        } catch {
            print("Error encoding Gemini request: \(error)")
            completion(nil)
            return
        }
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data = data, error == nil else {
                print("Network error connecting to Gemini API: \(error?.localizedDescription ?? "Unknown error")")
                DispatchQueue.main.async { completion(nil) }
                return
            }
            
            do {
                let result = try JSONDecoder().decode(GeminiResponse.self, from: data)
                if let firstCandidate = result.candidates.first,
                   let firstPart = firstCandidate.content.parts.first {
                    DispatchQueue.main.async {
                        completion(firstPart.text)
                    }
                } else {
                    DispatchQueue.main.async { completion(nil) }
                }
            } catch {
                print("Error decoding Gemini response: \(error.localizedDescription)")
                DispatchQueue.main.async { completion(nil) }
            }
        }.resume()
    }
}