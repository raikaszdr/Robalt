import AppKit
import Foundation
@testable import RobaltCore

func runLayoutServiceTests() {
    let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let two = makeInstances(2)
    let three = makeInstances(3)

    test("twoInstancesTileIntoTwoEqualNonOverlappingHalves") {
        let frames = LayoutService.layoutDescription(instances: two, screenFrame: screen)
        try expect(frames.count == 2, "expected 2 frames")
        try expect(frames[0] == NSRect(x: 0, y: 0, width: 720, height: 900), "left half wrong: \(frames[0])")
        try expect(frames[1] == NSRect(x: 720, y: 0, width: 720, height: 900), "right half wrong: \(frames[1])")
        try expect(!frames[0].intersects(frames[1]), "frames must not overlap")
    }

    test("threeInstancesDivideWidthEvenly") {
        let frames = LayoutService.layoutDescription(instances: three, screenFrame: screen)
        try expect(frames.count == 3, "expected 3 frames")
        try expect(frames.allSatisfy { $0.height == 900 }, "all frames should fill screen height")
        try expect(frames[0].origin.x == 0 && frames[1].origin.x == 480 && frames[2].origin.x == 960,
                   "x origins wrong: \(frames.map(\.origin.x))")
        try expect(!frames[0].intersects(frames[1]) && !frames[1].intersects(frames[2]), "frames must not overlap")
    }

    test("singleInstanceFillsScreen") {
        let frames = LayoutService.layoutDescription(instances: makeInstances(1), screenFrame: screen)
        try expect(frames == [screen], "single frame should equal screen")
    }

    test("emptyInstancesReturnsNoFrames") {
        let frames = LayoutService.layoutDescription(instances: [], screenFrame: screen)
        try expect(frames.isEmpty, "expected no frames")
    }
}

private func makeInstances(_ count: Int) -> [RobloxInstance] {
    (0..<count).map { i in
        RobloxInstance(id: UUID(), displayName: "Account \(i + 1)", appPath: URL(fileURLWithPath: "/tmp/\(i).app"))
    }
}
