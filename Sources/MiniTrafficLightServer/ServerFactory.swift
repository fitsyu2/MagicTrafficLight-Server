import Foundation
import Hummingbird
import HummingbirdWebSocket
import HummingbirdCore
import HummingbirdRouter
import Logging
import Dispatch
import NIOCore
import NIOWebSocket

// Helper struct for encoding Any values
struct AnyEncodable: Encodable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        if let value = value as? Bool {
            try container.encode(value)
        } else if let value = value as? Int {
            try container.encode(value)
        } else if let value = value as? Double {
            try container.encode(value)
        } else if let value = value as? String {
            try container.encode(value)
        } else if let value = value as? [Any] {
            try container.encode(value.map { AnyEncodable($0) })
        } else if let value = value as? [String: Any] {
            try container.encode(value.mapValues { AnyEncodable($0) })
        } else {
            try container.encodeNil()
        }
    }
}

struct JSONCodingKeys: CodingKey {
    var stringValue: String
    var intValue: Int?
    
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

public func createApplication() -> some ApplicationProtocol {
    let logger = Logger(label: "mini-traffic-light.help")
    let helpState = HelpState()
    let port = Int(ProcessInfo.processInfo.environment["PORT"] ?? "8080") ?? 8080
    
    // Connection registry to track WebSocket outbound channels
    actor ConnectionRegistry {
        private var connections: [String: WebSocketOutboundWriter] = [:]
        private var locationSubscribers: Set<String> = []
        
        func register(connectionId: String, outbound: WebSocketOutboundWriter) {
            connections[connectionId] = outbound
        }
        
        func unregister(connectionId: String) {
            connections.removeValue(forKey: connectionId)
            locationSubscribers.remove(connectionId)
        }
        
        func subscribeToLocationUpdates(connectionId: String) {
            locationSubscribers.insert(connectionId)
        }
        
        func unsubscribeFromLocationUpdates(connectionId: String) {
            locationSubscribers.remove(connectionId)
        }
        
        func broadcastStatusUpdate(_ helpState: HelpState) async {
            let status = await helpState.snapshot()
            let statusMessage = """
            {"type":"status_update","data":{"connected_users":\(status.connected_users),"pending_requests":\(status.pending_requests)}}
            """
            
            for connectionId in Array(connections.keys) {
                if let outbound = connections[connectionId] {
                    do {
                        try await outbound.write(.text(statusMessage))
                        print("📊 Broadcasted status update to connection \(connectionId): \(status.pending_requests) pending")
                    } catch {
                        print("❌ Failed to broadcast status to \(connectionId): \(error)")
                        // Remove dead connection
                        connections.removeValue(forKey: connectionId)
                        locationSubscribers.remove(connectionId)
                    }
                }
            }
        }
        
        func broadcastLocationUpdate(_ locationUpdate: LocationUpdate) async {
            let message = """
            {"type":"location_broadcast","data":{"userId":"\(locationUpdate.userId)","latitude":\(locationUpdate.latitude),"longitude":\(locationUpdate.longitude),"accuracy":\(locationUpdate.accuracy ?? 0),"timestamp":"\(locationUpdate.timestamp)","speed":\(locationUpdate.speed ?? 0),"heading":\(locationUpdate.heading ?? 0)}}
            """
            
            for subscriberId in locationSubscribers {
                if let outbound = connections[subscriberId] {
                    do {
                        try await outbound.write(.text(message))
                        print("📍 Broadcasted location to helper \(subscriberId)")
                    } catch {
                        print("❌ Failed to broadcast location to \(subscriberId): \(error)")
                        // Remove dead connection
                        connections.removeValue(forKey: subscriberId)
                        locationSubscribers.remove(subscriberId)
                    }
                }
            }
        }
        
        func sendMessage(to connectionId: String, message: String) async {
            if let outbound = connections[connectionId] {
                do {
                    try await outbound.write(.text(message))
                    print("✅ Sent message to connection \(connectionId)")
                } catch {
                    print("❌ Failed to send message to connection \(connectionId): \(error)")
                    // Remove dead connection
                    connections.removeValue(forKey: connectionId)
                    locationSubscribers.remove(connectionId)
                }
            } else {
                print("⚠️ Connection \(connectionId) not found in registry")
            }
        }
    }
    
    let connectionRegistry = ConnectionRegistry()

    // HTTP router (BasicWebSocketRequestContext so it can handle ws upgrades)
    let httpRouter = Router(context: BasicWebSocketRequestContext.self)

    // Root endpoint - API Documentation
    httpRouter.get("/") { _, _ -> Response in
        let apiDoc = """
MagicTrafficLight API

Simple WebSocket API for help requests and traffic light control.

Endpoints:
* GET /help/status - Get system status  
* WS /ws/help - WebSocket for help requests

WebSocket Message Types:
* help_request - Submit help request
* accept_help - Accept help request  
* location_update - Live location streaming (when accepted)
* subscribe_locations - Subscribe to live location broadcasts (for helpers)
* unsubscribe_locations - Unsubscribe from location broadcasts
* status - Get system status
* clear_requests - Clear all requests
* list_requests - List all requests

Sample Help Request Flow:

1. Submit Help Request
{
  "type": "help_request",
  "data": {
    "from": "user-id",
    "message": "Help needed",
    "location": {
      "latitude": 37.7749,
      "longitude": -122.4194,
      "accuracy": 5.0,
      "timestamp": "2025-11-11T22:15:00Z"
    },
    "route": {
      "isNavigating": true,
      "currentStepIndex": 2,
      "totalSteps": 5,
      "waypoints": [...],
      "destination": {...}
    },
    "deviceInfo": {
      "model": "iPhone 15 Pro",
      "systemVersion": "17.0",
      "appVersion": "1.0.0"
    }
  }
}

2. Receive Help Request (traffic controller)
{
  "type": "list_requests",
  "data": [
    {
      "from": "user-id",
      "message": "Help needed", 
      "location": { ... },
      "route": { ... },
      "deviceInfo": { ... }
    }
  ]
}

3. Accept Help Request
{
  "type": "accept_help",
  "data": {
    "from": "controller-id",
    "requestId": "request-id"
  }
}

4. Notification to iOS client
{
  "type": "help_accepted",
  "data": {
    "acceptedBy": "controller-id",
    "requestId": "request-id"
  }
}

See Postman collection for more examples.
"""
        
        var buffer = ByteBufferAllocator().buffer(capacity: apiDoc.utf8.count)
        buffer.writeString(apiDoc)
        logger.info("serving API documentation")
        return Response(status: .ok, headers: [.contentType: "text/plain; charset=utf-8"], body: .init(byteBuffer: buffer))
    }

    // Status endpoint
    httpRouter.get("help/status") { _, _ -> Response in
        let snapshot = await helpState.snapshot()
        let data = try JSONEncoder().encode(snapshot)
        var buffer = ByteBufferAllocator().buffer(capacity: data.count)
        buffer.writeBytes(data)
        logger.info("status snapshot", metadata: ["connected_users": .string("\(snapshot.connected_users)"), "pending_requests": .string("\(snapshot.pending_requests)")])
        return Response(status: .ok, headers: [.contentType: "application/json"], body: .init(byteBuffer: buffer))
    }

    // WebSocket router: only routes that can upgrade
    let wsRouter = Router(context: BasicWebSocketRequestContext.self)

    // JSON message types - now only used for outbound messages
    struct HelpOutboundEnvelope<T: Codable>: Codable { let type: String; let data: T }
    struct AckPayload: Codable { let ok: Bool }
    struct ErrorPayload: Codable { let error: String }
    struct SubmitHelpPayload: Codable { let requesterInfo: String }
    struct AcceptHelpPayload: Codable { let requestId: String; let helperInfo: String }
    struct HelpAcceptedNotification: Codable { 
        let success: Bool
        let message: String
        let requestId: String
        let helperInfo: String
    }

    // /ws/help WebSocket with JSON-based protocol
    wsRouter.ws("/ws/help") { request, context in
        .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("ws help connected", metadata: ["connectionId": .string(connectionId)])
        await helpState.connectionOpened()
        await connectionRegistry.register(connectionId: connectionId, outbound: outbound)
        
        // Send JSON welcome
        let welcomeStatus = await helpState.snapshot()
        let welcome = HelpOutboundEnvelope(type: "welcome", data: welcomeStatus)
        if let wdata = try? JSONEncoder().encode(welcome), let wstr = String(data: wdata, encoding: .utf8) { 
            try? await outbound.write(.text(wstr)) 
        }
        do {
            for try await message in inbound.messages(maxSize: 1<<20) {
                guard case .text(let string) = message else { continue }
                
                // More flexible JSON parsing - just try to extract type and data manually
                print("🔍 DEBUG: Received raw message: \(string)")
                
                guard let data = string.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let messageType = json["type"] as? String else {
                    let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "invalid_json"))
                    if let ed = try? JSONEncoder().encode(err), let es = String(data: ed, encoding: .utf8) { 
                        try await outbound.write(.text(es)) 
                    }
                    continue
                }
                
                let messageData = json["data"] as? [String: Any]
                print("🔍 DEBUG: Parsed message type: \(messageType)")
                print("🔍 DEBUG: Parsed message data keys: \(messageData?.keys.joined(separator: ", ") ?? "none")")
                
                switch messageType {
                case "ping":
                    let pong = HelpOutboundEnvelope(type: "pong", data: AckPayload(ok: true))
                    if let d = try? JSONEncoder().encode(pong), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "status":
                    let snap = await helpState.snapshot()
                    let payload = HelpOutboundEnvelope(type: "status", data: snap)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "user_joined":
                    // iOS compatibility: Handle user_joined messages (just acknowledge)
                    context.logger.info("iOS user joined")
                    let ack = HelpOutboundEnvelope(type: "user_joined_ack", data: AckPayload(ok: true))
                    if let d = try? JSONEncoder().encode(ack), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "help_request":
                    // iOS compatibility: Handle legacy help_request format
                    guard let data = messageData else {
                        let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "missing_request_data"))
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                        continue
                    }
                    
                    // Debug: Log the entire incoming request
                    print("🔍 DEBUG: Processing help_request from connection \(connectionId)")
                    print("🔍 DEBUG: Raw JSON: \(string)")
                    
                    // Use the already parsed messageData
                    let requestData = data
                    
                    // Extract basic info
                    let from = data["from"] as? String ?? "unknown_user"
                    let message = (data["message"] as? String) ?? "needs help"
                    let requesterInfo = "\(from): \(message)"
                    
                    // Parse location data
                    var locationData: LocationData?
                    if let locationDict = requestData["location"] as? [String: Any],
                       let lat = locationDict["latitude"] as? Double,
                       let lon = locationDict["longitude"] as? Double {
                        locationData = LocationData(
                            latitude: lat,
                            longitude: lon,
                            accuracy: locationDict["accuracy"] as? Double,
                            timestamp: locationDict["timestamp"] as? String
                        )
                    }
                    
                    // Parse route data
                    var routeData: RouteData?
                    if let routeDict = requestData["route"] as? [String: Any] {
                        let isNavigating = routeDict["isNavigating"] as? Bool ?? false
                        
                        var waypoints: [RouteWaypoint]?
                        if let waypointsArray = routeDict["waypoints"] as? [[String: Any]] {
                            waypoints = waypointsArray.compactMap { waypointDict in
                                guard let stepIndex = waypointDict["stepIndex"] as? Int,
                                      let lat = waypointDict["latitude"] as? Double,
                                      let lon = waypointDict["longitude"] as? Double,
                                      let instructions = waypointDict["instructions"] as? String,
                                      let distance = waypointDict["distance"] as? Double,
                                      let isCurrentStep = waypointDict["isCurrentStep"] as? Bool else {
                                    return nil
                                }
                                return RouteWaypoint(
                                    stepIndex: stepIndex,
                                    latitude: lat,
                                    longitude: lon,
                                    instructions: instructions,
                                    distance: distance,
                                    isCurrentStep: isCurrentStep
                                )
                            }
                        }
                        
                        var destinationData: DestinationData?
                        if let destDict = routeDict["destination"] as? [String: Any],
                           let name = destDict["name"] as? String,
                           let lat = destDict["latitude"] as? Double,
                           let lon = destDict["longitude"] as? Double,
                           let address = destDict["address"] as? String {
                            destinationData = DestinationData(
                                name: name,
                                latitude: lat,
                                longitude: lon,
                                address: address
                            )
                        }
                        
                        routeData = RouteData(
                            isNavigating: isNavigating,
                            currentStepIndex: routeDict["currentStepIndex"] as? Int,
                            totalSteps: routeDict["totalSteps"] as? Int,
                            remainingDistance: routeDict["remainingDistance"] as? Double,
                            estimatedTimeRemaining: routeDict["estimatedTimeRemaining"] as? Double,
                            waypoints: waypoints,
                            destination: destinationData
                        )
                    }
                    
                    // Parse device info
                    var deviceInfo: DeviceInfo?
                    if let deviceDict = requestData["deviceInfo"] as? [String: Any],
                       let model = deviceDict["model"] as? String,
                       let systemVersion = deviceDict["systemVersion"] as? String,
                       let appVersion = deviceDict["appVersion"] as? String {
                        deviceInfo = DeviceInfo(
                            model: model,
                            systemVersion: systemVersion,
                            appVersion: appVersion
                        )
                    }
                    
                    // Submit enhanced help request
                    let response = await helpState.submitHelpRequest(
                        info: requesterInfo,
                        fromConnectionId: connectionId,
                        location: locationData,
                        route: routeData,
                        deviceInfo: deviceInfo,
                        message: message
                    )
                    
                    print("🔍 DEBUG: Help request submitted - Response: \(response)")
                    print("🔍 DEBUG: Current pending requests after submission: \(await helpState.snapshot().pending_requests)")
                    
                    // 🆕 BROADCAST STATUS UPDATE TO ALL CLIENTS
                    await connectionRegistry.broadcastStatusUpdate(helpState)
                    
                    // Send both new and legacy response formats for compatibility
                    let newPayload = HelpOutboundEnvelope(type: "help_submitted", data: response)
                    if let d = try? JSONEncoder().encode(newPayload), let s = String(data: d, encoding: .utf8) { 
                        try await outbound.write(.text(s))
                        print("🔍 DEBUG: Sent help_submitted response to connection \(connectionId)")
                    }
                    
                    // Also send legacy format that iOS might expect
                    let legacyResponse = ["status": "submitted", "requestId": response.requestId ?? "", "message": response.message]
                    let legacyPayload = HelpOutboundEnvelope(type: "help_request_response", data: legacyResponse)
                    if let d = try? JSONEncoder().encode(legacyPayload), let s = String(data: d, encoding: .utf8) { 
                        try await outbound.write(.text(s))
                        print("🔍 DEBUG: Sent help_request_response to connection \(connectionId)")
                    }
                case "accept_help":
                    // Simplified: Accept any pending help request without requiring specific ID
                    guard let data = messageData, let helperInfo = data["helperInfo"] as? String else {
                        let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "missing_helper_info"))
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                        continue
                    }
                    
                    print("🔍 DEBUG: Processing accept_help from helper: \(helperInfo)")
                    print("🔍 DEBUG: Current pending requests before acceptance: \(await helpState.snapshot().pending_requests)")
                    
                    let response = await helpState.acceptAnyHelpRequest(helperInfo: helperInfo)
                    let payload = HelpOutboundEnvelope(type: "help_accepted", data: response)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { 
                        try await outbound.write(.text(s)) 
                        print("🔍 DEBUG: Sent help_accepted response to helper connection \(connectionId)")
                    }
                    
                    print("🔍 DEBUG: Help acceptance result: success=\(response.success), originalRequesterConnectionId=\(response.originalRequesterConnectionId ?? "nil")")
                    
                    // 🆕 BROADCAST STATUS UPDATE TO ALL CLIENTS
                    await connectionRegistry.broadcastStatusUpdate(helpState)
                    
                    // NEW: Notify the original requester if the acceptance was successful
                    if response.success, let originalConnectionId = response.originalRequesterConnectionId {
                        let notificationData = HelpAcceptedNotification(
                            success: true,
                            message: "Your help request has been accepted!",
                            requestId: response.requestId ?? "",
                            helperInfo: response.helperInfo ?? ""
                        )
                        let notification = HelpOutboundEnvelope(type: "help_request_accepted", data: notificationData)
                        if let notifData = try? JSONEncoder().encode(notification), 
                           let notifString = String(data: notifData, encoding: .utf8) {
                            await connectionRegistry.sendMessage(to: originalConnectionId, message: notifString)
                            print("🔍 DEBUG: Sent help_request_accepted notification to original requester connection \(originalConnectionId)")
                        }
                    }
                    
                    print("🔍 DEBUG: Current pending requests after acceptance: \(await helpState.snapshot().pending_requests)")
                case "list_requests":
                    let requests = await helpState.getPendingRequests()
                    let payload = HelpOutboundEnvelope(type: "pending_requests", data: requests)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "subscribe_locations":
                    // Helper subscribes to live location updates
                    await connectionRegistry.subscribeToLocationUpdates(connectionId: connectionId)
                    let ack = HelpOutboundEnvelope(type: "location_subscription_ack", data: AckPayload(ok: true))
                    if let d = try? JSONEncoder().encode(ack), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                    print("📍 Helper \(connectionId) subscribed to location updates")
                case "unsubscribe_locations":
                    // Helper unsubscribes from live location updates
                    await connectionRegistry.unsubscribeFromLocationUpdates(connectionId: connectionId)
                    let ack = HelpOutboundEnvelope(type: "location_unsubscription_ack", data: AckPayload(ok: true))
                    if let d = try? JSONEncoder().encode(ack), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                    print("📍 Helper \(connectionId) unsubscribed from location updates")
                case "clear_requests":
                    let response = await helpState.clearAllRequests()
                    let payload = HelpOutboundEnvelope(type: "requests_cleared", data: response)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "location_update":
                    // Handle live location updates from iOS clients
                    let rawJson = string.data(using: .utf8)!
                    guard let fullRequest = try? JSONSerialization.jsonObject(with: rawJson) as? [String: Any],
                          let locationData = fullRequest["data"] as? [String: Any],
                          let userId = locationData["userId"] as? String,
                          let latitude = locationData["latitude"] as? Double,
                          let longitude = locationData["longitude"] as? Double,
                          let timestamp = locationData["timestamp"] as? String else {
                        let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "invalid_location_data"))
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                        continue
                    }
                    
                    // Create location update with optional fields
                    let locationUpdate = LocationUpdate(
                        userId: userId,
                        latitude: latitude,
                        longitude: longitude,
                        accuracy: locationData["accuracy"] as? Double,
                        timestamp: timestamp,
                        speed: locationData["speed"] as? Double,
                        heading: locationData["heading"] as? Double
                    )
                    
                    // Store the location update
                    let response = await helpState.updateUserLocation(locationUpdate)
                    
                    // Send acknowledgment back to the client
                    let ack = HelpOutboundEnvelope(type: "location_update_ack", data: response)
                    if let d = try? JSONEncoder().encode(ack), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                    
                    // 📍 REAL-TIME BROADCASTING: Send live location to all subscribed helpers
                    await connectionRegistry.broadcastLocationUpdate(locationUpdate)
                default:
                    let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "unknown_type"))
                    if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                }
            }
        } catch {
            context.logger.error("ws help error", metadata: ["error": .string("\(error)")])
        }
        await helpState.connectionClosed()
        await connectionRegistry.unregister(connectionId: connectionId)
        context.logger.info("ws help disconnected", metadata: ["connectionId": .string(connectionId)])
    }

    // Application with HTTP1 + WebSocket upgrade channel
    return Application(
        router: httpRouter,
        server: .http1WebSocketUpgrade(webSocketRouter: wsRouter),
        configuration: .init(address: .hostname("0.0.0.0", port: port))
    )
}
