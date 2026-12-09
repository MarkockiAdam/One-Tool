import Foundation
import UniformTypeIdentifiers
import XCTest
@testable import OneToolKit

final class MCPTests: XCTestCase {
    private func call(_ message: [String: Any]) async throws -> [String: Any] {
        let line = String(decoding: try JSONSerialization.data(withJSONObject: message), as: UTF8.self)
        let reply = await MCPServer.handle(line)
        let data = try XCTUnwrap(reply?.data(using: .utf8))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func text(_ reply: [String: Any]) throws -> String {
        let result = try XCTUnwrap(reply["result"] as? [String: Any])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        return try XCTUnwrap(content.first?["text"] as? String)
    }

    func testHandshakeAndToolList() async throws {
        let hello = try await call(["jsonrpc": "2.0", "id": 1, "method": "initialize",
                                    "params": ["protocolVersion": "2025-06-18"]])
        let result = try XCTUnwrap(hello["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-06-18")

        let notification = await MCPServer.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(notification)

        let list = try await call(["jsonrpc": "2.0", "id": "a", "method": "tools/list"])
        XCTAssertEqual(list["id"] as? String, "a")
        let tools = try XCTUnwrap((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.count, 9)
    }

    func testCompressMakesNewFileAndKeepsOriginal() async throws {
        let folder = try Fixtures.makeTempFolder()
        let input = folder.appendingPathComponent("photo.jpg")
        try Fixtures.writeImage(Fixtures.makePhoto(width: 800, height: 600), to: input, type: .jpeg)
        let before = try Data(contentsOf: input)

        let reply = try await call(["jsonrpc": "2.0", "id": 2, "method": "tools/call",
                                    "params": ["name": "compress_image", "arguments": ["paths": [input.path]]]])
        XCTAssertTrue(try text(reply).hasPrefix(folder.appendingPathComponent("photo-compressed").path))
        XCTAssertEqual(try Data(contentsOf: input), before)
    }

    func testBadInputsComeBackAsReadableErrors() async throws {
        let missing = try await call(["jsonrpc": "2.0", "id": 3, "method": "tools/call",
                                      "params": ["name": "read_qr", "arguments": ["path": "/no/such/file.png"]]])
        XCTAssertEqual((missing["result"] as? [String: Any])?["isError"] as? Bool, true)
        XCTAssertTrue(try text(missing).contains("No file at"))

        let unknown = try await call(["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "nope"]])
        XCTAssertNotNil(unknown["error"])

        let garbage = await MCPServer.handle("not json")
        XCTAssertTrue(garbage?.contains("-32700") == true)
    }
}
