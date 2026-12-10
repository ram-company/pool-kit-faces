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

    /// What the person said, as the library's integer people. Labels found together on a face are one
    /// person (a face on one side of two decisions joins them), so the faces a decision's side holds stay one
    /// person however its exemplars differ from the next decision's; two people's labels are never joined.
    /// The sides of a "different" reject each other. A face taken out of a group (`leaving`) is no person of its
    /// own: it only rejects the faces that stay, so look-alikes are not drawn out of the group after it.
    struct Seeds {
        private var number = [String: Int]()
        private let said: FaceLabels

        init(_ said: FaceLabels) {
            self.said = said
            let labels = Set(said.labels.values.flatMap(\.self)).union(said.people).union(said.different.flatMap(\.self)).sorted()
            var parent = Dictionary(uniqueKeysWithValues: labels.map { ($0, $0) })
            // The person each set of joined labels is, so two people never end up as one.
            var person = Dictionary(uniqueKeysWithValues: labels.filter(said.people.contains).map { ($0, $0) })
            func root(_ label: String) -> String {
                var label = label
                while let up = parent[label], up != label { label = up }
                return label
            }
            for faceLabels in said.labels.values.map({ $0.subtracting(said.leaving).sorted() }).sorted(by: { $0.lexicographicallyPrecedes($1) }) {
                guard var first = faceLabels.first.map(root) else { continue }
                for label in faceLabels.dropFirst() {
                    let other = root(label)
                    guard other != first else { continue }
                    if let one = person[first], let two = person[other], one != two { continue }
                    let (keep, drop) = first < other ? (first, other) : (other, first)
                    parent[drop] = keep
                    person[keep] = person[keep] ?? person[drop]
                    first = keep
                }
            }
            let roots = Set(labels.map(root)).sorted()
            let index = Dictionary(uniqueKeysWithValues: roots.enumerated().map { ($0.element, $0.offset + 1) })
            for label in labels { number[label] = index[root(label)] }
        }

        /// The person a face is said to be, and the people it is said not to be.
        func decisions(for face: Int64) -> (person: Int?, rejected: Set<Int>) {
            let labels = said.labels[face] ?? []
            let person = labels.filter { said.people.contains($0) }.sorted().first ?? labels.subtracting(said.leaving).sorted().first
            let own = person.flatMap { number[$0] }
            var rejected = Set<Int>()
            for pair in said.different {
                for (mine, theirs) in [(pair[0], pair[1]), (pair[1], pair[0])] where labels.contains(mine) {
                    if let other = number[theirs], other != own { rejected.insert(other) }
                }
            }
            return (own, rejected)
        }
    }
}
