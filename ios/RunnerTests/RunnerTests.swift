import XCTest

final class RunnerTests: XCTestCase {
  func testAppDoesNotAllowArbitraryNetworkLoads() {
    let settings = Bundle.main.infoDictionary?["NSAppTransportSecurity"] as? [String: Any]
    XCTAssertNotEqual(settings?["NSAllowsArbitraryLoads"] as? Bool, true)
  }
}
