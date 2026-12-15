import XCTest
@testable import Mono

final class SmokeTests: XCTestCase {
    func testAppModuleLoads() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.local.mono")
    }
}
