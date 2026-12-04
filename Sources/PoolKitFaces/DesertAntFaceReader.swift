public import CoreGraphics
import Face
public import Foundation
public import PoolKit

/// Desert Ant Labs' Face behind `FaceReading`: its detector finds the faces and its embedder gives each a
/// 128-number faceprint. It reads only a model already on the device and never downloads one.
public struct DesertAntFaceReader: FaceReading {
    /// The source its vectors are kept under.
    public static let source = "desertant-face"

    private let face: Face

    /// The model in `directory`, as `FaceSetup.downloadDesertAnt(into:progress:)` puts it there.
    public init(directory: URL) {
        face = Face(directory: directory.path)
    }

    public var source: String { Self.source }
    /// The model's revision and the faceprint model, so a new Face model reads every photo again.
    public var revision: String { "\(Face.modelRevision)|\(FaceModel.faceprintModel)" }

    /// Whether the model is on the device, so a read needs no network.
    public var isDownloaded: Bool { face.isDownloaded() }

    public func faces(in image: CGImage) async throws(FaceModelError) -> [FoundFace] {
        // Face would download a missing model here by itself.
        guard face.isDownloaded() else { throw .unreadable("Desert Ant Labs' Face model is not downloaded.") }
        let found: [DetectedFace]
        do {
            found = try await face.faces(in: image)
        } catch {
            throw .readFailed("Face could not read this photo: \(error)")
        }
        return found.map { Self.found($0, width: image.width, height: image.height, revision: revision) }
    }

    static func found(_ face: DetectedFace, width: Int, height: Int, revision: String) -> FoundFace {
        let box = FaceBox(x: face.box.x0, y: face.box.y0, width: face.box.width, height: face.box.height)
        return FoundFace(
            box: box, pixels: Int(min(box.width * Double(width), box.height * Double(height)).rounded()),
            // The detector's confidence is what predicts how well a face is recognised; it stands in for capture quality.
            quality: face.confidence, roll: nil, yaw: nil, pitch: nil, sharpness: nil, eyeOpenness: nil,
            vector: FaceVector(source: source, revision: revision, confidence: face.confidence, values: face.faceprint.values))
    }

}
