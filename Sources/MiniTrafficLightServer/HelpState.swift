import Foundation
import NIOWebSocket

// MARK: - Location and Route Data Models
public struct LocationData: Codable {
    public let latitude: Double
    public let longitude: Double
    public let accuracy: Double?
    public let timestamp: String?
    
    public init(latitude: Double, longitude: Double, accuracy: Double? = nil, timestamp: String? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.accuracy = accuracy
        self.timestamp = timestamp
    }
}

public struct RouteWaypoint: Codable {
    public let stepIndex: Int
    public let coordinateIndex: Int?  // Index within the step's polyline coordinates
    public let latitude: Double
    public let longitude: Double
    public let instructions: String
    public let distance: Double
    public let isCurrentStep: Bool
    public let isFirstCoordinateInStep: Bool?  // True if this is the first coordinate in the step
    
    public init(stepIndex: Int, coordinateIndex: Int? = nil, latitude: Double, longitude: Double, instructions: String, distance: Double, isCurrentStep: Bool, isFirstCoordinateInStep: Bool? = nil) {
        self.stepIndex = stepIndex
        self.coordinateIndex = coordinateIndex
        self.latitude = latitude
        self.longitude = longitude
        self.instructions = instructions
        self.distance = distance
        self.isCurrentStep = isCurrentStep
        self.isFirstCoordinateInStep = isFirstCoordinateInStep
    }
}

public struct DestinationData: Codable {
    public let name: String
    public let latitude: Double
    public let longitude: Double
    public let address: String
    
    public init(name: String, latitude: Double, longitude: Double, address: String) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
    }
}

public struct RouteData: Codable {
    public let isNavigating: Bool
    public let currentStepIndex: Int?
    public let totalSteps: Int?
    public let remainingDistance: Double?
    public let estimatedTimeRemaining: Double?
    public let waypoints: [RouteWaypoint]?
    public let destination: DestinationData?
    
    public init(isNavigating: Bool, currentStepIndex: Int? = nil, totalSteps: Int? = nil, remainingDistance: Double? = nil, estimatedTimeRemaining: Double? = nil, waypoints: [RouteWaypoint]? = nil, destination: DestinationData? = nil) {
        self.isNavigating = isNavigating
        self.currentStepIndex = currentStepIndex
        self.totalSteps = totalSteps
        self.remainingDistance = remainingDistance
        self.estimatedTimeRemaining = estimatedTimeRemaining
        self.waypoints = waypoints
        self.destination = destination
    }
}

public struct LocationUpdate: Codable {
    public let userId: String
    public let latitude: Double
    public let longitude: Double
    public let accuracy: Double?
    public let timestamp: String
    public let speed: Double?
    public let heading: Double?
    
    public init(userId: String, latitude: Double, longitude: Double, accuracy: Double? = nil, timestamp: String, speed: Double? = nil, heading: Double? = nil) {
        self.userId = userId
        self.latitude = latitude
        self.longitude = longitude
        self.accuracy = accuracy
        self.timestamp = timestamp
        self.speed = speed
        self.heading = heading
    }
}

public struct DeviceInfo: Codable {
    public let model: String
    public let systemVersion: String
    public let appVersion: String
    
    public init(model: String, systemVersion: String, appVersion: String) {
        self.model = model
        self.systemVersion = systemVersion
        self.appVersion = appVersion
    }
}

// MARK: - Core Data Models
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
    public let location: LocationData?
    public let route: RouteData?
    public let deviceInfo: DeviceInfo?
    public let message: String
    
    public init(id: String, requesterInfo: String, timestamp: Date, requesterConnectionId: String, location: LocationData? = nil, route: RouteData? = nil, deviceInfo: DeviceInfo? = nil, message: String) {
        self.id = id
        self.requesterInfo = requesterInfo
        self.timestamp = timestamp
        self.requesterConnectionId = requesterConnectionId
        self.location = location
        self.route = route
        self.deviceInfo = deviceInfo
        self.message = message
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

public struct LocationUpdateResponse: Codable {
    public let success: Bool
    public let message: String
    public let userId: String
    public let timestamp: String
    
    public init(success: Bool, message: String, userId: String, timestamp: String) {
        self.success = success
        self.message = message
        self.userId = userId
        self.timestamp = timestamp
    }
}

public actor HelpState {
    private var connectedUsers = 0
    private var helpRequests: [String: HelpRequest] = [:]
    private var userLocationUpdates: [String: LocationUpdate] = [:]
    
    public init() {
    }
    
    public func connectionOpened() {
        connectedUsers += 1
    }
    
    public func connectionClosed() {
        connectedUsers = max(0, connectedUsers - 1)
    }
    
    public func submitHelpRequest(info: String, fromConnectionId: String, location: LocationData? = nil, route: RouteData? = nil, deviceInfo: DeviceInfo? = nil, message: String = "Help needed from MagicTrafficLight user") -> HelpRequestResponse {
        let requestId = UUID().uuidString
        let request = HelpRequest(
            id: requestId, 
            requesterInfo: info, 
            timestamp: Date(), 
            requesterConnectionId: fromConnectionId,
            location: location,
            route: route,
            deviceInfo: deviceInfo,
            message: message
        )
        helpRequests[requestId] = request
        
        print("📍 Enhanced help request submitted:")
        print("   Request ID: \(requestId)")
        print("   From: \(info) (connection: \(fromConnectionId))")
        print("   Message: \(message)")
        
        if let location = location {
            print("   📍 Location: \(location.latitude), \(location.longitude)")
            if let accuracy = location.accuracy {
                print("   📍 Accuracy: \(accuracy)m")
            }
        }
        
        if let route = route, route.isNavigating {
            print("   🗺️ Navigation active:")
            if let destination = route.destination {
                print("   🎯 Destination: \(destination.name)")
                print("   📍 Destination coords: \(destination.latitude), \(destination.longitude)")
            }
            if let currentStep = route.currentStepIndex, let totalSteps = route.totalSteps {
                print("   🚶 Progress: Step \(currentStep + 1) of \(totalSteps)")
            }
            if let remainingDistance = route.remainingDistance {
                print("   📏 Remaining: \(String(format: "%.1f", remainingDistance))m")
            }
            if let waypoints = route.waypoints {
                print("   🛣️ Waypoints: \(waypoints.count) route steps")
                for (index, waypoint) in waypoints.enumerated() {
                    let status = waypoint.isCurrentStep ? " (CURRENT)" : ""
                    print("     Step \(index + 1): \(waypoint.instructions)\(status)")
                }
            }
        } else {
            print("   🚫 Not currently navigating")
        }
        
        if let deviceInfo = deviceInfo {
            print("   📱 Device: \(deviceInfo.model) iOS \(deviceInfo.systemVersion)")
        }
        
        return HelpRequestResponse(success: true, requestId: requestId, message: "Help request submitted successfully")
    }
    
    public func acceptAnyHelpRequest(helperInfo: String) -> HelpAcceptanceResult {
        // 🆕 UNCONDITIONAL ACCEPTANCE: If someone sends "accept_help", help is accepted regardless
        if helpRequests.isEmpty {
            // No actual requests, but still accept unconditionally for testing/demo purposes
            print("✅ Unconditional help acceptance by \(helperInfo) - no pending requests, but accepting anyway")
            return HelpAcceptanceResult(success: true, requestId: "demo-acceptance", helperInfo: helperInfo, message: "Help accepted unconditionally (no pending requests)", originalRequesterConnectionId: nil)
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
    
    public func updateUserLocation(_ locationUpdate: LocationUpdate) -> LocationUpdateResponse {
        userLocationUpdates[locationUpdate.userId] = locationUpdate
        
        print("📍 Location updated for user \(locationUpdate.userId): lat=\(String(format: "%.6f", locationUpdate.latitude)), lng=\(String(format: "%.6f", locationUpdate.longitude))")
        
        return LocationUpdateResponse(
            success: true,
            message: "Location updated successfully",
            userId: locationUpdate.userId,
            timestamp: locationUpdate.timestamp
        )
    }
    
    public func getUserLocation(_ userId: String) -> LocationUpdate? {
        return userLocationUpdates[userId]
    }
    
    public func getAllActiveUserLocations() -> [LocationUpdate] {
        return Array(userLocationUpdates.values)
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
