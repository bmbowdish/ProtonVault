import XCTest
@testable import ProtonVault
final class ToastTests: XCTestCase {
    func testExpiryAndPersistentWarnings() {
        var queue = ToastQueue()
        let now = Date(timeIntervalSince1970:100)
        queue.add(.success,title:"Saved",message:"Done",now:now)
        queue.add(.warning,title:"Warning",message:"Review",now:now)
        XCTAssertEqual(queue.items.first?.remaining(at:now.addingTimeInterval(2)),0.5)
        queue.expire(at:now.addingTimeInterval(3.9))
        XCTAssertEqual(queue.items.count,2)
        queue.expire(at:now.addingTimeInterval(4))
        XCTAssertEqual(queue.items.map(\.kind),[.warning])
        queue.dismiss(queue.items[0].id)
        XCTAssertTrue(queue.items.isEmpty)
    }
    func testDuplicateAndQueueLimit() {
        var queue = ToastQueue()
        queue.add(.error,title:"Failure",message:"Same")
        queue.add(.error,title:"Failure",message:"Same")
        XCTAssertEqual(queue.items.count,1)
        for i in 0..<8 { queue.add(.info,title:"Info",message:String(i)) }
        XCTAssertEqual(queue.items.count,4)
        XCTAssertEqual(queue.items.first?.kind,.error)
    }
}
