import XCTest

final class ToolboxURLTests: XCTestCase {
    private let baseURLs = [
        "https://service.apprtc.cn/toolbox",
        "https://service.agora.io/toolbox-global",
        "https://toolbox-dev.example.com"
    ]

    func testJoinsProductionAndRootHostsWithOneSeparator() {
        for baseURL in baseURLs {
            for baseSuffix in ["", "/", "//"] {
                for pathPrefix in ["", "/", "//"] {
                    let path = "convoai/v5/start"
                    XCTAssertEqual(ToolboxURL.join(baseURL + baseSuffix, pathPrefix + path), "\(baseURL)/\(path)")
                }
            }
        }
    }

    func testLeavesEndpointQueryUnchanged() {
        let baseURL = baseURLs[0]
        let path = "convoai/v5/customPresets/search?key=a//b&other=%2F%2F"
        XCTAssertEqual(ToolboxURL.join(baseURL + "/", "/" + path), "\(baseURL)/\(path)")
    }
}
