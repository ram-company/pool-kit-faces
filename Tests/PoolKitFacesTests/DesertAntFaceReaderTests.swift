import Foundation
import Face
import PoolKit
@testable import PoolKitFaces
import Testing

@Suite struct DesertAntFaceReaderTests {
    @Test func aFaceTheLibraryFindsKeepsItsBoxConfidenceAndFaceprint() {
        let print = Faceprint(values: [3, 4] + Array(repeating: 0, count: 126))
        let found = DetectedFace(box: Box(x0: 0.1, y0: 0.2, x1: 0.3, y1: 0.6), landmarks: [], confidence: 0.8, faceprint: print)
        let face = DesertAntFaceReader.found(found, width: 1000, height: 500, revision: "v1.0.0|face-1")
        #expect(face.box == FaceBox(x: 0.1, y: 0.2, width: 0.3 - 0.1, height: 0.6 - 0.2))
        #expect(face.pixels == 200)
        #expect(face.quality == 0.8 && face.vector?.confidence == 0.8)
        #expect(face.vector?.source == "desertant-face" && face.vector?.revision == "v1.0.0|face-1")
        #expect(face.vector?.values == print.values)
    }

    @Test func aSetupWithoutTheModelSaysItIsNotInstalled() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(!FaceSetup.desertAnt(directory: directory).isInstalled())
    }
}
