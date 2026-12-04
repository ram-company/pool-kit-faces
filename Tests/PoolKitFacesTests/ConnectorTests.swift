import Foundation
import PoolFacesTesting
@testable import pool_faces_desertant
import Synchronization
import Testing

/// The program `pool` runs, spoken to line by line as `pool` speaks to it. No test downloads the model.
@Suite struct ConnectorTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "pool-faces-desertant-\(UUID().uuidString)")
    let written = Written()

    final class Written: Sendable {
        let lines = Mutex([Data]())
    }

    private func connector() -> Connector {
        Connector { [written] line in written.lines.withLock { $0.append(line) } }
    }

    private func ask(_ connector: Connector, _ request: [String: Any]) async throws -> [String: Any] {
        await connector.handle(try JSONSerialization.data(withJSONObject: request))
        let line = try #require(written.lines.withLock { $0.last })
        return try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
    }

    @Test func itsHelloSaysWhatItIsAndWhetherItsModelIsDownloaded() async throws {
        let connector = connector()
        let hello = try await ask(connector, ["id": 1, "method": "hello", "protocol": "pool-faces/1", "directory": folder.path])
        let result = try #require(hello["result"] as? [String: Any])
        #expect(hello["id"] as? Int == 1)
        #expect(result["protocol"] as? String == "pool-faces/1")
        #expect(result["installed"] as? Bool == false)
        #expect(result["licenseURL"] as? String == "https://license.desertant.com")
        #expect((result["revision"] as? String)?.isEmpty == false && (result["grouper"] as? String)?.isEmpty == false)
    }

    @Test func aReadBeforeHelloOrWithoutTheModelIsRefusedWithAReason() async throws {
        let connector = connector()
        let early = try await ask(connector, ["id": 1, "method": "read", "image": "/nonexistent.png"])
        #expect((early["error"] as? [String: Any])?["message"] as? String == "pool-faces/1 starts with hello.")
        _ = try await ask(connector, ["id": 2, "method": "hello", "protocol": "pool-faces/1", "directory": folder.path])
        let unknown = try await ask(connector, ["id": 3, "method": "teleport"])
        #expect(unknown["id"] as? Int == 3 && unknown["error"] != nil)
    }

    @Test func groupsAreMadeByItsLibraryFromVectorsAndPhotoRowsAlone() async throws {
        let connector = connector()
        _ = try await ask(connector, ["id": 1, "method": "hello", "protocol": "pool-faces/1", "directory": folder.path])
        var made = MadeUpFaces()
        let faces: [[String: Any]] = (0..<16).map { n in
            ["id": n + 1, "photo": n + 100, "confidence": 0.9, "quality": 0.8, "vector": made.face(of: n < 8 ? 1 : 2)]
        }
        let said: [String: Any] = ["labels": ["1": ["l1"]], "people": ["l1"], "different": [[String]]()]
        let answer = try await ask(connector, ["id": 2, "method": "group", "faces": faces, "said": said])
        let groups = try #require((answer["result"] as? [String: Any])?["groups"] as? [[Int]])
        #expect(groups.count == 2)
        #expect(Set(groups.joined()) == Set(1...16))
        #expect(groups.contains(Array(1...8)) && groups.contains(Array(9...16)))
    }
}
