@_spi(PoolCLI) import PoolKit
@testable import PoolKitFaces
import Testing

@Suite struct DesertAntSeedsTests {
    /// `different([a, b], [c])`, then `different([a], [b])`: a and b share the first side, yet are not one person.
    @Test func twoFacesSaidApartAreNotJoinedThroughASideTheyShare() {
        let said = FaceLabels(
            labels: [1: ["different 1.0", "different 2.0"], 2: ["different 1.0", "different 2.1"], 3: ["different 1.1"]],
            different: [["different 1.0", "different 1.1"], ["different 2.0", "different 2.1"]])
        let seeds = DesertAntGrouper.Seeds(said)
        let (a, b, c) = (seeds.decisions(for: 1), seeds.decisions(for: 2), seeds.decisions(for: 3))
        #expect(a.person == nil || a.person != b.person)
        if let bPerson = b.person { #expect(a.rejected.contains(bPerson)) }
        if let cPerson = c.person { #expect(a.rejected.contains(cPerson) && b.rejected.contains(cPerson)) }
    }

    /// A face taken out of a group is nobody of its own and only rejects the faces that stay.
    @Test func aFaceThatLeftIsNoOneAndRejectsTheFacesThatStay() {
        let said = FaceLabels(
            labels: [1: ["different 1.0"], 2: ["different 1.1"], 3: ["different 1.1"]],
            different: [["different 1.0", "different 1.1"]], leaving: ["different 1.0"])
        let seeds = DesertAntGrouper.Seeds(said)
        let staying = seeds.decisions(for: 2)
        #expect(seeds.decisions(for: 1).person == nil)
        #expect(staying.person != nil && staying.person == seeds.decisions(for: 3).person)
        #expect(seeds.decisions(for: 1).rejected == [staying.person!])
    }
}
