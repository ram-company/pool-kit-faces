import CoreGraphics
import Face
import Foundation
import ImageIO
import PoolKit
import PoolKitFaces
import Synchronization

/// Desert Ant Labs' Face speaking `pool-faces/1`: `pool` asks over stdin, one JSON object a line, and every answer
/// goes to `write` as one line. `pool`'s `.docs/people.md` describes the protocol.
final class Connector: Sendable {
    static let protocolVersion = "pool-faces/1"

    private let write: @Sendable (Data) -> Void
    /// The folder `pool` names in its hello, and the reader over it: Face loads its model once, on the first read.
    private let model = Mutex<(folder: URL, reader: DesertAntFaceReader)?>(nil)

    init(write: @escaping @Sendable (Data) -> Void) {
        self.write = write
    }

    /// Answers one request. Requests may be handled at once, so answers can come out of order.
    func handle(_ line: Data) async {
        struct Envelope: Decodable { var id: Int; var method: String }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: line) else { return }
        let id = envelope.id
        do {
            switch envelope.method {
            case "hello": try reply(id, hello(decode(Hello.self, line)))
            case "read": try await reply(id, read(decode(Read.self, line)))
            case "group": try reply(id, group(decode(Group.self, line)))
            case "install": try await reply(id, install(id))
            case "remove": try reply(id, remove())
            default: throw Refusal("pool-faces/1 has no method \(envelope.method).")
            }
        } catch {
            send(Failure(id: id, error: .init(message: (error as? Refusal)?.message ?? "\(error)")))
        }
    }

    struct Refusal: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    // MARK: Requests

    struct Hello: Decodable { var `protocol`: String; var directory: String }
    struct HelloResult: Encodable {
        var `protocol`: String, name: String, summary: String, license: String, licenseURL: String
        var revision: String, grouper: String, installed: Bool, concurrency: Int
    }

    func hello(_ request: Hello) -> HelloResult {
        let folder = URL(filePath: request.directory, directoryHint: .isDirectory)
        let reader = DesertAntFaceReader(directory: folder)
        model.withLock { $0 = (folder, reader) }
        return HelloResult(
            protocol: Self.protocolVersion, name: "Desert Ant Labs' Face",
            summary: "Finds faces with its own detector and groups them with its own library. Downloads about 26 MB.",
            license: "Desert Ant Labs Source-Available License", licenseURL: "https://license.desertant.com",
            revision: reader.revision, grouper: DesertAntGrouper().signature, installed: reader.isDownloaded, concurrency: 2)
    }

    struct Read: Decodable { var image: String }
    struct Faces: Encodable { var faces: [Found] }
    struct Found: Encodable {
        var box: FaceBox, confidence: Double, quality: Double?, vector: [Float]?
    }

    func read(_ request: Read) async throws -> Faces {
        let (_, reader) = try current()
        guard let source = CGImageSourceCreateWithURL(URL(filePath: request.image) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Refusal("The picture could not be opened.") }
        let found: [FoundFace]
        do { found = try await reader.faces(in: image) } catch { throw Refusal(Self.reason(error)) }
        return Faces(faces: found.map { Found(box: $0.box, confidence: $0.vector?.confidence ?? $0.quality ?? 1, quality: $0.quality, vector: $0.vector?.values) })
    }

    struct Group: Decodable {
        struct Face: Decodable { var id: Int64; var photo: Int64; var confidence: Double?; var quality: Double?; var vector: [Float] }
        struct Said: Decodable { var labels: [String: [String]]; var people: [String]; var different: [[String]] }
        var faces: [Face]
        var said: Said
    }
    struct Groups: Encodable { var groups: [[Int64]] }

    func group(_ request: Group) throws -> Groups {
        let dimension = request.faces.first?.vector.count ?? 0
        guard request.faces.allSatisfy({ $0.vector.count == dimension }) else { throw Refusal("Every face's vector must have the same length.") }
        // The photo's row only tells faces of one photo apart, which is all the library asks of it.
        let records = request.faces.map { face in
            FaceRecord(
                id: face.id, photoRow: face.photo, photo: "\(face.photo)", box: FaceBox(x: 0, y: 0, width: 0, height: 0), pixels: 0,
                quality: face.quality, confidence: face.confidence, hasVector: true)
        }
        let faces = FacesToGroup(faces: records, dimension: dimension, vectors: request.faces.flatMap(\.vector))
        let labels = Dictionary(uniqueKeysWithValues: request.said.labels.compactMap { key, value in Int64(key).map { ($0, Set(value)) } })
        let said = FaceLabels(labels: labels, people: Set(request.said.people), different: Set(request.said.different))
        return Groups(groups: DesertAntGrouper().groups(of: faces, respecting: said))
    }

    struct Done: Encodable { }

    func install(_ id: Int) async throws -> Done {
        let (folder, _) = try current()
        try await Face(directory: folder.path).download { [self] progress in send(Progressed(id: id, progress: progress)) }
        return Done()
    }

    /// Deletes what the install put in the folder; the folder is `pool`'s.
    func remove() throws -> Done {
        let (folder, _) = try current()
        for item in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            try FileManager.default.removeItem(at: item)
        }
        return Done()
    }

    // MARK: Lines

    private func current() throws -> (folder: URL, reader: DesertAntFaceReader) {
        guard let model = model.withLock({ $0 }) else { throw Refusal("pool-faces/1 starts with hello.") }
        return model
    }

    private func decode<Request: Decodable>(_ type: Request.Type, _ line: Data) throws -> Request {
        do { return try JSONDecoder().decode(type, from: line) } catch { throw Refusal("The request is not pool-faces/1.") }
    }

    private struct Answer<Result: Encodable>: Encodable { var id: Int; var result: Result }
    private struct Failure: Encodable {
        struct Message: Encodable { var message: String }
        var id: Int
        var error: Message
    }
    private struct Progressed: Encodable { var id: Int; var progress: Double }

    private func reply(_ id: Int, _ result: some Encodable) {
        send(Answer(id: id, result: result))
    }

    private func send(_ message: some Encodable) {
        guard var line = try? JSONEncoder().encode(message) else { return }
        line.append(UInt8(ascii: "\n"))
        write(line)
    }

    private static func reason(_ error: any Error) -> String {
        switch error as? FaceModelError {
        case .unreadable(let reason)?, .readFailed(let reason)?: reason
        default: "\(error)"
        }
    }
}
