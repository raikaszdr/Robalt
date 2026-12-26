import Foundation

struct ExpectFailure: Error, CustomStringConvertible {
    let description: String
}

nonisolated(unsafe) var passedTests = 0
nonisolated(unsafe) var failedTests: [String] = []

func test(_ name: String, _ body: () throws -> Void) {
    do {
        try body()
        passedTests += 1
        print("PASS  \(name)")
    } catch {
        let message = "\(name): \(error)"
        failedTests.append(message)
        print("FAIL  \(message)")
    }
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String = "",
            file: StaticString = #filePath, line: UInt = #line) throws {
    if !condition() {
        throw ExpectFailure(description: "\(file):\(line) \(message)")
    }
}

func finishTests() {
    print("----")
    print("\(passedTests) passed, \(failedTests.count) failed")
    if !failedTests.isEmpty { exit(1) }
}
