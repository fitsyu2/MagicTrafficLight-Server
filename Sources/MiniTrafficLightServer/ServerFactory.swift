import Foundation
import Hummingbird
import HummingbirdWebSocket
import HummingbirdCore
import HummingbirdRouter
import Logging
import Dispatch
import NIOCore
import NIOWebSocket

public func createApplication() -> some ApplicationProtocol {
    let logger = Logger(label: "mini-traffic-light.help")
    let helpState = HelpState()
    let port = Int(ProcessInfo.processInfo.environment["PORT"] ?? "8080") ?? 8080
    
    // Connection registry to track WebSocket outbound channels
    actor ConnectionRegistry {
        private var connections: [String: WebSocketOutboundWriter] = [:]
        
        func register(connectionId: String, outbound: WebSocketOutboundWriter) {
            connections[connectionId] = outbound
        }
        
        func unregister(connectionId: String) {
            connections.removeValue(forKey: connectionId)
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
                }
            } else {
                print("⚠️ Connection \(connectionId) not found in registry")
            }
        }
    }
    
    let connectionRegistry = ConnectionRegistry()

    // HTTP router (BasicWebSocketRequestContext so it can handle ws upgrades)
    let httpRouter = Router(context: BasicWebSocketRequestContext.self)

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

    // JSON message types
    struct HelpInboundEnvelope: Codable { let type: String; let data: [String: String]? }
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
                let envelope: HelpInboundEnvelope?
                if let data = string.data(using: .utf8) { envelope = try? JSONDecoder().decode(HelpInboundEnvelope.self, from: data) } else { envelope = nil }
                guard let env = envelope else {
                    let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "invalid_json"))
                    if let ed = try? JSONEncoder().encode(err), let es = String(data: ed, encoding: .utf8) { try await outbound.write(.text(es)) }
                    continue
                }
                switch env.type {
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
                    guard let data = env.data else {
                        let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "missing_request_data"))
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                        continue
                    }
                    // Extract requester info from iOS format (from + message)
                    let from = data["from"] ?? "unknown_user"
                    let message = data["message"] ?? "needs help"
                    let requesterInfo = "\(from): \(message)"
                    
                    let response = await helpState.submitHelpRequest(info: requesterInfo, fromConnectionId: connectionId)
                    // Send both new and legacy response formats for compatibility
                    let newPayload = HelpOutboundEnvelope(type: "help_submitted", data: response)
                    if let d = try? JSONEncoder().encode(newPayload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                    
                    // Also send legacy format that iOS might expect
                    let legacyResponse = ["status": "submitted", "requestId": response.requestId ?? "", "message": response.message]
                    let legacyPayload = HelpOutboundEnvelope(type: "help_request_response", data: legacyResponse)
                    if let d = try? JSONEncoder().encode(legacyPayload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "accept_help":
                    // Simplified: Accept any pending help request without requiring specific ID
                    guard let data = env.data, let helperInfo = data["helperInfo"] else {
                        let err = HelpOutboundEnvelope(type: "error", data: ErrorPayload(error: "missing_helper_info"))
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                        continue
                    }
                    let response = await helpState.acceptAnyHelpRequest(helperInfo: helperInfo)
                    let payload = HelpOutboundEnvelope(type: "help_accepted", data: response)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { 
                        try await outbound.write(.text(s)) 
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
                        }
                    }
                case "list_requests":
                    let requests = await helpState.getPendingRequests()
                    let payload = HelpOutboundEnvelope(type: "pending_requests", data: requests)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
                case "clear_requests":
                    let response = await helpState.clearAllRequests()
                    let payload = HelpOutboundEnvelope(type: "requests_cleared", data: response)
                    if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try await outbound.write(.text(s)) }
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
