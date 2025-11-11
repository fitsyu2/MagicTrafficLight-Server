import XCTest
@testable import MiniTrafficLightServerLib

final class HelpStateNotificationTests: XCTestCase {
    
    func testHelpRequestTracksConnectionID() async throws {
        // Test that HelpState properly tracks connection IDs and returns them on acceptance
        let helpState = HelpState()
        
        // Simulate iOS client connection
        let iosConnectionId = "ios-client-123"
        
        // iOS client submits help request
        let submitResponse = await helpState.submitHelpRequest(info: "iOS User: need navigation help", fromConnectionId: iosConnectionId)
        XCTAssertTrue(submitResponse.success)
        XCTAssertNotNil(submitResponse.requestId)
        
        // Verify pending requests
        let pendingBefore = await helpState.getPendingRequests()
        XCTAssertEqual(pendingBefore.count, 1)
        XCTAssertEqual(pendingBefore.first?.requesterConnectionId, iosConnectionId)
        
        // Helper accepts the request
        let acceptResponse = await helpState.acceptAnyHelpRequest(helperInfo: "Test Helper")
        XCTAssertTrue(acceptResponse.success)
        XCTAssertEqual(acceptResponse.originalRequesterConnectionId, iosConnectionId)
        XCTAssertEqual(acceptResponse.helperInfo, "Test Helper")
        XCTAssertNotNil(acceptResponse.requestId)
        
        // Verify the request was removed from pending requests
        let pendingAfter = await helpState.getPendingRequests()
        XCTAssertTrue(pendingAfter.isEmpty)
        
        print("✅ Help request acceptance logic test completed successfully")
        print("   - Original requester connection: \(iosConnectionId)")
        print("   - Request accepted by: \(acceptResponse.helperInfo ?? "unknown")")
        print("   - Should notify connection: \(acceptResponse.originalRequesterConnectionId ?? "none")")
    }
    
    func testMultipleHelpRequestsProcessedInOrder() async throws {
        // Test that requests are processed in FIFO order and connection IDs are tracked correctly
        let helpState = HelpState()
        
        let connection1 = "client-1"
        let connection2 = "client-2" 
        let connection3 = "client-3"
        
        // Submit multiple help requests
        let response1 = await helpState.submitHelpRequest(info: "Client 1: help needed", fromConnectionId: connection1)
        let response2 = await helpState.submitHelpRequest(info: "Client 2: also needs help", fromConnectionId: connection2)
        let response3 = await helpState.submitHelpRequest(info: "Client 3: urgent help", fromConnectionId: connection3)
        
        XCTAssertTrue(response1.success)
        XCTAssertTrue(response2.success)
        XCTAssertTrue(response3.success)
        
        // Verify pending count
        let pending = await helpState.getPendingRequests()
        XCTAssertEqual(pending.count, 3)
        
        // Accept first request (should be the oldest)
        let acceptance1 = await helpState.acceptAnyHelpRequest(helperInfo: "Helper 1")
        XCTAssertTrue(acceptance1.success)
        XCTAssertEqual(acceptance1.originalRequesterConnectionId, connection1)
        
        // Accept second request
        let acceptance2 = await helpState.acceptAnyHelpRequest(helperInfo: "Helper 2")
        XCTAssertTrue(acceptance2.success)
        XCTAssertEqual(acceptance2.originalRequesterConnectionId, connection2)
        
        // Verify only one request remaining
        let remainingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(remainingRequests.count, 1)
        XCTAssertEqual(remainingRequests.first?.requesterConnectionId, connection3)
    }
    
    func testNoRequestsToAccept() async throws {
        // Test behavior when trying to accept help request when none are pending
        // 🆕 With unconditional acceptance, this should now succeed
        let helpState = HelpState()
        
        let response = await helpState.acceptAnyHelpRequest(helperInfo: "Eager Helper")
        XCTAssertTrue(response.success) // Changed: Now accepts unconditionally
        XCTAssertNil(response.originalRequesterConnectionId) // Still nil since no real requests
        XCTAssertEqual(response.message, "Help accepted unconditionally (no pending requests)")
    }
    
    func testClearAllRequests() async throws {
        // Test the clear_requests functionality
        let helpState = HelpState()
        
        // Add some help requests
        await helpState.submitHelpRequest(info: "User 1: help needed", fromConnectionId: "conn-1")
        await helpState.submitHelpRequest(info: "User 2: emergency", fromConnectionId: "conn-2")
        await helpState.submitHelpRequest(info: "User 3: traffic issue", fromConnectionId: "conn-3")
        
        // Verify requests were added
        let pendingBefore = await helpState.getPendingRequests()
        XCTAssertEqual(pendingBefore.count, 3)
        
        // Clear all requests
        let clearResponse = await helpState.clearAllRequests()
        XCTAssertTrue(clearResponse.success)
        XCTAssertEqual(clearResponse.clearedCount, 3)
        XCTAssertEqual(clearResponse.message, "Cleared 3 pending help requests")
        
        // Verify requests were cleared
        let pendingAfter = await helpState.getPendingRequests()
        XCTAssertEqual(pendingAfter.count, 0)
        
        // Test clearing when no requests exist
        let clearEmpty = await helpState.clearAllRequests()
        XCTAssertTrue(clearEmpty.success)
        XCTAssertEqual(clearEmpty.clearedCount, 0)
        XCTAssertEqual(clearEmpty.message, "Cleared 0 pending help requests")
        
        print("✅ Clear requests test completed successfully")
    }
}