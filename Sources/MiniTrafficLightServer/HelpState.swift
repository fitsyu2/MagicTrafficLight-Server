import Foundation

struct HelpStatus: Codable {
    let connected_users: Int
    let pending_requests: Int
}

struct HelpRequest: Codable {
    let id: String
    let requesterInfo: String
    let timestamp: Date
}

struct HelpRequestResponse: Codable {
    let success: Bool
    let requestId: String?
    let message: String
}

struct HelpAcceptance: Codable {
    let success: Bool
    let requestId: String?
    let helperInfo: String?
    let message: String
}

actor HelpState {
    private var connectedUsers = 0
    private var helpRequests: [String: HelpRequest] = [:]
    
    func connectionOpened() {
        connectedUsers += 1
    }
    
    func connectionClosed() {
        connectedUsers = max(0, connectedUsers - 1)
    }
    
    func submitHelpRequest(info: String) -> HelpRequestResponse {
        let requestId = UUID().uuidString
        let request = HelpRequest(id: requestId, requesterInfo: info, timestamp: Date())
        helpRequests[requestId] = request
        
        print("Help request submitted: \(requestId) from \(info)")
        return HelpRequestResponse(success: true, requestId: requestId, message: "Help request submitted successfully")
    }
    
    func acceptAnyHelpRequest(helperInfo: String) -> HelpAcceptance {
        // Accept the oldest pending request (FIFO)
        guard !helpRequests.isEmpty else {
            return HelpAcceptance(success: false, requestId: nil, helperInfo: nil, message: "No pending help requests")
        }
        
        // Find the oldest request by timestamp
        let oldestRequest = helpRequests.values.min { $0.timestamp < $1.timestamp }!
        helpRequests.removeValue(forKey: oldestRequest.id)
        
        print("Help request \(oldestRequest.id) accepted by \(helperInfo)")
        return HelpAcceptance(success: true, requestId: oldestRequest.id, helperInfo: helperInfo, message: "Help request accepted successfully")
    }
    
    func getPendingRequests() -> [HelpRequest] {
        return Array(helpRequests.values).sorted { $0.timestamp < $1.timestamp }
    }
    
    func snapshot() -> HelpStatus {
        let pendingCount = helpRequests.count
        print("Status snapshot: connected_users=\(connectedUsers), pending_requests=\(pendingCount)")
        return HelpStatus(connected_users: connectedUsers, pending_requests: pendingCount)
    }
}
