import Face
public import Foundation
public import PoolKit

extension FaceSetup {
    /// Desert Ant Labs' Face reads faces and its `FaceLibrary` groups them. The model lives in a
    /// `FaceModels/desertant` folder under `directory`; download it first with `downloadDesertAnt(into:progress:)`.
    /// Reading throws `FaceModelError.unreadable` while it is not there: a read never downloads, and `index()` leaves the
    /// faces owed until it is (`isInstalled`).
    public static func desertAnt(directory: URL) -> FaceSetup {
        // One reader for the setup: Face loads its model once, on the first photo it reads.
        let reader = DesertAntFaceReader(directory: desertAntFolder(in: directory))
        return FaceSetup(
            source: DesertAntFaceReader.source, makeReader: { () throws(FaceModelError) -> any FaceReading in reader },
            makeGrouper: { _ in DesertAntGrouper() }, isInstalled: { isDesertAntDownloaded(in: directory) })
    }

    /// Downloads Desert Ant Labs' Face model, about 26 MB, into `directory`, reporting progress from 0 to 1.
    /// It downloads on any network: ask before you call it on an expensive one.
    public static func downloadDesertAnt(into directory: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        try await Face(directory: desertAntFolder(in: directory).path).download(progress: progress)
    }

    /// Whether the model is in `directory`, so reading faces needs no network.
    public static func isDesertAntDownloaded(in directory: URL) -> Bool {
        Face(directory: desertAntFolder(in: directory).path).isDownloaded()
    }

    /// Deletes the model `downloadDesertAnt(into:progress:)` put in `directory`; nothing else there.
    public static func removeDesertAnt(from directory: URL) throws {
        let folder = desertAntFolder(in: directory)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    static func desertAntFolder(in directory: URL) -> URL {
        directory.appending(path: "FaceModels").appending(path: "desertant")
    }
}
