import CoreGraphics
import Foundation
@_spi(PoolCLI) import PoolCategoriesTesting
@_spi(PoolCLI) import PoolDownloadsTesting
@_spi(PoolCLI) import PoolFaceGrouping
@_spi(PoolCLI) import PoolFacesTesting
@_spi(PoolCLI) import PoolIndexTesting
@_spi(PoolCLI) import PoolKit
import PoolKitFaces
@_spi(PoolCLI) import PoolModelsTesting
@_spi(PoolCLI) import PoolPeopleTesting
@_spi(PoolCLI) import PoolPlacesTesting
@_spi(PoolCLI) import PoolSourcesTesting
import Testing

/// The same people fixtures for PoolKit's own grouping and for Desert Ant Labs' `FaceLibrary`: corrections,
/// a stale edit, a model change and grouping left owed by a stopped run. The reader is made up for both,
/// since no test downloads a model.
@Suite(.timeLimit(.minutes(1))) struct PeopleFixtureTests {
    enum Grouping: String, CaseIterable, Sendable {
        case poolKit, desertAnt
    }

    let directory = FileManager.default.temporaryDirectory.appending(path: "pool-kit-faces-\(UUID().uuidString)")

    /// Sixteen photos, each with one face: the first eight of one person, the rest of another. Each image has
    /// its own width, which is how the reader tells them apart. `revision` stands for the face model's.
    @available(macOS 26, iOS 26, visionOS 26, *)
    private func config(_ grouping: Grouping, revision: String = "1", people: InMemoryPeopleStore, perPerson: Int = 8) throws -> PoolConfig {
        var config = PoolConfig.standard(directory: directory)
        var images = [String: CGImage](), vectors = [Int: [Float]](), faces = MadeUpFaces(seed: revision == "1" ? 7 : 8)
        let records = try (0..<(2 * perPerson)).map { n in
            let width = 16 + n
            let context = try #require(CGContext(
                data: nil, width: width, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
            ))
            images["photo-\(n)"] = try #require(context.makeImage())
            vectors[width] = faces.face(of: n < perPerson ? 1 : 2)
            return PhotoRecord(
                id: "photo-\(n)", source: "memory", contentSignature: "1", creationDate: Date(timeIntervalSince1970: Double(n)),
                modificationDate: nil, location: nil, kind: .photo, isScreenshot: false, isFavorite: false, pixelWidth: width, pixelHeight: 12, duration: .zero,
            )
        }
        config.photoLibrary = InMemoryAssetSource(records: records, images: images)
        config.people = people
        config.makeEmbedding = { _ in FixedEmbedder(imageVector: [1, 0, 0, 0]) }
        config.downloader = CannedDownloader()
        config.places = NoPlaces()
        config.textReader = FixedTextReader(text: nil)
        config.makeScreenshotLabeler = { _ in FixedCategoryLabeler() }
        config.makePhotoLabeler = { FixedCategoryLabeler() }
        var options = IndexOptions()
        options.encoders = 1
        config.indexOptions = options
        let source = grouping == .desertAnt ? DesertAntFaceReader.source : "made-up"
        let reader = FixedFaceReader(source: source, revision: revision) { [vectors] image in
            vectors[image.width].map { values in
                [FoundFace(
                    box: FaceBox(x: 0.25, y: 0.25, width: 0.5, height: 0.5), pixels: 200, quality: 0.9, roll: 0, yaw: 0, pitch: 0, sharpness: nil,
                    eyeOpenness: nil, vector: FaceVector(source: source, revision: revision, confidence: 0.9, values: values))]
            }
        }
        config.faces = FaceSetup(source: source, makeReader: { reader }) { _ in
            switch grouping {
            case .poolKit: PoolFaceGrouper(options: FaceGrouping.Options(link: 0.85, minimumNeighbours: 3, accept: 0.6, merge: 0.85))
            case .desertAnt: DesertAntGrouper()
            }
        }
        return config
    }

    @available(macOS 26, iOS 26, visionOS 26, *)
    private func readIndex(_ grouping: Grouping, people: InMemoryPeopleStore = InMemoryPeopleStore(), perPerson: Int = 8) async throws -> PhotoIndex {
        let index = PhotoIndex(config: try config(grouping, people: people, perPerson: perPerson))
        try await index.index()
        try await index.readFaces()
        return index
    }

    @Test(arguments: Grouping.allCases) @available(macOS 26, iOS 26, visionOS 26, *)
    func aNameAndAFaceTakenAwayHoldWhenFacesAreGroupedAgain(grouping: Grouping) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let index = try await readIndex(grouping)
        let groups = try await index.people()
        #expect(groups.map(\.photoCount) == [8, 8])
        try await index.name(groups[0], as: "Maya")
        let maya = try #require(try await index.people().first { $0.name == "Maya" })
        let stranger = try #require(try await index.faces(of: maya).last)
        try await index.reject(stranger, from: maya)
        try await index.readFaces()
        let after = try #require(try await index.people().first { $0.name == "Maya" })
        #expect(after.photoCount == 7)
        #expect(try await index.faces(of: after).contains(stranger) == false)
    }

    @Test(arguments: Grouping.allCases) @available(macOS 26, iOS 26, visionOS 26, *)
    func facesTakenAwayFromAGroupNobodyNamedStayOutWhenFacesAreGroupedAgain(grouping: Grouping) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        // Thirty photos a person: more than the 24 exemplars naming a person uses, so the faces that stay are more than a name's.
        let index = try await readIndex(grouping, perPerson: 30)
        var group = try #require(try await index.people().first)
        var taken = [PersonFace]()
        // The second face was among the group's other faces when the first was taken away.
        for size in [29, 28] {
            let face = try #require(try await index.faces(of: group).last)
            try await index.reject(face, from: group)
            taken.append(face)
            group = try #require(try await index.people().first { $0.photoCount == size })
        }
        try await index.readFaces()
        #expect(try await index.people().filter { $0.photoCount >= 28 }.count == 2)
        let after = try #require(try await index.people().first { $0.photoCount == 28 })
        let left = try await index.faces(of: after)
        #expect(taken.allSatisfy { !left.contains($0) })
    }

    @Test(arguments: Grouping.allCases) @available(macOS 26, iOS 26, visionOS 26, *)
    func anEditMadeFromPeopleReadBeforeAnotherEditIsRefused(grouping: Grouping) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let index = try await readIndex(grouping)
        let groups = try await index.people()
        try await index.name(groups[0], as: "Maya")
        await #expect(throws: PhotoIndexError.self) { try await index.name(groups[1], as: "Lee") }
        #expect(try await index.people().compactMap(\.name) == ["Maya"])
    }

    @Test(arguments: Grouping.allCases) @available(macOS 26, iOS 26, visionOS 26, *)
    func namesHoldWhenANewModelReadsEveryPhotoAgain(grouping: Grouping) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let people = InMemoryPeopleStore()
        let index = try await readIndex(grouping, people: people)
        try await index.name(try await index.people()[0], as: "Maya")

        let next = PhotoIndex(config: try config(grouping, revision: "2", people: people))
        let summary = try await next.readFaces()
        #expect(summary.read == 16)
        let maya = try #require(try await next.people().first { $0.name == "Maya" })
        #expect(maya.photoCount == 8)
    }

    @Test(arguments: Grouping.allCases) @available(macOS 26, iOS 26, visionOS 26, *)
    func facesSavedByARunStoppedBeforeGroupingAreGroupedByTheNextRun(grouping: Grouping) async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = try config(grouping, people: InMemoryPeopleStore())
        // A pass with faces would read and group them itself, so this one leaves them out.
        var withoutFaces = config
        withoutFaces.faces = nil
        try await PhotoIndex(config: withoutFaces).index()
        let index = PhotoIndex(config: config)
        let setup = try #require(config.faces)
        let reader = try setup.makeReader()
        // What a run cut before grouping leaves: every photo read for faces, and no groups.
        let store = try config.openIndex(config.model.signature, config.people, .writing)
        var read = [(rowID: Int64, faces: [FoundFace])]()
        for row in try store.pendingFaces(PhotoQuery(), source: reader.source, revision: reader.revision, after: nil, limit: 100) {
            let image = try #require(await config.photoLibrary?.jobImage(for: row.record, side: 1200))
            read.append((row.rowID, try await reader.faces(in: image)))
        }
        try store.saveFaces(read, source: reader.source, revision: reader.revision)
        #expect(try await index.people().isEmpty)

        let summary = try await index.readFaces()
        #expect(summary.read == 0)
        #expect(try await index.people().map(\.photoCount) == [8, 8])
    }
}

/// No place files: photos get no place.
private struct NoPlaces: PlaceLookupLoading {
    var isInstalled: Bool { false }

    func lookup() throws(PlacesError) -> any PlaceLookup { FixedPlaceLookup([]) }
}
