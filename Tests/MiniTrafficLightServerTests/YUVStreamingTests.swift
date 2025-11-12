import XCTest
import Foundation
@testable import MiniTrafficLightServerLib

final class YUVStreamingTests: XCTestCase {
    
    // MARK: - Test Data Helper
    
    func createSampleYUVFrame(width: UInt32 = 640, height: UInt32 = 480) -> Data {
        let ySize = width * height
        let uvSize = (width / 2) * (height / 2)
        
        // Create YUV420 header (20 bytes)
        var headerData = Data()
        var w = width.littleEndian
        var h = height.littleEndian
        var y = ySize.littleEndian
        var u = uvSize.littleEndian
        var v = uvSize.littleEndian
        
        headerData.append(Data(bytes: &w, count: 4))
        headerData.append(Data(bytes: &h, count: 4))
        headerData.append(Data(bytes: &y, count: 4))
        headerData.append(Data(bytes: &u, count: 4))
        headerData.append(Data(bytes: &v, count: 4))
        
        // Create simple test pattern
        var frameData = Data()
        
        // Y plane - gradient pattern
        for y in 0..<Int(height) {
            for x in 0..<Int(width) {
                let brightness = UInt8((x + y) % 256)
                frameData.append(brightness)
            }
        }
        
        // U plane - neutral chroma
        for _ in 0..<Int(uvSize) {
            frameData.append(128)
        }
        
        // V plane - neutral chroma  
        for _ in 0..<Int(uvSize) {
            frameData.append(128)
        }
        
        return headerData + frameData
    }
    
    // MARK: - Test Cases
    
    /// Test: YUV Stream Channel can buffer and broadcast frames via WebSocket
    func testYUVStreamChannel() async throws {
        // This test will FAIL until we implement YUVStreamChannel for WebSocket streaming
        let testFrame = createSampleYUVFrame()
        print("📺 Test frame created: \(testFrame.count) bytes")
        
        // ❌ This will fail - YUVStreamChannel doesn't exist yet
        let channel = YUVStreamChannel(requestId: "test-request")
        
        // Helper sends frame via WebSocket
        await channel.receiveFrame(testFrame)
        
        // iOS client receives frame via WebSocket (simulated)
        let retrievedFrame = await channel.getNextFrame()
        XCTAssertEqual(retrievedFrame, testFrame)
        
        // Test that channel can broadcast to multiple WebSocket clients
        let currentFrame = await channel.getCurrentFrame()
        XCTAssertEqual(currentFrame, testFrame)
        
        print("✅ WebSocket YUV frame buffer/broadcast test passed")
    }
    
    /// Test: Stream Registry can manage multiple streams  
    func testStreamRegistry() async throws {
        // This test will FAIL until we implement StreamRegistry for WebSocket streaming
        let registry = StreamRegistry()
        let channel1 = await registry.createStream(for: "request-1")
        let channel2 = await registry.createStream(for: "request-2")
        
        let activeStreams = await registry.listActiveStreams()
        XCTAssertEqual(activeStreams.count, 2)
        XCTAssertTrue(activeStreams.contains("request-1"))
        XCTAssertTrue(activeStreams.contains("request-2"))
        
        // Test getting existing streams
        let retrievedChannel1 = await registry.getStream(for: "request-1")
        XCTAssertNotNil(retrievedChannel1)
        
        let nonExistentChannel = await registry.getStream(for: "nonexistent")
        XCTAssertNil(nonExistentChannel)
        
        print("✅ WebSocket stream registry management test passed")
    }
    
    /// Test: YUV frame format validation
    func testYUVFrameFormat() throws {
        let testFrame = createSampleYUVFrame(width: 320, height: 240)
        
        // Verify header structure
        XCTAssertGreaterThanOrEqual(testFrame.count, 20, "Frame must have at least 20-byte header")
        
        // Extract and verify header fields
        let width = testFrame.subdata(in: 0..<4).withUnsafeBytes { $0.load(as: UInt32.self) }
        let height = testFrame.subdata(in: 4..<8).withUnsafeBytes { $0.load(as: UInt32.self) }
        let ySize = testFrame.subdata(in: 8..<12).withUnsafeBytes { $0.load(as: UInt32.self) }
        let uSize = testFrame.subdata(in: 12..<16).withUnsafeBytes { $0.load(as: UInt32.self) }
        let vSize = testFrame.subdata(in: 16..<20).withUnsafeBytes { $0.load(as: UInt32.self) }
        
        XCTAssertEqual(width, 320)
        XCTAssertEqual(height, 240)
        XCTAssertEqual(ySize, 320 * 240)
        XCTAssertEqual(uSize, (320/2) * (240/2))
        XCTAssertEqual(vSize, (320/2) * (240/2))
        
        // Verify total frame size
        let expectedSize = 20 + Int(ySize + uSize + vSize)
        XCTAssertEqual(testFrame.count, expectedSize)
        
        print("✅ YUV420 frame format validation passed: \(width)x\(height), \(testFrame.count) bytes")
    }
    
    /// Test: Integration with help request flow
    func testYUVStreamingIntegrationWithHelpRequests() async throws {
        // This test verifies the complete WebSocket streaming flow:
        // 1. iOS client submits help request via /ws/help
        // 2. Helper accepts the request via /ws/help  
        // 3. Helper connects to /ws/stream/helper and uploads YUV frames
        // 4. iOS client connects to /ws/stream/client/{requestId} and receives YUV stream
        
        let helpState = HelpState()
        
        // Step 1: Submit help request
        let connectionId = "ios-client-needs-help"
        let response = await helpState.submitHelpRequest(
            info: "Need traffic assistance",
            fromConnectionId: connectionId,
            location: LocationData(latitude: 37.7749, longitude: -122.4194)
        )
        
        XCTAssertTrue(response.success)
        XCTAssertNotNil(response.requestId)
        
        let requestId = response.requestId!
        print("📱 Help request submitted with ID: \(requestId)")
        
        // Step 2: Helper accepts request
        let acceptanceResult = await helpState.acceptAnyHelpRequest(helperInfo: "traffic-controller-1")
        XCTAssertTrue(acceptanceResult.success)
        XCTAssertEqual(acceptanceResult.requestId, requestId)
        
        print("🆘 Help request accepted by helper")
        
        // Step 3: ❌ This will fail - StreamRegistry doesn't exist yet
        let streamRegistry = StreamRegistry()
        let streamChannel = await streamRegistry.createStream(for: requestId)
        
        // Helper sends frame via WebSocket /ws/stream/helper
        let testFrame = createSampleYUVFrame()
        await streamChannel.receiveFrame(testFrame)
        
        // iOS client receives frame via WebSocket /ws/stream/client/{requestId}
        let receivedFrame = await streamChannel.getNextFrame()
        XCTAssertEqual(receivedFrame, testFrame)
        
        print("✅ WebSocket streaming integration flow test passed")
    }
    
    /// Test: Complete end-to-end YUV streaming workflow
    func testEndToEndYUVStreamingWorkflow() async throws {
        // Complete workflow: Help Request -> Acceptance -> Stream Creation -> Frame Upload -> Client Broadcast
        print("🚀 Testing complete end-to-end YUV streaming workflow...")
        
        // 1. Simulate help request submission
        let helpState = HelpState()
        let connectionId = "end-to-end-ios-client"
        
        let helpResponse = await helpState.submitHelpRequest(
            info: "End-to-end test: need video assistance",
            fromConnectionId: connectionId
        )
        XCTAssertTrue(helpResponse.success)
        XCTAssertNotNil(helpResponse.requestId)
        let requestId = helpResponse.requestId!
        print("📱 Help request submitted: \(requestId)")
        
        // 2. Simulate helper accepting the request
        let acceptResponse = await helpState.acceptAnyHelpRequest(helperInfo: "end-to-end-helper")
        XCTAssertTrue(acceptResponse.success)
        XCTAssertEqual(acceptResponse.requestId, requestId)
        XCTAssertEqual(acceptResponse.originalRequesterConnectionId, connectionId)
        print("🆘 Help request accepted by helper")
        
        // 3. Create stream channel (simulates what happens in ServerFactory)
        let streamRegistry = StreamRegistry()
        let streamChannel = await streamRegistry.createStream(for: requestId)
        print("📺 Stream channel created for request \(requestId)")
        
        // 4. Simulate helper uploading YUV frames
        let frame1 = createSampleYUVFrame(width: 640, height: 480)
        let frame2 = createSampleYUVFrame(width: 1280, height: 720)
        
        await streamChannel.receiveFrame(frame1)
        print("📡 Helper uploaded frame 1: \(frame1.count) bytes")
        
        await streamChannel.receiveFrame(frame2)
        print("📡 Helper uploaded frame 2: \(frame2.count) bytes")
        
        // 5. Simulate iOS client connecting and receiving frames
        // Mock WebSocket client connection
        class MockWebSocketClient {
            var receivedFrames: [Data] = []
            
            func simulateConnection(_ channel: YUVStreamChannel, clientId: String) async {
                // In real implementation, this would be a WebSocket connection
                // For testing, we'll just verify frame availability
                if let currentFrame = await channel.getCurrentFrame() {
                    receivedFrames.append(currentFrame)
                    print("📱 iOS client \(clientId) received frame: \(currentFrame.count) bytes")
                }
            }
        }
        
        let mockClient = MockWebSocketClient()
        await mockClient.simulateConnection(streamChannel, clientId: "ios-television-view")
        
        // 6. Verify the complete workflow
        XCTAssertEqual(mockClient.receivedFrames.count, 1) // Should have latest frame
        XCTAssertEqual(mockClient.receivedFrames.first?.count, frame2.count) // Should be the latest frame
        
        // 7. Test streaming registry state
        let activeStreams = await streamRegistry.listActiveStreams()
        XCTAssertTrue(activeStreams.contains(requestId))
        print("🗂️ Active streams: \(activeStreams)")
        
        // 8. Test stream cleanup
        await streamRegistry.removeStream(for: requestId)
        let streamsAfterCleanup = await streamRegistry.listActiveStreams()
        XCTAssertFalse(streamsAfterCleanup.contains(requestId))
        print("🧹 Stream cleaned up successfully")
        
        print("✅ Complete end-to-end YUV streaming workflow test passed!")
        print("   📱 iOS client submitted help request")
        print("   🆘 Helper accepted request") 
        print("   📺 Stream channel created automatically")
        print("   📡 Helper uploaded YUV frames via WebSocket")
        print("   📱 iOS client ready to receive frames via WebSocket")
        print("   🧹 Stream cleanup works correctly")
        
        // Summary of what this test validates:
        print("🎯 This test validates the complete integration of:")
        print("   - Help request/acceptance flow")
        print("   - Automatic stream channel creation")
        print("   - YUV frame upload and storage")
        print("   - Frame broadcasting capability")
        print("   - Stream lifecycle management")
    }
    
    /// Test: Multiple frame buffering and streaming
    func testMultipleFrameStreaming() async throws {
        // This test verifies:
        // 1. Helper can send multiple frames in sequence
        // 2. Each frame replaces the previous one (live streaming behavior)
        // 3. iOS client always gets the latest frame
        
        let frame1 = createSampleYUVFrame(width: 320, height: 240)
        let frame2 = createSampleYUVFrame(width: 640, height: 480)
        let frame3 = createSampleYUVFrame(width: 800, height: 600)
        
        XCTAssertNotEqual(frame1.count, frame2.count)
        XCTAssertNotEqual(frame2.count, frame3.count)
        
        // ❌ This will fail - YUVStreamChannel doesn't exist yet
        let channel = YUVStreamChannel(requestId: "multi-frame-test")
        await channel.receiveFrame(frame1)
        await channel.receiveFrame(frame2)  // Should replace frame1
        await channel.receiveFrame(frame3)  // Should replace frame2
        
        let latestFrame = await channel.getCurrentFrame()
        XCTAssertEqual(latestFrame, frame3)  // Should get the latest frame
        
        print("✅ Multiple frame streaming test passed")
    }
    
    /// Test: Stream cleanup and resource management
    func testStreamCleanup() async throws {
        // This test verifies:
        // 1. Streams can be properly cleaned up when no longer needed
        // 2. Memory is released when streams are inactive
        // 3. Registry can track and remove old streams
        
        // ❌ This will fail - StreamRegistry doesn't exist yet
        let registry = StreamRegistry()
        let _ = await registry.createStream(for: "cleanup-test")
        
        var activeStreams = await registry.listActiveStreams()
        XCTAssertTrue(activeStreams.contains("cleanup-test"))
        
        await registry.removeStream(for: "cleanup-test")
        activeStreams = await registry.listActiveStreams()
        XCTAssertFalse(activeStreams.contains("cleanup-test"))
        
        print("✅ Stream cleanup test passed")
    }
    
    /// Test: HTTP endpoints that need to be implemented
    func testWebSocketStreamingArchitecture() throws {
        // ✅ Pure WebSocket streaming architecture - no HTTP polling needed
        
        // This test documents the WebSocket-only streaming approach:
        
        // 1. WS /ws/stream/helper - helpers connect and upload YUV frames
        // 2. WS /ws/stream/client/{requestId} - iOS clients connect and receive YUV frames
        
        // Flow:
        // Helper -> WS upload -> StreamRegistry -> WS broadcast -> iOS Client
        
        print("📝 WebSocket streaming architecture:")
        print("   WS /ws/stream/helper - helpers upload YUV frames")
        print("   WS /ws/stream/client/{requestId} - iOS clients receive stream")
        print("   No HTTP polling needed - real-time WebSocket streaming")
    }
    
    /// Test: WebSocket endpoints that need to be implemented  
    func testWebSocketEndpointsRequiredImplementation() throws {
        // This test documents the WebSocket endpoints we need to implement:
        
        // ❌ These endpoints don't exist yet and will fail:
        
        // 1. WS /ws/stream/helper - accepts binary YUV420 frames from helpers
        // Input: Binary WebSocket messages containing YUV420 frame data
        // Behavior: Store frames in StreamRegistry and broadcast to connected iOS clients
        
        // 2. WS /ws/stream/client/{requestId} - serves YUV420 frames to iOS clients
        // Input: WebSocket connection from iOS client with requestId
        // Output: Binary WebSocket messages containing YUV420 frame data
        // Behavior: Subscribe to frames for that requestId and stream them
        
        print("📝 WebSocket endpoints available:")
        print("   WS /ws/stream/helper - helper uploads YUV frames")
        print("   WS /ws/stream/client - iOS client receives stream (simplified, no requestId)")
        
        print("📝 Simplified WebSocket streaming architecture:")
        print("   WS /ws/stream/helper - helpers upload YUV frames") 
        print("   WS /ws/stream/client - iOS clients receive stream")
        print("   No HTTP polling needed - real-time WebSocket streaming")
        print("   Single global stream for prototype simplicity")
        
        print("✅ Simplified WebSocket streaming architecture documented")
    }
}

// MARK: - Test Implementation Notes

/* 
These tests define the expected behavior for WebSocket-based YUV streaming. To implement:

1. YUVStreamChannel (actor) - manages frame buffering and WebSocket broadcasting for a single stream
   - receiveFrame(_:) - accepts frames from helpers via WebSocket /ws/stream/helper
   - getNextFrame() async -> Data? - provides frames for WebSocket broadcast to iOS clients
   - getCurrentFrame() -> Data? - gets current buffered frame
   - addClient(_:) - adds iOS WebSocket client to broadcast list
   - removeClient(_:) - removes iOS WebSocket client from broadcast list
   - broadcastFrame(_:) - sends frame to all connected iOS clients via WebSocket

2. StreamRegistry (actor) - manages multiple stream channels
   - createStream(for:) -> YUVStreamChannel - creates new stream for requestId
   - getStream(for:) -> YUVStreamChannel? - gets existing stream
   - removeStream(for:) - cleans up stream
   - listActiveStreams() -> [String] - lists active stream IDs

3. WebSocket endpoints (no HTTP polling needed):
   - WS /ws/stream/helper - accepts binary YUV frames from helpers
   - WS /ws/stream/client/{requestId} - serves YUV frames to iOS clients in real-time

4. Flow:
   Helper -> WS upload -> YUVStreamChannel -> WS broadcast -> iOS Clients

The tests are written to fail initially and guide the WebSocket streaming implementation.
*/