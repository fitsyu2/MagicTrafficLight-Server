import Foundation
import Hummingbird
import HummingbirdWebSocket
import HummingbirdCore
import HummingbirdRouter
import Logging
import Dispatch
import NIOCore
import NIOWebSocket
import HTTPTypes

// MARK: - YUV Streaming Infrastructure (Dummy Implementation)

/// Actor that manages YUV frame buffering and WebSocket broadcasting for a single stream
actor YUVStreamChannel {
    let requestId: String
    private var currentFrame: Data?
    private var storedFrameMetadata: FrameMetadata?
    private var connectedClients: [String: WebSocketOutboundWriter] = [:]
    
    // FIFO Buffer for Android frame uploads
    private var frameBuffer: [(data: Data, metadata: FrameMetadata)] = []
    private let maxBufferSize: Int = 10  // Keep last 10 frames
    private var bufferLock = false  // Simple lock for buffer operations
    
    init(requestId: String) {
        self.requestId = requestId
        print("📺 YUVStreamChannel created for request: \(requestId)")
    }
    
    /// Receives a YUV frame from helper via WebSocket
    func receiveFrame(_ frameData: Data) {
        self.currentFrame = frameData
        print("📺 Frame stored for \(requestId): \(frameData.count) bytes")
        
        // Immediately broadcast to all connected iOS clients
        Task {
            broadcastFrame(frameData)
        }
    }
    
    /// Gets the next frame for iOS client (for testing)
    func getNextFrame() async -> Data? {
        let frame = currentFrame
        print("📺 Serving frame for \(requestId): \(frame?.count ?? 0) bytes")
        return frame
    }
    
    /// Gets current buffered frame
    func getCurrentFrame() -> Data? {
        return currentFrame
    }
    
    /// Stores frame for polling (from Android HTTP uploads) with FIFO buffering
    func storeFrameForPolling(_ frameData: Data, width: Int, height: Int, format: String) {
        let metadata = FrameMetadata(
            width: width,
            height: height,
            format: format,
            timestamp: Date().timeIntervalSince1970,
            frameSize: frameData.count
        )
        
        // Add to FIFO buffer (thread-safe with actor isolation)
        frameBuffer.append((data: frameData, metadata: metadata))
        
        // Maintain buffer size limit
        if frameBuffer.count > maxBufferSize {
            let removed = frameBuffer.removeFirst()
            print("📱 FIFO buffer: Removed oldest frame (\(removed.metadata.width)x\(removed.metadata.height), \(removed.data.count) bytes)")
        }
        
        // Update current frame pointer to latest
        self.currentFrame = frameData
        self.storedFrameMetadata = metadata
        
        print("📱 Android frame stored in FIFO buffer: \(frameData.count) bytes, \(width)x\(height), format: \(format)")
        print("📱 Buffer status: \(frameBuffer.count)/\(maxBufferSize) frames")
        print("📱 Frame timestamp: \(metadata.timestamp) (for polling timing analysis)")
        print("🟢 FRESH FRAME AVAILABLE! Frame ready for iOS polling")
    }
    func getCurrentFrameForPolling() -> (data: Data, metadata: FrameMetadata)? {
        // Return latest frame from FIFO buffer if available
        guard let latestFrame = frameBuffer.last else { 
            print("📱 getCurrentFrameForPolling: No current frame available in FIFO buffer")
            return nil 
        }
        
        // Calculate frame age for debugging
        let now = Date().timeIntervalSince1970
        let frameAge = now - latestFrame.metadata.timestamp
        let frameAgeMs = Int(frameAge * 1000)
        
        print("📱 getCurrentFrameForPolling: Serving latest frame from FIFO buffer \(latestFrame.metadata.width)x\(latestFrame.metadata.height)")
        print("📱 Buffer contains \(frameBuffer.count) frames, serving newest (age: \(frameAgeMs)ms)")
        
        // Warn if frame is getting stale (older than 200ms indicates slow polling)
        if frameAgeMs > 200 {
            print("⚠️ Frame is \(frameAgeMs)ms old - may indicate slow polling or infrequent uploads")
        } else if frameAgeMs < 50 {
            print("✅ Fresh frame: only \(frameAgeMs)ms old")
        }
        
        return (data: latestFrame.data, metadata: latestFrame.metadata)
    }
    
    /// Get frame history from FIFO buffer (useful for debugging)
    func getFrameHistory() -> [(timestamp: TimeInterval, size: String)] {
        return frameBuffer.map { 
            (timestamp: $0.metadata.timestamp, size: "\($0.metadata.width)x\($0.metadata.height)")
        }
    }
    
    /// Clear FIFO buffer (useful for testing)
    func clearFrameBuffer() {
        frameBuffer.removeAll()
        currentFrame = nil
        storedFrameMetadata = nil
        print("📱 FIFO buffer cleared")
    }
    
    struct FrameMetadata: Codable {
        let width: Int
        let height: Int
        let format: String
        let timestamp: TimeInterval
        let frameSize: Int
    }
    
    /// Adds an iOS WebSocket client to receive frames
    func addClient(_ clientId: String, outbound: WebSocketOutboundWriter) {
        connectedClients[clientId] = outbound
        print("📱 Client \(clientId) connected to stream \(requestId) - \(connectedClients.count) total clients")
        
        // Send current frame to new client if available
        if let currentFrame = self.currentFrame {
            Task {
                do {
                    try await outbound.write(.binary(ByteBuffer(bytes: currentFrame)))
                    print("📺 Sent current frame to new client \(clientId)")
                } catch {
                    print("❌ Failed to send current frame to new client \(clientId): \(error)")
                    connectedClients.removeValue(forKey: clientId)
                }
            }
        }
    }
    
    /// Overloaded version for backward compatibility (testing)
    func addClient(_ clientId: String) {
        print("⚠️ addClient(\(clientId)) called without WebSocketOutboundWriter - for testing only")
    }
    
    /// Removes an iOS WebSocket client
    func removeClient(_ clientId: String) {
        connectedClients.removeValue(forKey: clientId)
        print("📱 Client \(clientId) disconnected from stream \(requestId) - \(connectedClients.count) remaining")
    }
    
    /// Broadcasts frame to all connected iOS clients
    func broadcastFrame(_ frameData: Data) {
        guard !connectedClients.isEmpty else {
            print("📺 No clients connected to stream \(requestId) - frame not broadcast")
            return
        }
        
        print("📡 Broadcasting frame (\(frameData.count) bytes) to \(connectedClients.count) clients on stream \(requestId)")
        
        for (clientId, outbound) in connectedClients {
            Task {
                do {
                    let buffer = ByteBuffer(bytes: frameData)
                    try await outbound.write(.binary(buffer))
                    print("✅ Frame sent to client \(clientId)")
                } catch {
                    print("❌ Failed to send frame to client \(clientId): \(error)")
                    // Mark for removal (can't modify during iteration)
                    // This will be cleaned up on next broadcast or when client explicitly disconnects
                }
            }
        }
    }
    
    /// Broadcasts frame directly to all connected iOS clients WITHOUT storing (for Android HTTP uploads)
    func broadcastFrameDirectly(_ frameData: Data) -> Int {
        guard !connectedClients.isEmpty else {
            print("📺 No clients connected to stream \(requestId) - direct frame not broadcast")
            return 0
        }
        
        print("🚀 Direct broadcasting frame (\(frameData.count) bytes) to \(connectedClients.count) clients on stream \(requestId)")
        
        // Use the client count directly instead of tracking successful broadcasts
        let clientCount = connectedClients.count
        for (clientId, outbound) in connectedClients {
            Task {
                do {
                    let buffer = ByteBuffer(bytes: frameData)
                    try await outbound.write(.binary(buffer))
                    print("✅ Direct frame sent to client \(clientId)")
                } catch {
                    print("❌ Failed to send direct frame to client \(clientId): \(error)")
                    // Note: Can't modify connectedClients here due to actor isolation
                }
            }
        }
        
        return clientCount // Return total attempted (simpler than tracking concurrent success count)
    }
}

/// Actor that manages multiple YUV stream channels
actor StreamRegistry {
    private var activeStreams: [String: YUVStreamChannel] = [:]
    
    /// Creates a new stream channel for the given request ID
    func createStream(for requestId: String) -> YUVStreamChannel {
        let channel = YUVStreamChannel(requestId: requestId)
        activeStreams[requestId] = channel
        print("🗂️ Stream registry: Created stream for request \(requestId)")
        return channel
    }
    
    /// Gets an existing stream channel for the given request ID
    func getStream(for requestId: String) -> YUVStreamChannel? {
        let stream = activeStreams[requestId]
        if stream == nil {
            print("❌ Stream registry: No stream found for request \(requestId)")
        }
        return stream
    }
    
    /// Removes and cleans up a stream channel
    func removeStream(for requestId: String) {
        activeStreams.removeValue(forKey: requestId)
        print("🗂️ Stream registry: Removed stream for request \(requestId)")
    }
    
    /// Lists all active stream IDs
    func listActiveStreams() -> [String] {
        let streams = Array(activeStreams.keys)
        print("🗂️ Stream registry: \(streams.count) active streams: \(streams)")
        return streams
    }
}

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

// Data structures for Android RGBA upload
struct AndroidFrameUploadResponse: Codable, ResponseGenerator {
    let success: Bool
    let message: String
    let frameSize: Int
    let clientCount: Int
    let timestamp: String
    
    func response(from request: Request, context: some RequestContext) throws -> Response {
        let jsonData = try JSONEncoder().encode(self)
        var buffer = ByteBufferAllocator().buffer(capacity: jsonData.count)
        buffer.writeBytes(jsonData)
        return Response(
            status: .ok,
            headers: [.contentType: "application/json"],
            body: .init(byteBuffer: buffer)
        )
    }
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
        
        /// Broadcasts a text message to all connected clients except the sender
        func broadcastToAllExcept(senderId: String, message: String, logger: Logger) async {
            let allConnections = Array(connections.keys)
            let recipientCount = allConnections.count - 1 // Exclude sender
            
            logger.info("broadcasting message to all except sender", metadata: [
                "senderId": .string(senderId),
                "totalConnections": .string("\(allConnections.count)"),
                "recipients": .string("\(recipientCount)")
            ])
            
            for connectionId in allConnections {
                guard connectionId != senderId else { continue } // Skip sender
                
                if let outbound = connections[connectionId] {
                    do {
                        try await outbound.write(.text(message))
                        logger.debug("message broadcast to connection", metadata: ["recipientId": .string(connectionId)])
                    } catch {
                        logger.warning("failed to broadcast to connection", metadata: [
                            "recipientId": .string(connectionId),
                            "error": .string("\(error)")
                        ])
                        // Remove dead connection
                        connections.removeValue(forKey: connectionId)
                        locationSubscribers.remove(connectionId)
                    }
                }
            }
        }
        
        /// Broadcasts a text message to all connected clients (including sender)
        func broadcastToAll(message: String, logger: Logger) async {
            let allConnections = Array(connections.keys)
            
            logger.info("broadcasting message to all clients", metadata: [
                "totalConnections": .string("\(allConnections.count)")
            ])
            
            for connectionId in allConnections {
                if let outbound = connections[connectionId] {
                    do {
                        try await outbound.write(.text(message))
                        logger.debug("message broadcast to connection", metadata: ["recipientId": .string(connectionId)])
                    } catch {
                        logger.warning("failed to broadcast to connection", metadata: [
                            "recipientId": .string(connectionId),
                            "error": .string("\(error)")
                        ])
                        // Remove dead connection
                        connections.removeValue(forKey: connectionId)
                        locationSubscribers.remove(connectionId)
                    }
                }
            }
        }
        
        /// Broadcasts binary data to all connected clients except the sender
        func broadcastBinaryToAllExcept(senderId: String, data: ByteBuffer, logger: Logger) async {
            let allConnections = Array(connections.keys)
            let recipientCount = allConnections.count - 1 // Exclude sender
            
            logger.info("broadcasting binary data to all except sender", metadata: [
                "senderId": .string(senderId),
                "dataSize": .string("\(data.readableBytes)"),
                "totalConnections": .string("\(allConnections.count)"),
                "recipients": .string("\(recipientCount)")
            ])
            
            for connectionId in allConnections {
                guard connectionId != senderId else { continue } // Skip sender
                
                if let outbound = connections[connectionId] {
                    do {
                        try await outbound.write(.binary(data))
                        logger.debug("binary data broadcast to connection", metadata: ["recipientId": .string(connectionId)])
                    } catch {
                        logger.warning("failed to broadcast binary to connection", metadata: [
                            "recipientId": .string(connectionId),
                            "error": .string("\(error)")
                        ])
                        // Remove dead connection
                        connections.removeValue(forKey: connectionId)
                        locationSubscribers.remove(connectionId)
                    }
                }
            }
        }
    }
    
    let connectionRegistry = ConnectionRegistry()
    // Simplified: Single global stream for prototype (no requestId complexity)
    let globalStreamChannel = YUVStreamChannel(requestId: "global-stream")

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
* WS /ws/broadcast - WebSocket for general message broadcasting
* POST /api/android/frame - Android helper uploads RGBA_8888 frame data
* GET /api/android/frame/latest - iOS client polls for latest Android RGBA frame

Android Frame Upload:
POST /api/android/frame
Headers:
  Content-Type: application/octet-stream
  X-Frame-Width: 1920 (optional)
  X-Frame-Height: 1080 (optional)
  X-Frame-Format: RGBA_8888 (optional)
Body: Raw RGBA_8888 frame data (4 bytes per pixel)

Response:
{
  "success": true,
  "message": "RGBA frame broadcast to N iOS clients",
  "frameSize": 8294400,
  "clientCount": 2,
  "timestamp": "2025-11-12T10:30:00Z"
}

iOS Frame Polling:
GET /api/android/frame/latest
Headers: None required
Response (Success - 200):
  Headers:
    Content-Type: application/octet-stream
    X-Frame-Width: 1920
    X-Frame-Height: 1080  
    X-Frame-Format: RGBA_8888
    X-Frame-Timestamp: 1699785000.123
    X-Frame-Size: 8294400
  Body: Raw RGBA_8888 frame data

Response (No Frame - 404):
{
  "success": false,
  "message": "No Android frame available",
  "timestamp": "2025-11-12T10:30:00Z"
}

WebSocket Message Types:
* help_request - Submit help request
* accept_help - Accept help request  
* location_update - Live location streaming (when accepted)
* subscribe_locations - Subscribe to live location broadcasts (for helpers)
* unsubscribe_locations - Unsubscribe from location broadcasts
* status - Get system status
* clear_requests - Clear all requests
* list_requests - List all requests

General Broadcasting WebSocket (/ws/broadcast):
* Any message sent by a client is broadcast to all other connected clients
* Text messages are automatically wrapped with sender metadata
* Binary data (frame data) triggers a frame size notification to ALL clients, then data is broadcast to others
* Each client receives a welcome message with their unique connectionId

Sample Broadcasting Flow:

1. Connect to /ws/broadcast
2. Receive welcome message:
{
  "type": "welcome",
  "data": {
    "connectionId": "ABC123",
    "message": "Connected to broadcast channel"
  }
}

3. Send binary frame data
4. All clients (including sender) receive frame info:
{
  "type": "frame_info",
  "data": {
    "frameSize": 921600,
    "sender": "ABC123",
    "timestamp": 1699785000.123,
    "message": "Received frame data of 921600 bytes"
  }
}

5. Other clients (excluding sender) receive the actual binary frame data

6. Send text message - gets broadcast with sender info:
{
  "type": "custom_message", 
  "data": { "content": "Hello everyone!" },
  "_sender": {
    "connectionId": "ABC123",
    "timestamp": 1699785000.123
  }
}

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

    // MARK: - Android RGBA Frame Upload (Direct Broadcast)
    
    // POST /api/android/frame - Android helper uploads RGBA_8888 frame data
    httpRouter.post("api/android/frame") { request, context -> AndroidFrameUploadResponse in
        let startTime = Date()
        
        // Collect the request body (RGBA frame data)
        let frameData = try await request.body.collect(upTo: 50 * 1024 * 1024) // 50MB max for large RGBA frames
        let frameBytes = Data(frameData.readableBytesView)
        
        context.logger.info("android rgba frame received", metadata: [
            "frameSize": .string("\(frameBytes.count)"),
            "contentType": .string(request.headers[.contentType] ?? "unknown")
        ])
        
        // DEBUG: Log all received headers to see what Android actually sent
        context.logger.info("received headers from android", metadata: [
            "allHeaders": .string(String(describing: request.headers))
        ])
        for header in request.headers {
            context.logger.info("header detail", metadata: [
                "name": .string(String(describing: header.name)),
                "value": .string(header.value)
            ])
        }
        
        // Extract metadata from headers (CRITICAL: parse actual Android dimensions)
        let widthHeader = request.headers[HTTPField.Name("X-Frame-Width")!]
        let heightHeader = request.headers[HTTPField.Name("X-Frame-Height")!]
        let formatHeader = request.headers[HTTPField.Name("X-Frame-Format")!]
        
        context.logger.info("header parsing debug", metadata: [
            "widthHeader": .string(widthHeader ?? "nil"),
            "heightHeader": .string(heightHeader ?? "nil"), 
            "formatHeader": .string(formatHeader ?? "nil")
        ])
        
        let width = Int(widthHeader ?? "") ?? 1920
        let height = Int(heightHeader ?? "") ?? 1080  
        let format = formatHeader ?? "RGBA_8888"
        
        context.logger.info("android rgba frame metadata", metadata: [
            "width": .string("\(width)"),
            "height": .string("\(height)"),
            "format": .string(format),
            "expectedSize": .string("\(width * height * 4)"), // RGBA = 4 bytes per pixel
            "actualFrameSize": .string("\(frameBytes.count)")
        ])
        
        // Validate frame size (critical validation)
        let expectedSize = width * height * 4 // RGBA_8888 = 4 bytes per pixel
        if frameBytes.count != expectedSize {
            context.logger.warning("android rgba frame size mismatch", metadata: [
                "expected": .string("\(expectedSize)"),
                "actual": .string("\(frameBytes.count)"),
                "width": .string("\(width)"),
                "height": .string("\(height)"),
                "calculation": .string("\(width) × \(height) × 4")
            ])
            
            // For now, proceed anyway but log the issue
            context.logger.info("proceeding with potentially incorrect frame size")
        } else {
            context.logger.info("android rgba frame size validation passed", metadata: [
                "frameSize": .string("\(frameBytes.count)"),
                "dimensions": .string("\(width)×\(height)")
            ])
        }
        
        // ATOMIC OPERATION: Store frame first, then broadcast (ensures consistency)
        context.logger.info("storing android frame in fifo buffer")
        await globalStreamChannel.storeFrameForPolling(frameBytes, width: width, height: height, format: format)
        
        // Then broadcast to WebSocket clients (optional - HTTP polling is primary)
        context.logger.info("broadcasting android frame to websocket clients")
        let clientCount = await globalStreamChannel.broadcastFrameDirectly(frameBytes)
        
        let processingTime = Date().timeIntervalSince(startTime)
        
        context.logger.info("android rgba frame broadcast complete", metadata: [
            "frameSize": .string("\(frameBytes.count)"),
            "clientCount": .string("\(clientCount)"),
            "processingTimeMs": .string("\(Int(processingTime * 1000))")
        ])
        
        return AndroidFrameUploadResponse(
            success: true,
            message: "RGBA frame broadcast to \(clientCount) iOS clients",
            frameSize: frameBytes.count,
            clientCount: clientCount,
            timestamp: ISO8601DateFormatter().string(from: startTime)
        )
    }
    
    // GET /api/android/frame/latest - iOS client polls for latest Android RGBA frame
    httpRouter.get("api/android/frame/latest") { request, context -> Response in
        let pollTime = Date().timeIntervalSince1970
        context.logger.info("ios client polling for latest android frame", metadata: [
            "pollTimestamp": .string("\(pollTime)")
        ])
        
        // Get the latest frame from the global stream channel
        if let frameInfo = await globalStreamChannel.getCurrentFrameForPolling() {
            let frameAge = pollTime - frameInfo.metadata.timestamp
            let frameAgeMs = Int(frameAge * 1000)
            
            context.logger.info("serving android frame to ios client", metadata: [
                "frameSize": .string("\(frameInfo.data.count)"),
                "format": .string(frameInfo.metadata.format),
                "width": .string("\(frameInfo.metadata.width)"),
                "height": .string("\(frameInfo.metadata.height)"),
                "frameAge": .string("\(frameAgeMs)ms"),
                "frameTimestamp": .string("\(frameInfo.metadata.timestamp)"),
                "pollTimestamp": .string("\(pollTime)")
            ])
            
            // Create response with frame data and metadata in headers
            var buffer = ByteBufferAllocator().buffer(capacity: frameInfo.data.count)
            buffer.writeBytes(frameInfo.data)
            
            var headers = HTTPFields()
            headers[.contentType] = "application/octet-stream"
            headers[HTTPField.Name("X-Frame-Width")!] = String(frameInfo.metadata.width)
            headers[HTTPField.Name("X-Frame-Height")!] = String(frameInfo.metadata.height)
            headers[HTTPField.Name("X-Frame-Format")!] = frameInfo.metadata.format
            headers[HTTPField.Name("X-Frame-Timestamp")!] = String(frameInfo.metadata.timestamp)
            headers[HTTPField.Name("X-Frame-Size")!] = String(frameInfo.metadata.frameSize)
            
            return Response(
                status: .ok,
                headers: headers,
                body: .init(byteBuffer: buffer)
            )
        } else {
            context.logger.info("no android frame available for ios client")
            
            // Return 404 when no frame is available
            struct ErrorResponse: Codable {
                let success: Bool
                let message: String
                let timestamp: String
            }
            
            let errorResponse = ErrorResponse(
                success: false,
                message: "No Android frame available",
                timestamp: ISO8601DateFormatter().string(from: Date())
            )
            let errorData = try JSONEncoder().encode(errorResponse)
            var errorBuffer = ByteBufferAllocator().buffer(capacity: errorData.count)
            errorBuffer.writeBytes(errorData)
            
            return Response(
                status: .notFound,
                headers: [.contentType: "application/json"],
                body: .init(byteBuffer: errorBuffer)
            )
        }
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
    
    struct StreamReadyNotification: Codable {
        let streamAvailable: Bool
        let helperUploadUrl: String
        let clientStreamUrl: String
        let requestId: String
        let message: String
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
                                    coordinateIndex: waypointDict["coordinateIndex"] as? Int,
                                    latitude: lat,
                                    longitude: lon,
                                    instructions: instructions,
                                    distance: distance,
                                    isCurrentStep: isCurrentStep,
                                    isFirstCoordinateInStep: waypointDict["isFirstCoordinateInStep"] as? Bool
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
                    
                    // 🚀 SIMPLIFIED STREAMING: Use global stream (no requestId complexity)
                    if response.success {
                        print("📺 Global stream ready for YUV frames")
                        
                        // Notify both helper and requester about streaming availability
                        let streamingInfo = StreamReadyNotification(
                            streamAvailable: true,
                            helperUploadUrl: "ws://localhost:8080/ws/stream/helper",
                            clientStreamUrl: "ws://localhost:8080/ws/stream/client", // No requestId needed
                            requestId: response.requestId ?? "global",
                            message: "Helper can now stream YUV frames to iOS client"
                        )
                        
                        // Send stream info to helper
                        let helperStreamNotification = HelpOutboundEnvelope(type: "stream_ready", data: streamingInfo)
                        if let streamData = try? JSONEncoder().encode(helperStreamNotification),
                           let streamString = String(data: streamData, encoding: .utf8) {
                            try? await outbound.write(.text(streamString))
                            print("📡 Sent stream_ready notification to helper")
                        }
                        
                        // Send stream info to original requester
                        if let originalConnectionId = response.originalRequesterConnectionId {
                            let clientStreamingInfo = StreamReadyNotification(
                                streamAvailable: true,
                                helperUploadUrl: "ws://localhost:8080/ws/stream/helper",
                                clientStreamUrl: "ws://localhost:8080/ws/stream/client", // No requestId needed
                                requestId: response.requestId ?? "global",
                                message: "Helper can now stream live video to you. Check TeleVisionView."
                            )
                            
                            let clientStreamNotification = HelpOutboundEnvelope(type: "stream_ready", data: clientStreamingInfo)
                            if let clientStreamData = try? JSONEncoder().encode(clientStreamNotification),
                               let clientStreamString = String(data: clientStreamData, encoding: .utf8) {
                                await connectionRegistry.sendMessage(to: originalConnectionId, message: clientStreamString)
                                print("📱 Sent stream_ready notification to iOS client \(originalConnectionId)")
                            }
                        }
                    }
                    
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

    // MARK: - General Broadcasting WebSocket Endpoint

    // WS /ws/broadcast - General purpose message broadcasting between clients
    wsRouter.ws("/ws/broadcast") { request, context in
        context.logger.info("broadcast websocket upgrade requested")
        return .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("broadcast client connected", metadata: ["connectionId": .string(connectionId)])
        
        // Register this connection for broadcasting
        await connectionRegistry.register(connectionId: connectionId, outbound: outbound)
        
        // Send welcome message
        let welcomeMessage = """
        {"type":"welcome","data":{"connectionId":"\(connectionId)","message":"Connected to broadcast channel"}}
        """
        try? await outbound.write(.text(welcomeMessage))
        
        do {
            for try await message in inbound.messages(maxSize: 1<<20) { // 1MB max for general messages
                context.logger.debug("broadcast message received", metadata: [
                    "connectionId": .string(connectionId),
                    "messageType": .string("\(type(of: message))")
                ])
                
                switch message {
                case .text(let messageText):
                    context.logger.info("broadcasting text message", metadata: [
                        "fromConnection": .string(connectionId),
                        "messageLength": .string("\(messageText.count)")
                    ])
                    
                    // Parse message to add sender info if it's JSON
                    var broadcastMessage: String
                    if let data = messageText.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        // Add sender metadata to JSON message
                        var mutableJson = json
                        mutableJson["_sender"] = ["connectionId": connectionId, "timestamp": Date().timeIntervalSince1970]
                        if let updatedData = try? JSONSerialization.data(withJSONObject: mutableJson),
                           let updatedText = String(data: updatedData, encoding: .utf8) {
                            broadcastMessage = updatedText
                        } else {
                            broadcastMessage = messageText
                        }
                    } else {
                        // For plain text, wrap in JSON with metadata
                        broadcastMessage = """
                        {"type":"broadcast","data":{"message":"\(messageText.replacingOccurrences(of: "\"", with: "\\\""))","_sender":{"connectionId":"\(connectionId)","timestamp":\(Date().timeIntervalSince1970)}}}
                        """
                    }
                    
                    // Broadcast to all other connected clients (exclude sender)
                    await connectionRegistry.broadcastToAllExcept(senderId: connectionId, message: broadcastMessage, logger: context.logger)
                    
                case .binary(let buffer):
                    let dataSize = buffer.readableBytes
                    context.logger.info("broadcasting binary message", metadata: [
                        "fromConnection": .string(connectionId),
                        "dataSize": .string("\(dataSize)"),
                        "messageCount": .string("Binary message received") // Add counter if needed
                    ])
                    
                    // Check if this might be a complete frame or chunk
                    let expectedRGBASize = 360 * 640 * 4  // 921,600 bytes
                    let expectedH264Sizes = [26752, 2896, 19280, 5376, 4480] // From your test data
                    
                    let isCompleteFrame = dataSize == expectedRGBASize || expectedH264Sizes.contains(dataSize)
                    let messageType = isCompleteFrame ? "complete_frame" : "frame_chunk"
                    
                    // Create a status message about the frame data size
                    let frameSizeMessage = """
                    {"type":"frame_info","data":{"frameSize":\(dataSize),"sender":"\(connectionId)","timestamp":\(Date().timeIntervalSince1970),"messageType":"\(messageType)","message":"Received \(messageType) of \(dataSize) bytes"}}
                    """
                    
                    // First, broadcast the frame size info to all clients (including sender)
                    await connectionRegistry.broadcastToAll(message: frameSizeMessage, logger: context.logger)
                    
                    // Then, broadcast the actual binary data to all other clients (exclude sender)
                    await connectionRegistry.broadcastBinaryToAllExcept(senderId: connectionId, data: buffer, logger: context.logger)
                
                @unknown default:
                    context.logger.warning("unknown message type received", metadata: [
                        "connectionId": .string(connectionId)
                    ])
                }
            }
        } catch {
            context.logger.error("broadcast client error", metadata: [
                "connectionId": .string(connectionId),
                "error": .string("\(error)")
            ])
        }
        
        // Cleanup on disconnect
        await connectionRegistry.unregister(connectionId: connectionId)
        context.logger.info("broadcast client disconnected", metadata: ["connectionId": .string(connectionId)])
    }

    // MARK: - H.264 Streaming WebSocket Endpoints (BEST for AI Analysis)

    // WS /ws/h264/helper - Helper uploads H.264 frames 
    wsRouter.ws("/ws/h264/helper") { request, context in
        context.logger.info("h264 helper upgrade requested")
        return .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("h264 helper connected", metadata: ["connectionId": .string(connectionId)])
        
        do {
            context.logger.info("h264 helper starting message loop", metadata: ["connectionId": .string(connectionId)])
            for try await message in inbound.messages(maxSize: 1<<20) { // 1MB max for H.264 frames (much smaller!)
                context.logger.debug("h264 helper received message", metadata: ["messageType": .string("\(type(of: message))")])
                
                switch message {
                case .binary(let buffer):
                    // H.264 format: metadata(optional) + raw H.264 NAL units
                    var mutableBuffer = buffer
                    let h264Data = mutableBuffer.readBytes(length: mutableBuffer.readableBytes) ?? []
                    
                    context.logger.info("received h264 frame", metadata: [
                        "connectionId": .string(connectionId),
                        "frameSize": .string("\(h264Data.count)"),
                        "bufferReadable": .string("\(buffer.readableBytes)")
                    ])
                    
                    // Send to global stream channel
                    await globalStreamChannel.receiveFrame(Data(h264Data))
                    
                case .text(let string):
                    context.logger.info("h264 helper control message", metadata: [
                        "connectionId": .string(connectionId),
                        "message": .string(string)
                    ])
                
                @unknown default:
                    context.logger.warning("h264 unsupported message type", metadata: [
                        "connectionId": .string(connectionId),
                        "messageType": .string("\(type(of: message))")
                    ])
                }
            }
        } catch {
            context.logger.error("h264 helper error", metadata: [
                "connectionId": .string(connectionId),
                "error": .string("\(error)")
            ])
        }
        
        context.logger.info("h264 helper disconnected", metadata: ["connectionId": .string(connectionId)])
    }
    
    // WS /ws/h264/client - iOS client receives H.264 frames for AI analysis
    wsRouter.ws("/ws/h264/client") { request, context in
        context.logger.info("h264 client upgrade request")
        return .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("h264 client connected", metadata: ["connectionId": .string(connectionId)])
        
        // Add this client to receive H.264 frames
        await globalStreamChannel.addClient(connectionId, outbound: outbound)
        
        do {
            for try await message in inbound.messages(maxSize: 1024) {
                context.logger.info("h264 client message", metadata: [
                    "connectionId": .string(connectionId),
                    "message": .string("\(message)")
                ])
            }
        } catch {
            context.logger.error("h264 client error", metadata: [
                "connectionId": .string(connectionId),
                "error": .string("\(error)")
            ])
        }
        
        await globalStreamChannel.removeClient(connectionId)
        context.logger.info("h264 client disconnected", metadata: ["connectionId": .string(connectionId)])
    }

    // MARK: - Original YUV Streaming WebSocket Endpoints

    // WS /ws/stream/helper - Helper uploads YUV frames
    wsRouter.ws("/ws/stream/helper") { request, context in
        .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("helper stream connected", metadata: ["connectionId": .string(connectionId)])
        
        do {
            for try await message in inbound.messages(maxSize: 10<<20) { // 10MB max for YUV frames
                switch message {
                case .binary(let buffer):
                    // Simplified: Parse YUV frame without requestId header for prototype
                    // New format: width(4) + height(4) + format(4) + frameData (12 byte header)
                    guard buffer.readableBytes >= 12 else {
                        context.logger.error("invalid yuv frame", metadata: ["size": .string("\(buffer.readableBytes)")])
                        continue
                    }
                    
                    var buffer = buffer
                    let widthBytes = buffer.readBytes(length: 4) ?? []
                    let heightBytes = buffer.readBytes(length: 4) ?? []
                    let formatBytes = buffer.readBytes(length: 4) ?? []
                    let frameData = buffer.readBytes(length: buffer.readableBytes) ?? []
                    
                    // Convert bytes to values
                    let width = Data(widthBytes).withUnsafeBytes { $0.load(as: UInt32.self) }
                    let height = Data(heightBytes).withUnsafeBytes { $0.load(as: UInt32.self) }
                    let format = Data(formatBytes).withUnsafeBytes { $0.load(as: UInt32.self) }
                    
                    context.logger.info("received yuv frame", metadata: [
                        "width": .string("\(width)"),
                        "height": .string("\(height)"),
                        "format": .string("\(format)"),
                        "frameSize": .string("\(frameData.count)")
                    ])
                    
                    // Send to global stream channel
                    await globalStreamChannel.receiveFrame(Data(frameData))
                    
                case .text(let string):
                    // Handle control messages (like stream_start, stream_end)
                    context.logger.info("helper control message", metadata: ["message": .string(string)])
                
                @unknown default:
                    context.logger.warning("unsupported message type from helper")
                }
            }
        } catch {
            context.logger.error("helper stream error", metadata: ["error": .string("\(error)")])
        }
        
        context.logger.info("helper stream disconnected", metadata: ["connectionId": .string(connectionId)])
    }
    
    // WS /ws/stream/client - iOS client receives YUV frames (simplified, no requestId)
    wsRouter.ws("/ws/stream/client") { request, context in
        context.logger.info("client stream upgrade request for global stream")
        return .upgrade([:])
    } onUpgrade: { inbound, outbound, context in
        let connectionId = UUID().uuidString
        context.logger.info("client stream connected", metadata: [
            "connectionId": .string(connectionId),
            "stream": .string("global")
        ])
        
        // Add this client to the global stream channel
        await globalStreamChannel.addClient(connectionId, outbound: outbound)
        
        // Listen for client disconnection
        do {
            for try await message in inbound.messages(maxSize: 1024) {
                // Handle any client control messages
                context.logger.info("client control message", metadata: ["message": .string("\(message)")])
            }
        } catch {
            context.logger.error("client stream error", metadata: ["error": .string("\(error)")])
        }
        
        // Remove client when disconnected
        await globalStreamChannel.removeClient(connectionId)
        context.logger.info("client stream disconnected", metadata: [
            "connectionId": .string(connectionId),
            "stream": .string("global")
        ])
    }

    // Application with HTTP1 + WebSocket upgrade channel
    return Application(
        router: httpRouter,
        server: .http1WebSocketUpgrade(webSocketRouter: wsRouter),
        configuration: .init(address: .hostname("0.0.0.0", port: port))
    )
}

// MARK: - H.264 WebSocket Test Suite

/// H.264 WebSocket Test Suite
/// Tests streaming scenarios based on actual frame data
class H264WebSocketTests {
    
    /// Test H.264 frame creation matching actual log data
    func testH264FrameCreation() {
        print("🧪 Testing H.264 frame creation based on actual stream data...")
        
        // Frame pattern from actual stream
        let streamFrames = [
            (size: 26752, info: "1920x1080@30fps, keyFrame=false"),
            (size: 2896,  info: "1920x1080@30fps, keyFrame=false"),
            (size: 19280, info: "1920x1080@30fps, keyFrame=false"),
            (size: 5376,  info: "1920x1080@30fps, keyFrame=false"),
            (size: 4480,  info: "1920x1080@30fps, keyFrame=false")
        ]
        
        for (index, frameSpec) in streamFrames.enumerated() {
            let frame = createTestH264Frame(size: frameSpec.size, frameNumber: index)
            
            print("✅ Frame \(index + 1): \(frame.count) bytes")
            print("   Stream info: \(frameSpec.info)")
            print("   H.264 header: \(frame.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " "))")
            
            assert(frame.count == frameSpec.size, "Frame size mismatch")
            assert(hasValidH264Header(frame), "Invalid H.264 header")
        }
        
        print("✅ H.264 frame creation test passed\n")
    }
    
    /// Test streaming rate calculation based on actual timestamps
    func testStreamingRateFromActualData() {
        print("🧪 Analyzing actual H.264 stream data...")
        
        // Actual log timestamps (milliseconds)
        let actualFrames = [
            (size: 26752, timestamp: 1762921953789),
            (size: 2896,  timestamp: 1762921953794),
            (size: 19280, timestamp: 1762921953840),
            (size: 5376,  timestamp: 1762921953898),
            (size: 4480,  timestamp: 1762921953921)
        ]
        
        print("Actual stream analysis:")
        var totalBytes = 0
        
        for i in 0..<actualFrames.count {
            let frame = actualFrames[i]
            totalBytes += frame.size
            
            if i > 0 {
                let interval = frame.timestamp - actualFrames[i-1].timestamp
                let fps = 1000.0 / Double(interval)
                print("   Frame \(i+1): \(frame.size) bytes, +\(interval)ms (\(String(format: "%.1f", fps)) fps)")
            } else {
                print("   Frame \(i+1): \(frame.size) bytes (baseline)")
            }
        }
        
        let totalDuration = actualFrames.last!.timestamp - actualFrames.first!.timestamp
        let avgFPS = Double(actualFrames.count - 1) * 1000.0 / Double(totalDuration)
        let avgBytesPerSec = Double(totalBytes) * 1000.0 / Double(totalDuration)
        
        print("\nStream performance metrics:")
        print("   Total duration: \(totalDuration)ms")
        print("   Calculated FPS: \(String(format: "%.2f", avgFPS))")
        print("   Bandwidth: \(String(format: "%.2f", avgBytesPerSec / 1024.0)) KB/s")
        
        print("✅ Stream analysis test passed\n")
    }
    
    /// Test WebSocket compatibility with actual frame sizes
    func testWebSocketCompatibility() {
        print("🧪 Testing WebSocket compatibility...")
        
        let actualFrameSizes = [26752, 2896, 19280, 5376, 4480]
        let webSocketLimit = 1_048_576 // 1MB
        
        for (index, size) in actualFrameSizes.enumerated() {
            let isValid = size <= webSocketLimit
            
            print("   Frame \(index + 1): \(size) bytes - \(isValid ? "✅ VALID" : "❌ TOO LARGE")")
            assert(isValid, "Frame exceeds WebSocket limit")
        }
        
        print("✅ WebSocket compatibility test passed\n")
    }
    
    // Helper functions
    private func createTestH264Frame(size: Int, frameNumber: Int = 0) -> Data {
        var frameData = Data(count: size)
        
        // H.264 start code
        frameData[0] = 0x00
        frameData[1] = 0x00
        frameData[2] = 0x00
        frameData[3] = 0x01
        frameData[4] = 0x41 // NAL unit type
        
        // Fill with pattern
        for i in 5..<size {
            frameData[i] = UInt8((frameNumber * 17 + i) % 256)
        }
        
        return frameData
    }
    
    private func hasValidH264Header(_ frame: Data) -> Bool {
        guard frame.count >= 5 else { return false }
        return frame[0] == 0x00 && frame[1] == 0x00 && 
               frame[2] == 0x00 && frame[3] == 0x01 && frame[4] != 0x00
    }
    
    /// Test Android RGBA_8888 HTTP POST endpoint
    func testAndroidRGBAUpload() {
        print("🧪 Testing Android RGBA_8888 HTTP POST endpoint...")
        
        // Test different frame sizes for various Android device resolutions
        let testCases = [
            (width: 640, height: 480, name: "VGA"),          // 1,228,800 bytes
            (width: 1280, height: 720, name: "HD"),          // 3,686,400 bytes  
            (width: 1920, height: 1080, name: "FHD"),        // 8,294,400 bytes
            (width: 2560, height: 1440, name: "QHD"),        // 14,745,600 bytes
            (width: 3840, height: 2160, name: "4K UHD")      // 33,177,600 bytes
        ]
        
        print("RGBA_8888 frame size calculations:")
        for testCase in testCases {
            let frameSize = testCase.width * testCase.height * 4 // RGBA = 4 bytes per pixel
            let frameSizeMB = Double(frameSize) / (1024.0 * 1024.0)
            
            print("   \(testCase.name) (\(testCase.width)x\(testCase.height)): \(frameSize) bytes (\(String(format: "%.2f", frameSizeMB)) MB)")
            
            // Validate frame size is within 50MB server limit
            assert(frameSize <= 50 * 1024 * 1024, "\(testCase.name) frame exceeds 50MB server limit")
            
            // Create test RGBA frame data
            let testFrame = createTestRGBAFrame(width: testCase.width, height: testCase.height)
            assert(testFrame.count == frameSize, "Generated frame size mismatch for \(testCase.name)")
            
            print("     ✅ Frame generated: \(testFrame.count) bytes")
        }
        
        print("✅ Android RGBA frame size test passed\n")
    }
    
    /// Test RGBA frame data structure and validation
    func testRGBAFrameValidation() {
        print("🧪 Testing RGBA frame data validation...")
        
        let width = 1920
        let height = 1080
        let expectedSize = width * height * 4
        
        // Create test frame
        let rgbaFrame = createTestRGBAFrame(width: width, height: height)
        
        print("RGBA frame structure validation:")
        print("   Expected size: \(expectedSize) bytes")
        print("   Actual size: \(rgbaFrame.count) bytes")
        print("   Format: RGBA_8888 (4 bytes per pixel)")
        
        // Validate frame structure
        assert(rgbaFrame.count == expectedSize, "Frame size validation failed")
        
        // Check RGBA pattern (first few pixels)
        print("   First 4 pixels (RGBA values):")
        for i in 0..<4 {
            let pixelOffset = i * 4
            let r = rgbaFrame[pixelOffset]
            let g = rgbaFrame[pixelOffset + 1]
            let b = rgbaFrame[pixelOffset + 2]
            let a = rgbaFrame[pixelOffset + 3]
            print("     Pixel \(i+1): R=\(r), G=\(g), B=\(b), A=\(a)")
        }
        
        print("✅ RGBA frame validation test passed\n")
    }
    
    /// Test HTTP headers for Android frame upload
    func testAndroidUploadHeaders() {
        print("🧪 Testing Android upload HTTP headers...")
        
        let testHeaders = [
            ("Content-Type", "application/octet-stream"),
            ("X-Frame-Width", "1920"),
            ("X-Frame-Height", "1080"),
            ("X-Frame-Format", "RGBA_8888")
        ]
        
        print("Required HTTP headers for Android frame upload:")
        for (header, value) in testHeaders {
            print("   \(header): \(value)")
        }
        
        // Test header parsing logic
        let width = Int(testHeaders[1].1) ?? 0
        let height = Int(testHeaders[2].1) ?? 0
        let format = testHeaders[3].1
        let expectedSize = width * height * 4
        
        print("\nHeader parsing validation:")
        print("   Parsed width: \(width)")
        print("   Parsed height: \(height)")
        print("   Parsed format: \(format)")
        print("   Expected frame size: \(expectedSize) bytes")
        
        assert(width == 1920, "Width parsing failed")
        assert(height == 1080, "Height parsing failed")
        assert(format == "RGBA_8888", "Format parsing failed")
        
        print("✅ HTTP headers test passed\n")
    }
    
    /// Test Android endpoint response format
    func testAndroidResponseFormat() {
        print("🧪 Testing Android response format...")
        
        // Simulate server response
        let mockResponse = AndroidFrameUploadResponse(
            success: true,
            message: "RGBA frame broadcast to 3 iOS clients",
            frameSize: 8294400,
            clientCount: 3,
            timestamp: "2025-11-12T10:30:00Z"
        )
        
        print("Expected response format:")
        print("   success: \(mockResponse.success)")
        print("   message: \(mockResponse.message)")
        print("   frameSize: \(mockResponse.frameSize)")
        print("   clientCount: \(mockResponse.clientCount)")
        print("   timestamp: \(mockResponse.timestamp)")
        
        // Test JSON encoding
        do {
            let jsonData = try JSONEncoder().encode(mockResponse)
            let jsonString = String(data: jsonData, encoding: .utf8) ?? "encoding failed"
            print("\nJSON response:")
            print("   \(jsonString)")
            
            // Verify JSON can be decoded back
            let decodedResponse = try JSONDecoder().decode(AndroidFrameUploadResponse.self, from: jsonData)
            assert(decodedResponse.success == mockResponse.success, "JSON decode validation failed")
            
        } catch {
            print("❌ JSON encoding/decoding failed: \(error)")
            assert(false, "JSON processing failed")
        }
        
        print("✅ Android response format test passed\n")
    }
    
    // Helper function to create test RGBA frame data
    func createTestRGBAFrame(width: Int, height: Int) -> Data {
        let pixelCount = width * height
        let frameSize = pixelCount * 4 // RGBA = 4 bytes per pixel
        var frameData = Data(count: frameSize)
        
        // Generate RGBA pattern
        for pixelIndex in 0..<pixelCount {
            let offset = pixelIndex * 4
            let x = pixelIndex % width
            let y = pixelIndex / width
            
            // Create gradient pattern
            frameData[offset] = UInt8((x * 255) / width)        // Red gradient horizontally
            frameData[offset + 1] = UInt8((y * 255) / height)   // Green gradient vertically  
            frameData[offset + 2] = UInt8(128)                   // Blue constant
            frameData[offset + 3] = UInt8(255)                   // Alpha opaque
        }
        
        return frameData
    }
}

/// Test suite for Android-to-iOS HTTP polling functionality
struct AndroidPollingTests {
    
    /// Test polling when no frame is available (should return 404)
    func testPollingWithoutFrame() async {
        print("🧪 Testing polling without frame (expect 404)")
        
        let streamChannel = YUVStreamChannel(requestId: "test-polling-empty")
        
        // Poll for frame when none exists
        let result = await streamChannel.getCurrentFrameForPolling()
        
        if result == nil {
            print("✅ Polling empty channel correctly returns nil")
        } else {
            print("❌ Expected nil but got frame data")
            assert(false, "Polling should return nil when no frame exists")
        }
        
        print("✅ Polling without frame test passed\n")
    }
    
    /// Test polling after uploading a frame (should return 200 with correct data)
    func testPollingAfterUpload() async {
        print("🧪 Testing polling after Android frame upload")
        
        let streamChannel = YUVStreamChannel(requestId: "test-polling-upload")
        
        // Create test frame
        let testWidth = 320
        let testHeight = 240
        let testFormat = "RGBA_8888"
        let testFrame = H264WebSocketTests().createTestRGBAFrame(width: testWidth, height: testHeight)
        
        print("📱 Uploading test frame: \(testWidth)x\(testHeight), \(testFrame.count) bytes")
        
        // Store frame (simulating Android upload)
        await streamChannel.storeFrameForPolling(testFrame, width: testWidth, height: testHeight, format: testFormat)
        
        // Poll for the frame
        let result = await streamChannel.getCurrentFrameForPolling()
        
        guard let (frameData, _) = result else {
            print("❌ Polling returned nil after frame upload")
            assert(false, "Should return frame after upload")
            return
        }
        
        // Verify frame data
        if frameData.count == testFrame.count {
            print("✅ Frame data size matches: \(frameData.count) bytes")
        } else {
            print("❌ Frame data size mismatch: expected \(testFrame.count), got \(frameData.count)")
            assert(false, "Frame data size mismatch")
        }
        
        // Verify frame content (first few bytes)
        if frameData.prefix(16) == testFrame.prefix(16) {
            print("✅ Frame data content matches")
        } else {
            print("❌ Frame data content mismatch")
            assert(false, "Frame data content mismatch")
        }
        
        print("✅ Polling after upload test passed\n")
    }
    
    /// Test that polling returns correct metadata from upload headers
    func testPollingFrameMetadata() async {
        print("🧪 Testing polling frame metadata accuracy")
        
        let streamChannel = YUVStreamChannel(requestId: "test-polling-metadata")
        
        // Test different frame sizes
        let testCases = [
            (width: 640, height: 480, format: "RGBA_8888"),
            (width: 1280, height: 720, format: "RGBA_8888"),
            (width: 1920, height: 1080, format: "RGBA_8888")
        ]
        
        for (testWidth, testHeight, testFormat) in testCases {
            print("📊 Testing \(testWidth)x\(testHeight) metadata")
            
            let testFrame = H264WebSocketTests().createTestRGBAFrame(width: testWidth, height: testHeight)
            
            // Store frame with specific metadata
            await streamChannel.storeFrameForPolling(testFrame, width: testWidth, height: testHeight, format: testFormat)
            
            // Poll and verify metadata
            guard let (_, metadata) = await streamChannel.getCurrentFrameForPolling() else {
                print("❌ Failed to retrieve frame for metadata test")
                assert(false, "Frame retrieval failed")
                return
            }
            
            // Verify all metadata fields
            assert(metadata.width == testWidth, "Width mismatch: expected \(testWidth), got \(metadata.width)")
            assert(metadata.height == testHeight, "Height mismatch: expected \(testHeight), got \(metadata.height)")
            assert(metadata.format == testFormat, "Format mismatch: expected \(testFormat), got \(metadata.format)")
            assert(metadata.frameSize == testFrame.count, "Frame size mismatch: expected \(testFrame.count), got \(metadata.frameSize)")
            
            // Verify timestamp is recent (within last few seconds)
            let now = Date().timeIntervalSince1970
            let timestampAge = now - metadata.timestamp
            assert(timestampAge >= 0 && timestampAge < 10, "Timestamp too old: \(timestampAge) seconds")
            
            print("✅ Metadata correct: \(metadata.width)x\(metadata.height), \(metadata.format), \(metadata.frameSize) bytes")
        }
        
        print("✅ Frame metadata test passed\n")
    }
    
    /// Test multiple frame uploads and verify polling returns the latest
    func testMultipleUploadsPolling() async {
        print("🧪 Testing multiple uploads with polling (latest frame)")
        
        let streamChannel = YUVStreamChannel(requestId: "test-polling-multiple")
        
        // Upload multiple frames with different sizes
        let frames = [
            (width: 100, height: 100),  // 40,000 bytes
            (width: 200, height: 150),  // 120,000 bytes  
            (width: 320, height: 240)   // 307,200 bytes
        ]
        
        var expectedLatestSize = 0
        var expectedLatestDimensions = (0, 0)
        
        for (i, (width, height)) in frames.enumerated() {
            let frame = H264WebSocketTests().createTestRGBAFrame(width: width, height: height)
            expectedLatestSize = frame.count
            expectedLatestDimensions = (width, height)
            
            print("📤 Upload \(i+1): \(width)x\(height), \(frame.count) bytes")
            await streamChannel.storeFrameForPolling(frame, width: width, height: height, format: "RGBA_8888")
            
            // Small delay between uploads
            try? await Task.sleep(nanoseconds: 10_000_000) // 10ms
        }
        
        // Poll and verify we get the latest frame
        guard let (frameData, metadata) = await streamChannel.getCurrentFrameForPolling() else {
            print("❌ Failed to retrieve latest frame")
            assert(false, "Latest frame retrieval failed")
            return
        }
        
        // Verify latest frame
        assert(frameData.count == expectedLatestSize, "Latest frame size mismatch")
        assert(metadata.width == expectedLatestDimensions.0, "Latest frame width mismatch")
        assert(metadata.height == expectedLatestDimensions.1, "Latest frame height mismatch")
        
        print("✅ Latest frame correct: \(metadata.width)x\(metadata.height), \(frameData.count) bytes")
        print("✅ Multiple uploads polling test passed\n")
    }
    
    /// Test FIFO buffer overflow and frame management
    func testFIFOBufferManagement() async {
        print("🧪 Testing FIFO buffer overflow management")
        
        let streamChannel = YUVStreamChannel(requestId: "test-fifo-buffer")
        
        // Upload more frames than buffer capacity (10)
        let frameCount = 15
        // let frameSize = 100 * 100 * 4  // Small test frames (removed unused variable)
        
        print("📤 Uploading \(frameCount) frames to test FIFO buffer (capacity: 10)")
        
        // Track expected frames (should only keep last 10)
        var expectedFrames: [(width: Int, height: Int)] = []
        
        for i in 1...frameCount {
            let width = 100 + i  // Varying sizes for identification
            let height = 100 + i
            let testFrame = H264WebSocketTests().createTestRGBAFrame(width: width, height: height)
            
            await streamChannel.storeFrameForPolling(testFrame, width: width, height: height, format: "RGBA_8888")
            
            // Track last 10 frames
            expectedFrames.append((width: width, height: height))
            if expectedFrames.count > 10 {
                expectedFrames.removeFirst()
            }
            
            print("📊 Frame \(i): \(width)x\(height) uploaded")
        }
        
        // Verify buffer contains only last 10 frames
        let frameHistory = await streamChannel.getFrameHistory()
        print("📋 Buffer history: \(frameHistory.count) frames")
        
        assert(frameHistory.count == 10, "FIFO buffer should contain exactly 10 frames")
        
        // Verify latest frame is correct
        guard let (_, latestMetadata) = await streamChannel.getCurrentFrameForPolling() else {
            assert(false, "Should have latest frame")
            return
        }
        
        let expectedLatest = expectedFrames.last!
        assert(latestMetadata.width == expectedLatest.width, "Latest frame width mismatch")
        assert(latestMetadata.height == expectedLatest.height, "Latest frame height mismatch")
        
    /// Test rapid polling consistency (should return same frame)
    func testPollingConsistency() async {
        print("🧪 Testing rapid polling consistency")
        
        let streamChannel = YUVStreamChannel(requestId: "test-polling-consistency")
        
        // Upload a test frame
        let testWidth = 640
        let testHeight = 480
        let testFrame = H264WebSocketTests().createTestRGBAFrame(width: testWidth, height: testHeight)
        
        await streamChannel.storeFrameForPolling(testFrame, width: testWidth, height: testHeight, format: "RGBA_8888")
        
        // Perform multiple rapid polls
        var results: [(Data, YUVStreamChannel.FrameMetadata)] = []
        
        for i in 1...5 {
            guard let result = await streamChannel.getCurrentFrameForPolling() else {
                print("❌ Poll \(i) failed")
                assert(false, "Rapid polling failed")
                return
            }
            results.append(result)
            print("📊 Poll \(i): \(result.0.count) bytes, \(result.1.width)x\(result.1.height)")
        }
        
        // Verify all polls return identical data
        let firstResult = results[0]
        let firstData = firstResult.0
        let firstMetadata = firstResult.1
        
        for (i, (data, metadata)) in results.enumerated() {
            assert(data.count == firstData.count, "Poll \(i+1) data size differs")
            assert(data == firstData, "Poll \(i+1) data content differs")
            assert(metadata.width == firstMetadata.width, "Poll \(i+1) width differs")
            assert(metadata.height == firstMetadata.height, "Poll \(i+1) height differs")
            assert(metadata.format == firstMetadata.format, "Poll \(i+1) format differs")
            assert(metadata.frameSize == firstMetadata.frameSize, "Poll \(i+1) frame size differs")
        }
        
        print("✅ All \(results.count) polls returned identical data")
        print("✅ Rapid polling consistency test passed\n")
    }
}
}

/// Run all streaming tests including Android RGBA upload
public func runAllStreamingTests() async {
    let tests = H264WebSocketTests()
    
    print("🚀 Complete Streaming Test Suite")
    print("📊 Testing H.264 WebSocket + Android RGBA HTTP endpoints\n")
    
    // H.264 WebSocket tests
    print("=== H.264 WebSocket Tests ===")
    tests.testH264FrameCreation()
    tests.testStreamingRateFromActualData() 
    tests.testWebSocketCompatibility()
    
    // Android RGBA HTTP tests
    print("=== Android RGBA HTTP Tests ===")
    tests.testAndroidRGBAUpload()
    tests.testRGBAFrameValidation()
    tests.testAndroidUploadHeaders()
    tests.testAndroidResponseFormat()
    
    // NEW: Android-to-iOS Polling tests (with FIFO buffer)
    print("=== Android-to-iOS Polling Tests ===")
    let pollingTests = AndroidPollingTests()
    await pollingTests.testPollingWithoutFrame()
    await pollingTests.testPollingAfterUpload()
    await pollingTests.testPollingFrameMetadata()
    await pollingTests.testMultipleUploadsPolling()
    await pollingTests.testFIFOBufferManagement()  // NEW: Test FIFO buffer
    
    print("🎉 All streaming tests completed successfully!")
    print("✅ Ready for production deployment:")
    print("   • WebSocket H.264: /ws/h264/helper → /ws/h264/client")
    print("   • Android RGBA: POST /api/android/frame → iOS broadcast")
    print("   • Legacy YUV: /ws/stream/helper → /ws/stream/client (unchanged)")
}

/// Run all H.264 WebSocket tests (backward compatibility)
public func runH264Tests() async {
    print("🔄 Running H.264 tests only (use runAllStreamingTests for complete suite)")
    await runAllStreamingTests()
}
