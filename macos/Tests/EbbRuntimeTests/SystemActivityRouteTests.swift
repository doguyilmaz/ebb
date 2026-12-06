import Darwin
import Testing
@testable import EbbRuntime

struct SystemActivityRouteTests {
    @Test func routeCountersKeep64BitsAndHandleUnalignedMessages() throws {
        var message = if_msghdr2()
        message.ifm_msglen = UInt16(MemoryLayout.size(ofValue: message))
        message.ifm_version = UInt8(RTM_VERSION); message.ifm_type = UInt8(RTM_IFINFO2); message.ifm_index = 7
        message.ifm_data.ifi_ibytes = UInt64(UInt32.max) + 123
        message.ifm_data.ifi_obytes = 9_000_000_000
        let payload = withUnsafeBytes(of: &message) { Array($0) }
        // An unrelated 5-byte message makes the following structure unaligned.
        let bytes: [UInt8] = [5, 0, UInt8(RTM_VERSION), 1, 0] + payload
        #expect(SystemActivityRouteParser.counters(in: bytes, index: 7) == .init(read: UInt64(UInt32.max) + 123, write: 9_000_000_000))
        #expect(SystemActivityRouteParser.counters(in: bytes, index: 8) == nil)
    }

    @Test(arguments: [[], [0], [0, 0, 0, 0], [255, 255, 5, 1], [3, 0, 5, 1]])
    func malformedRouteMessagesAreRejected(_ bytes: [UInt8]) {
        #expect(SystemActivityRouteParser.counters(in: bytes, index: 1) == nil)
    }

    @Test func boundedMalformedBuffersCannotEscapeTheParserBounds() {
        var state: UInt64 = 0xebb262
        for length in 0...512 {
            let bytes = (0..<length).map { _ -> UInt8 in
                state = state &* 6_364_136_223_846_793_005 &+ 1
                return UInt8(truncatingIfNeeded: state >> 32)
            }
            _ = SystemActivityRouteParser.counters(in: bytes, index: 7)
        }
    }
}
