import XCTest
@testable import MiniTrafficLightServerLib

final class ClearRequestsTests: XCTestCase {
    
    func testClearRequestsBasicFunctionality() async throws {
        // Test the clear_requests functionality at the HelpState level
        let helpState = HelpState()
        
        // Add some help requests to populate the queue
        let request1 = await helpState.submitHelpRequest(info: "User 1: Traffic light stuck", fromConnectionId: "conn-1")
        let request2 = await helpState.submitHelpRequest(info: "User 2: Emergency vehicle", fromConnectionId: "conn-2")
        let request3 = await helpState.submitHelpRequest(info: "User 3: Pedestrian crossing", fromConnectionId: "conn-3")
        
        // Verify requests were added successfully
        XCTAssertTrue(request1.success)
        XCTAssertTrue(request2.success)
        XCTAssertTrue(request3.success)
        
        // Check pending requests before clearing
        let pendingBefore = await helpState.getPendingRequests()
        XCTAssertEqual(pendingBefore.count, 3, "Should have 3 pending requests")
        
        // Test clear operation
        let clearResponse = await helpState.clearAllRequests()
        XCTAssertTrue(clearResponse.success, "Clear operation should succeed")
        XCTAssertEqual(clearResponse.clearedCount, 3, "Should clear exactly 3 requests")
        XCTAssertEqual(clearResponse.message, "Cleared 3 pending help requests", "Message should be correct")
        
        // Verify requests were actually cleared
        let pendingAfter = await helpState.getPendingRequests()
        XCTAssertEqual(pendingAfter.count, 0, "Should have 0 pending requests after clearing")
        
        print("✅ Clear requests basic functionality test completed")
        print("   - Requests before clear: \(pendingBefore.count)")
        print("   - Requests cleared: \(clearResponse.clearedCount)")
        print("   - Requests after clear: \(pendingAfter.count)")
    }
    
    func testClearRequestsWhenEmpty() async throws {
        // Test clearing when no requests are pending
        let helpState = HelpState()
        
        // Verify queue is empty initially
        let initialPending = await helpState.getPendingRequests()
        XCTAssertEqual(initialPending.count, 0, "Queue should start empty")
        
        // Clear empty queue
        let clearResponse = await helpState.clearAllRequests()
        XCTAssertTrue(clearResponse.success, "Clear should succeed even when empty")
        XCTAssertEqual(clearResponse.clearedCount, 0, "Should clear 0 requests")
        XCTAssertEqual(clearResponse.message, "Cleared 0 pending help requests", "Message should indicate nothing cleared")
        
        // Verify queue is still empty
        let finalPending = await helpState.getPendingRequests()
        XCTAssertEqual(finalPending.count, 0, "Queue should remain empty")
        
        print("✅ Clear empty queue test completed")
        print("   - Cleared from empty queue: \(clearResponse.clearedCount) requests")
    }
    
    func testClearRequestsAfterPartialAcceptance() async throws {
        // Test clearing after some requests have been accepted
        let helpState = HelpState()
        
        // Add 4 help requests
        await helpState.submitHelpRequest(info: "User 1: Help needed", fromConnectionId: "conn-1")
        await helpState.submitHelpRequest(info: "User 2: Emergency", fromConnectionId: "conn-2")  
        await helpState.submitHelpRequest(info: "User 3: Traffic issue", fromConnectionId: "conn-3")
        await helpState.submitHelpRequest(info: "User 4: Assistance needed", fromConnectionId: "conn-4")
        
        // Verify all 4 are pending
        let allPending = await helpState.getPendingRequests()
        XCTAssertEqual(allPending.count, 4, "Should have 4 pending requests")
        
        // Accept 2 requests (FIFO order)
        let accept1 = await helpState.acceptAnyHelpRequest(helperInfo: "Helper A")
        let accept2 = await helpState.acceptAnyHelpRequest(helperInfo: "Helper B")
        
        XCTAssertTrue(accept1.success)
        XCTAssertTrue(accept2.success)
        XCTAssertEqual(accept1.originalRequesterConnectionId, "conn-1") // First request
        XCTAssertEqual(accept2.originalRequesterConnectionId, "conn-2") // Second request
        
        // Verify 2 requests remain
        let remainingPending = await helpState.getPendingRequests()
        XCTAssertEqual(remainingPending.count, 2, "Should have 2 remaining requests")
        
        // Clear the remaining requests
        let clearResponse = await helpState.clearAllRequests()
        XCTAssertTrue(clearResponse.success)
        XCTAssertEqual(clearResponse.clearedCount, 2, "Should clear the 2 remaining requests")
        XCTAssertEqual(clearResponse.message, "Cleared 2 pending help requests")
        
        // Verify queue is now empty
        let finalPending = await helpState.getPendingRequests()
        XCTAssertEqual(finalPending.count, 0, "Queue should be empty after clearing")
        
        print("✅ Clear after partial acceptance test completed")
        print("   - Started with: \(allPending.count) requests")
        print("   - Accepted: 2 requests")
        print("   - Remained before clear: \(remainingPending.count)")
        print("   - Cleared: \(clearResponse.clearedCount)")
        print("   - Final count: \(finalPending.count)")
    }
    
    func testClearRequestsMultipleTimes() async throws {
        // Test clearing multiple times in sequence
        let helpState = HelpState()
        
        // First batch: Add 2 requests and clear
        await helpState.submitHelpRequest(info: "Batch 1 User A", fromConnectionId: "batch1-a")
        await helpState.submitHelpRequest(info: "Batch 1 User B", fromConnectionId: "batch1-b")
        
        let clear1 = await helpState.clearAllRequests()
        XCTAssertEqual(clear1.clearedCount, 2)
        
        // Second batch: Add 3 requests and clear
        await helpState.submitHelpRequest(info: "Batch 2 User A", fromConnectionId: "batch2-a")
        await helpState.submitHelpRequest(info: "Batch 2 User B", fromConnectionId: "batch2-b")
        await helpState.submitHelpRequest(info: "Batch 2 User C", fromConnectionId: "batch2-c")
        
        let clear2 = await helpState.clearAllRequests()
        XCTAssertEqual(clear2.clearedCount, 3)
        
        // Third clear on empty queue
        let clear3 = await helpState.clearAllRequests()
        XCTAssertEqual(clear3.clearedCount, 0)
        
        // Verify final state
        let finalPending = await helpState.getPendingRequests()
        XCTAssertEqual(finalPending.count, 0)
        
        print("✅ Multiple clear operations test completed")
        print("   - First clear: \(clear1.clearedCount) requests")
        print("   - Second clear: \(clear2.clearedCount) requests") 
        print("   - Third clear: \(clear3.clearedCount) requests")
    }
}