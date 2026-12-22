import Foundation
import Testing
@testable import GitX

struct AICommitServiceParseTests {
    private func data(_ json: String) -> Data {
        Data(json.utf8)
    }

    @Test func parsesStandardOpenAIResponse() throws {
        let json = """
        {"choices":[{"message":{"role":"assistant","content":"```\\nfeat(ui): 优化状态徽标\\n```"}}]}
        """
        #expect(try AICommitService.parseContent(from: data(json)) == "feat(ui): 优化状态徽标")
    }

    @Test func unwrapsGatewayBodyEnvelope() throws {
        let json = """
        {"body":{"choices":[{"message":{"role":"assistant","content":"OK"}}]},"headers":{"CF-RAY":"x"},"status_code":200}
        """
        #expect(try AICommitService.parseContent(from: data(json)) == "OK")
    }

    @Test func throwsAPIErrorForEnvelopeNon2xxStatus() {
        let json = """
        {"body":{"error":{"message":"rate limited"}},"headers":{},"status_code":429}
        """
        #expect(throws: (any Error).self) {
            try AICommitService.parseContent(from: data(json))
        }
        do {
            _ = try AICommitService.parseContent(from: data(json))
            Issue.record("应抛出接口错误")
        } catch {
            #expect(error.localizedDescription.contains("429"))
        }
    }

    @Test func throwsForMissingChoicesAndEmptyContent() {
        #expect(throws: (any Error).self) {
            try AICommitService.parseContent(from: data("{\"error\":\"bad\"}"))
        }
        #expect(throws: (any Error).self) {
            try AICommitService.parseContent(from: data("{\"choices\":[]}"))
        }
        #expect(throws: (any Error).self) {
            try AICommitService.parseContent(from: data("{\"choices\":[{\"message\":{\"content\":null}}]}"))
        }
    }
}
