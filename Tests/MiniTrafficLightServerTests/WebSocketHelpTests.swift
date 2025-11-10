import XCTest
import Hummingbird
import HummingbirdRouter
import HummingbirdWebSocket
import HummingbirdTesting
import HummingbirdWSTesting
@testable import MiniTrafficLightServer

final class WebSocketHelpTests: XCTestCase {
    func testJSONStatusAndPing() async throws {
        let helpState = HelpState()
        let httpRouter = Router(context: BasicWebSocketRequestContext.self)
        httpRouter.get("help/status") { _, _ -> Response in
            let snapshot = await helpState.snapshot()
            let data = try JSONEncoder().encode(snapshot)
            var buffer = ByteBufferAllocator().buffer(capacity: data.count)
            buffer.writeBytes(data)
            return Response(status: .ok, headers: [.contentType: "application/json"], body: .init(byteBuffer: buffer))
        }
        let wsRouter = Router(context: BasicWebSocketRequestContext.self)
        struct Inbound: Codable { let type: String }
        struct Outbound<T: Codable>: Codable { let type: String; let data: T }
        wsRouter.ws("/ws/help") { _, _ in .upgrade([:]) } onUpgrade: { inbound, outbound, context in
            await helpState.connectionOpened()
            let snap = await helpState.snapshot()
            let welcome = Outbound(type: "welcome", data: snap)
            if let d = try? JSONEncoder().encode(welcome), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
            do {
                for try await msg in inbound.messages(maxSize: 1<<20) {
                    guard case .text(let txt) = msg, let data = txt.data(using: .utf8), let env = try? JSONDecoder().decode(Inbound.self, from: data) else { continue }
                    switch env.type {
                    case "ping":
                        let pong = Outbound(type: "pong", data: ["ok": "true"])
                        if let d = try? JSONEncoder().encode(pong), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    case "status":
                        let snap2 = await helpState.snapshot()
                        let statusOut = Outbound(type: "status", data: ["connected_users": "\(snap2.connected_users)"])
                        if let d = try? JSONEncoder().encode(statusOut), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    default:
                        let err = Outbound(type: "error", data: ["error": "unknown_type"])
                        if let d = try? JSONEncoder().encode(err), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    }
                }
            } catch {}
            await helpState.connectionClosed()
        }
        let app = Application(
            router: httpRouter,
            server: .http1WebSocketUpgrade(webSocketRouter: wsRouter),
            configuration: .init(address: .hostname("127.0.0.1", port: 0))
        )
        try await app.test(.live) { client in
            try await client.ws("/ws/help") { inbound, outbound, _ in
                let timeout = Task {
                    try await Task.sleep(for: .seconds(2))
                    try? await outbound.close(.normalClosure, reason: "test-timeout")
                }
                defer { timeout.cancel() }
                var gotWelcome = false
                var gotPong = false
                var gotStatus = false
                try await outbound.write(.text("{\"type\":\"ping\"}"))
                try await outbound.write(.text("{\"type\":\"status\"}"))
                var iter = inbound.messages(maxSize: 1<<20).makeAsyncIterator()
                while let next = try await iter.next() {
                    if case .text(let t) = next, let d = t.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let type = obj["type"] as? String {
                        switch type {
                        case "welcome": gotWelcome = true
                        case "pong": gotPong = true
                        case "status": gotStatus = true
                        default: break
                        }
                    }
                    if gotWelcome && gotPong && gotStatus { break }
                }
                XCTAssertTrue(gotWelcome)
                XCTAssertTrue(gotPong)
                XCTAssertTrue(gotStatus)
                try? await outbound.close(.normalClosure, reason: "done")
            }
            let response = try await client.execute(uri: "/help/status", method: .get)
            XCTAssertEqual(response.status, .ok)
        }
    }
    
    func testHelpRequestFlow() async throws {
        // Create app with simplified help request functionality 
        let helpState = HelpState()
        let httpRouter = Router(context: BasicWebSocketRequestContext.self)
        httpRouter.get("help/status") { _, _ -> Response in
            let snapshot = await helpState.snapshot()
            let data = try JSONEncoder().encode(snapshot)
            var buffer = ByteBufferAllocator().buffer(capacity: data.count)
            buffer.writeBytes(data)
            return Response(status: .ok, headers: [.contentType: "application/json"], body: .init(byteBuffer: buffer))
        }
        let wsRouter = Router(context: BasicWebSocketRequestContext.self)
        
        struct InboundEnv: Codable { let type: String; let data: [String: String]? }
        struct OutboundEnv<T: Codable>: Codable { let type: String; let data: T }
        
        wsRouter.ws("/ws/help") { _, _ in .upgrade([:]) } onUpgrade: { inbound, outbound, context in
            await helpState.connectionOpened()
            let welcomeStatus = await helpState.snapshot()
            let welcome = OutboundEnv(type: "welcome", data: welcomeStatus)
            if let d = try? JSONEncoder().encode(welcome), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
            
            do {
                for try await msg in inbound.messages(maxSize: 1<<20) {
                    guard case .text(let txt) = msg, 
                          let data = txt.data(using: .utf8), 
                          let env = try? JSONDecoder().decode(InboundEnv.self, from: data) else { continue }
                    
                    switch env.type {
                    case "help_request":
                        // iOS help request format
                        guard let data = env.data else { continue }
                        let from = data["from"] ?? "unknown_user"
                        let message = data["message"] ?? "needs help"
                        let requesterInfo = "\(from): \(message)"
                        
                        let response = await helpState.submitHelpRequest(info: requesterInfo)
                        let payload = OutboundEnv(type: "help_submitted", data: response)
                        if let d = try? JSONEncoder().encode(payload), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    case "accept_help":
                        // Simplified: Accept any pending help request
                        guard let data = env.data, let helperInfo = data["helperInfo"] else { continue }
                        let response = await helpState.acceptAnyHelpRequest(helperInfo: helperInfo)
                        let newPayload = OutboundEnv(type: "help_accepted", data: response)
                        if let d = try? JSONEncoder().encode(newPayload), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    default:
                        break
                    }
                }
            } catch {}
            await helpState.connectionClosed()
        }
        
        let app = Application(
            router: httpRouter,
            server: .http1WebSocketUpgrade(webSocketRouter: wsRouter),
            configuration: .init(address: .hostname("127.0.0.1", port: 0))
        )
        
        try await app.test(.live) { client in
            try await client.ws("/ws/help") { inbound, outbound, _ in
                let timeout = Task {
                    try await Task.sleep(for: .seconds(3))
                    return "timeout"
                }
                defer { timeout.cancel() }
                
                var gotWelcome = false
                var gotSubmitted = false
                var gotAccepted = false
                
                // Submit help request using iOS format
                try await outbound.write(.text(#"{"type":"help_request","data":{"from":"Test User","message":"needs help"}}"#))
                
                var iter = inbound.messages(maxSize: 1<<20).makeAsyncIterator()
                while let next = try await iter.next() {
                    if case .text(let t) = next, let d = t.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let type = obj["type"] as? String {
                        switch type {
                        case "welcome": 
                            gotWelcome = true
                        case "help_submitted":
                            gotSubmitted = true
                            // Accept any pending request (no ID needed)
                            try await outbound.write(.text(#"{"type":"accept_help","data":{"helperInfo":"Test Helper"}}"#))
                        case "help_accepted":
                            gotAccepted = true
                        default: 
                            break
                        }
                    }
                    if gotWelcome && gotSubmitted && gotAccepted { break }
                }
                
                XCTAssertTrue(gotWelcome, "Should receive welcome")
                XCTAssertTrue(gotSubmitted, "Should receive help submitted response")
                XCTAssertTrue(gotAccepted, "Should receive help accepted response")
            }
        }
    }
    
    func testIOSCompatibility() async throws {
        // Test iOS app compatibility with legacy message format
        let helpState = HelpState()
        let httpRouter = Router(context: BasicWebSocketRequestContext.self)
        httpRouter.get("help/status") { _, _ -> Response in
            let snapshot = await helpState.snapshot()
            let data = try JSONEncoder().encode(snapshot)
            var buffer = ByteBufferAllocator().buffer(capacity: data.count)
            buffer.writeBytes(data)
            return Response(status: .ok, headers: [.contentType: "application/json"], body: .init(byteBuffer: buffer))
        }
        let wsRouter = Router(context: BasicWebSocketRequestContext.self)
        
        struct InboundEnv: Codable { let type: String; let data: [String: String]? }
        struct OutboundEnv<T: Codable>: Codable { let type: String; let data: T }
        
        wsRouter.ws("/ws/help") { _, _ in .upgrade([:]) } onUpgrade: { inbound, outbound, context in
            await helpState.connectionOpened()
            let welcomeStatus = await helpState.snapshot()
            let welcome = OutboundEnv(type: "welcome", data: welcomeStatus)
            if let d = try? JSONEncoder().encode(welcome), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
            
            do {
                for try await msg in inbound.messages(maxSize: 1<<20) {
                    guard case .text(let txt) = msg, 
                          let data = txt.data(using: .utf8), 
                          let env = try? JSONDecoder().decode(InboundEnv.self, from: data) else { continue }
                    
                    switch env.type {
                    case "user_joined":
                        // iOS compatibility: Handle user_joined messages
                        let ack = OutboundEnv(type: "user_joined_ack", data: ["ok": "true"])
                        if let d = try? JSONEncoder().encode(ack), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    case "help_request":
                        // iOS compatibility: Handle legacy help_request format
                        guard let data = env.data else { continue }
                        let from = data["from"] ?? "unknown_user"
                        let message = data["message"] ?? "needs help"
                        let requesterInfo = "\(from): \(message)"
                        
                        let response = await helpState.submitHelpRequest(info: requesterInfo)
                        // Send both new and legacy response formats
                        let newPayload = OutboundEnv(type: "help_submitted", data: response)
                        if let d = try? JSONEncoder().encode(newPayload), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                        
                        let legacyResponse = ["status": "submitted", "requestId": response.requestId ?? "", "message": response.message]
                        let legacyPayload = OutboundEnv(type: "help_request_response", data: legacyResponse)
                        if let d = try? JSONEncoder().encode(legacyPayload), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    case "accept_help":
                        // Simplified: Accept any pending help request
                        guard let data = env.data, let helperInfo = data["helperInfo"] else { continue }
                        let response = await helpState.acceptAnyHelpRequest(helperInfo: helperInfo)
                        let acceptPayload = OutboundEnv(type: "help_accepted", data: response)
                        if let d = try? JSONEncoder().encode(acceptPayload), let s = String(data: d, encoding: .utf8) { try? await outbound.write(.text(s)) }
                    default:
                        break
                    }
                }
            } catch {}
            await helpState.connectionClosed()
        }
        
        let app = Application(
            router: httpRouter,
            server: .http1WebSocketUpgrade(webSocketRouter: wsRouter),
            configuration: .init(address: .hostname("127.0.0.1", port: 0))
        )
        
        try await app.test(.live) { client in
            try await client.ws("/ws/help") { inbound, outbound, _ in
                let timeout = Task {
                    try await Task.sleep(for: .seconds(3))
                    return "timeout"
                }
                defer { timeout.cancel() }
                
                var gotWelcome = false
                var gotUserJoinedAck = false
                var gotHelpSubmitted = false
                var gotLegacyResponse = false
                var gotAccepted = false
                
                // Simulate iOS app behavior
                try await outbound.write(.text(#"{"type":"user_joined","data":{"userId":"test-ios-user"}}"#))
                try await outbound.write(.text(#"{"type":"help_request","data":{"from":"iOS User","message":"needs navigation help","id":"ios-req-123"}}"#))
                
                var iter = inbound.messages(maxSize: 1<<20).makeAsyncIterator()
                while let next = try await iter.next() {
                    if case .text(let t) = next, let d = t.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let type = obj["type"] as? String {
                        switch type {
                        case "welcome": 
                            gotWelcome = true
                        case "user_joined_ack":
                            gotUserJoinedAck = true
                        case "help_submitted":
                            gotHelpSubmitted = true
                        case "help_request_response":
                            gotLegacyResponse = true
                            // Test simplified accept_help (no ID required)
                            try await outbound.write(.text(#"{"type":"accept_help","data":{"helperInfo":"iOS Helper"}}"#))
                        case "help_accepted":
                            gotAccepted = true
                        default: 
                            break
                        }
                    }
                    if gotWelcome && gotUserJoinedAck && gotHelpSubmitted && gotLegacyResponse && gotAccepted { break }
                }
                
                XCTAssertTrue(gotWelcome, "Should receive welcome")
                XCTAssertTrue(gotUserJoinedAck, "Should receive user_joined acknowledgment")
                XCTAssertTrue(gotHelpSubmitted, "Should receive help_submitted response")
                XCTAssertTrue(gotLegacyResponse, "Should receive legacy help_request_response")
                XCTAssertTrue(gotAccepted, "Should receive help_accepted response")
            }
        }
    }
}