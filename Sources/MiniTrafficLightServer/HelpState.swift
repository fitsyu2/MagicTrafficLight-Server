import Foundation
import NIOWebSocket

public struct HelpStatus: Codable {
    public let connected_users: Int
    public let pending_requests: Int
    
    public init(connected_users: Int, pending_requests: Int) {
        self.connected_users = connected_users
        self.pending_requests = pending_requests
    }
}

public struct HelpRequest: Codable {
    public let id: String
    public let requesterInfo: String
    public let timestamp: Date
    public let requesterConnectionId: String
    
    public init(id: String, requesterInfo: String, timestamp: Date, requesterConnectionId: String) {
        self.id = id
        self.requesterInfo = requesterInfo
        self.timestamp = timestamp
        self.requesterConnectionId = requesterConnectionId
    }
}

public struct HelpRequestResponse: Codable {
    public let success: Bool
    public let requestId: String?
    public let message: String
    
    public init(success: Bool, requestId: String?, message: String) {
        self.success = success
        self.requestId = requestId
        self.message = message
    }
}

public struct HelpAcceptanceResult: Codable {
    public let success: Bool
    public let requestId: String?
    public let helperInfo: String?
    public let message: String
    public let originalRequesterConnectionId: String?
    
    public init(success: Bool, requestId: String?, helperInfo: String?, message: String, originalRequesterConnectionId: String? = nil) {
        self.success = success
        self.requestId = requestId
        self.helperInfo = helperInfo
        self.message = message
        self.originalRequesterConnectionId = originalRequesterConnectionId
    }
}

public struct ClearRequestsResponse: Codable {
    public let success: Bool
    public let clearedCount: Int
    public let message: String
    
    public init(success: Bool, clearedCount: Int, message: String) {
        self.success = success
        self.clearedCount = clearedCount
        self.message = message
    }
}

public actor HelpState {
    private var connectedUsers = 0
    private var helpRequests: [String: HelpRequest] = [:]
    
    public init() {
    }
    
    public func connectionOpened() {
        connectedUsers += 1
    }
    
    public func connectionClosed() {
        connectedUsers = max(0, connectedUsers - 1)
    }
    
    public func submitHelpRequest(info: String, fromConnectionId: String) -> HelpRequestResponse {
        let requestId = UUID().uuidString
        let request = HelpRequest(id: requestId, requesterInfo: info, timestamp: Date(), requesterConnectionId: fromConnectionId)
        helpRequests[requestId] = request
        
        print("Help request submitted: \(requestId) from \(info) (connection: \(fromConnectionId))")
        return HelpRequestResponse(success: true, requestId: requestId, message: "Help request submitted successfully")
    }
    
    public func acceptAnyHelpRequest(helperInfo: String) -> HelpAcceptanceResult {
        // Accept the oldest pending request (FIFO)
        guard !helpRequests.isEmpty else {
            return HelpAcceptanceResult(success: false, requestId: nil, helperInfo: nil, message: "No pending help requests")
        }
        
        // Find the oldest request by timestamp
        let oldestRequest = helpRequests.values.min { $0.timestamp < $1.timestamp }!
        helpRequests.removeValue(forKey: oldestRequest.id)
        
        print("Help request \(oldestRequest.id) accepted by \(helperInfo), notifying original requester on connection \(oldestRequest.requesterConnectionId)")
        return HelpAcceptanceResult(success: true, requestId: oldestRequest.id, helperInfo: helperInfo, message: "Help request accepted successfully", originalRequesterConnectionId: oldestRequest.requesterConnectionId)
    }
    
    public func getPendingRequests() -> [HelpRequest] {
        return Array(helpRequests.values).sorted { $0.timestamp < $1.timestamp }
    }
    
    public func snapshot() -> HelpStatus {
        let pendingCount = helpRequests.count
        print("Status snapshot: connected_users=\(connectedUsers), pending_requests=\(pendingCount)")
        return HelpStatus(connected_users: connectedUsers, pending_requests: pendingCount)
    }
    
    public func clearAllRequests() -> ClearRequestsResponse {
        let clearedCount = helpRequests.count
        helpRequests.removeAll()
        print("Cleared \(clearedCount) pending help requests")
        return ClearRequestsResponse(
            success: true, 
            clearedCount: clearedCount, 
            message: "Cleared \(clearedCount) pending help request\(clearedCount == 1 ? "" : "s")"
        )
    }
}
