#!/usr/bin/env swift

import Foundation

// Demo script to show the help request notification functionality
print("🧪 Testing Help Request Acceptance Notification Logic")
print(String(repeating: "=", count: 60))

// Simulate the core HelpState logic
struct HelpRequest {
    let id: String
    let requesterInfo: String
    let timestamp: Date
    let requesterConnectionId: String
}

struct HelpRequestResponse {
    let success: Bool
    let requestId: String?
    let message: String
}

struct HelpAcceptanceResult {
    let success: Bool
    let requestId: String?
    let helperInfo: String?
    let message: String
    let originalRequesterConnectionId: String?
}

actor HelpStateDemo {
    private var helpRequests: [String: HelpRequest] = [:]
    
    func submitHelpRequest(info: String, fromConnectionId: String) -> HelpRequestResponse {
        let requestId = UUID().uuidString
        let request = HelpRequest(id: requestId, requesterInfo: info, timestamp: Date(), requesterConnectionId: fromConnectionId)
        helpRequests[requestId] = request
        
        print("📝 Help request submitted: \(requestId)")
        print("   From connection: \(fromConnectionId)")
        print("   Info: \(info)")
        
        return HelpRequestResponse(success: true, requestId: requestId, message: "Help request submitted successfully")
    }
    
    func acceptAnyHelpRequest(helperInfo: String) -> HelpAcceptanceResult {
        guard !helpRequests.isEmpty else {
            return HelpAcceptanceResult(success: false, requestId: nil, helperInfo: nil, message: "No pending help requests", originalRequesterConnectionId: nil)
        }
        
        // Find the oldest request by timestamp
        let oldestRequest = helpRequests.values.min { $0.timestamp < $1.timestamp }!
        helpRequests.removeValue(forKey: oldestRequest.id)
        
        print("✅ Help request accepted: \(oldestRequest.id)")
        print("   Accepted by: \(helperInfo)")
        print("   Original requester connection: \(oldestRequest.requesterConnectionId)")
        
        return HelpAcceptanceResult(success: true, requestId: oldestRequest.id, helperInfo: helperInfo, message: "Help request accepted successfully", originalRequesterConnectionId: oldestRequest.requesterConnectionId)
    }
    
    func getPendingCount() async -> Int {
        return helpRequests.count
    }
}

// Test the logic
Task {
    let helpState = HelpStateDemo()
    
    print("🎬 Starting demo...")
    
    // iOS client submits help request
    let iosConnectionId = "ios-client-123"
    let submitResponse = await helpState.submitHelpRequest(info: "iOS User: need navigation help", fromConnectionId: iosConnectionId)
    
    print("\n📱 iOS Client Response:")
    print("   Success: \(submitResponse.success)")
    print("   Request ID: \(submitResponse.requestId ?? "none")")
    
    // Check pending requests
    let pendingCount = await helpState.getPendingCount()
    print("\n📋 Pending requests: \(pendingCount)")
    
    // Helper accepts the request
    print("\n🛠️ Helper accepting request...")
    let acceptResponse = await helpState.acceptAnyHelpRequest(helperInfo: "Postman Helper")
    
    print("\n✨ Acceptance Response:")
    print("   Success: \(acceptResponse.success)")
    print("   Helper Info: \(acceptResponse.helperInfo ?? "none")")
    print("   Original Requester Connection: \(acceptResponse.originalRequesterConnectionId ?? "none")")
    
    if acceptResponse.success, let connectionId = acceptResponse.originalRequesterConnectionId {
        print("\n🔔 NOTIFICATION READY:")
        print("   Should send 'help_request_accepted' message to connection: \(connectionId)")
        print("   Message: Your help request has been accepted!")
        print("   Helper: \(acceptResponse.helperInfo ?? "unknown")")
    }
    
    // Verify no pending requests remain
    let finalPendingCount = await helpState.getPendingCount()
    print("\n📋 Final pending requests: \(finalPendingCount)")
    
    print("\n🎉 Demo completed successfully!")
    print("The server now properly tracks which connection submitted each help request")
    print("and can notify the original requester when their request is accepted.")
}

RunLoop.main.run()