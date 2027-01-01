import Foundation
import Testing
@testable import CellUse

@Test func compatibleEndpointBuildsDiscoveryAndCompletionURLs() throws {
    for input in [
        "https://api.example.com/v1",
        "https://api.example.com/v1/models",
        "https://api.example.com/v1/chat/completions"
    ] {
        let endpoint = try CompatibleModelEndpoint(input)
        #expect(endpoint.modelsURL.absoluteString == "https://api.example.com/v1/models")
        #expect(endpoint.chatCompletionsURL.absoluteString == "https://api.example.com/v1/chat/completions")
    }

    let root = try CompatibleModelEndpoint("https://api.deepseek.com")
    #expect(root.modelsURL.absoluteString == "https://api.deepseek.com/models")
    #expect(root.chatCompletionsURL.absoluteString == "https://api.deepseek.com/chat/completions")
}

@Test func compatibleEndpointRejectsInsecureOrCredentialBearingAddresses() {
    for input in [
        "http://api.example.com/v1",
        "https://user:password@api.example.com/v1",
        "https://api.example.com/v1?token=secret",
        "https://api.example.com/v1#fragment",
        "https://api.example.com/v1/../private"
    ] {
        #expect(throws: CompatibleModelEndpoint.EndpointError.invalidAddress) {
            try CompatibleModelEndpoint(input)
        }
    }
}
