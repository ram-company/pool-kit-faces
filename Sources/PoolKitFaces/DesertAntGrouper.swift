import Face
public import PoolKit

/// Desert Ant Labs' `FaceLibrary` behind `FaceGrouper`. What the person said comes in as confirmed and
/// rejected faces, so the library keeps named people together and apart; nothing of the library is kept
/// between calls, so PoolKit's record of people stays the one owner of names and corrections.
public struct DesertAntGrouper: FaceGrouper {
    public init() { }

    public var signature: String { "desertant-facelibrary|\(FaceModel.sdkVersion)" }

    public func groups(of faces: FacesToGroup, respecting said: FaceLabels) -> [[Int64]] {
        let seeds = Seeds(said)
        let records = faces.faces.enumerated().map { index, face in
            let (person, rejected) = seeds.decisions(for: face.id)
            return LibraryFace(
                id: "\(face.id)", photo: face.photo, confidence: face.confidence ?? 1,
                faceprint: Faceprint(values: Array(faces.vector(index)), model: FaceModel.faceprintModel),
                person: person, confirmed: person != nil, rejected: rejected)
        }
        var library = FaceLibrary(faces: records)
        library.regroup()
        var groups = [Int: [Int64]]()
        for face in library.faces {
            if let person = face.person, let id = Int64(face.id) { groups[person, default: []].append(id) }
        }
        return groups.values.map { $0.sorted() }.sorted { $0[0] < $1[0] }
    }

    /// What the person said, as the library's integer people: a person's label is a person, and each side
    /// of "these are different" is one too, so the two sides never share a group.
    struct Seeds {
        private var number = [String: Int]()
        private let said: FaceLabels

        init(_ said: FaceLabels) {
            self.said = said
            let labels = Set(said.labels.values.flatMap(\.self)).union(said.people).union(said.different.flatMap(\.self))
            for (index, label) in labels.sorted().enumerated() { number[label] = index + 1 }
        }

        /// The person a face is said to be, and the people it is said not to be.
        func decisions(for face: Int64) -> (person: Int?, rejected: Set<Int>) {
            let labels = said.labels[face] ?? []
            let person = labels.filter { said.people.contains($0) }.sorted().first ?? labels.sorted().first
            var rejected = Set<Int>()
            for pair in said.different {
                for (mine, theirs) in [(pair[0], pair[1]), (pair[1], pair[0])] where labels.contains(mine) {
                    if let other = number[theirs] { rejected.insert(other) }
                }
            }
            return (person.flatMap { number[$0] }, rejected)
        }
    }
}
