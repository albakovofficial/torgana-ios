import XCTest
@testable import Torgana

/// VPN узнаём по сетевым подключениям iPhone: Wi-Fi и мобильная сеть — не VPN.
final class VpnCheckTests: XCTestCase {
    func testTunnels() {
        for on in [["en0", "utun4"], ["pdp_ip0", "ipsec1"], ["ppp0"], ["tap0", "en0"], ["tun0"]] { XCTAssertTrue(VpnCheck.hasTunnel(on), "\(on)") }
        for off in [[], ["en0"], ["en0", "pdp_ip0", "awdl0"], ["pdp_ip0"], ["bridge100", "en2"]] { XCTAssertFalse(VpnCheck.hasTunnel(off), "\(off)") }
    }
}
