import XCTest
@testable import MindDeskCore

final class WorkweftNavigationTests: XCTestCase {
    func testExactPairAndNodeWithoutCommandsOrCredentials() throws {
        let value = try WorkweftNavigation(url: URL(string: "minddesk://workweft?pair=p&project=r&workspace=w&node=note%3A1")!)
        XCTAssertEqual(value.nodeID, "note:1")
        XCTAssertEqual(value.workspaceID, "w")
        for address in ["minddesk://workweft?pair=p&project=r&workspace=w&token=secret", "minddesk://workweft?pair=p&pair=q&project=r&workspace=w", "minddesk://workweft?pair=p&project=r", "https://workweft?pair=p&project=r&workspace=w"] {
            XCTAssertThrowsError(try WorkweftNavigation(url: URL(string: address)!))
        }
    }
}
