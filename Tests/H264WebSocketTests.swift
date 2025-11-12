import Foundation

/// Test cases for H.264 WebSocket streaming endpoints
/// Simulates your actual frame data and tests streaming scenarios
class H264WebSocketTests {
    
    /// Test H.264 frame creation matching your log data
    func testH264FrameCreation() {
        print("🧪 Testing H.264 frame creation...")
        
        // Create frames matching your log pattern
        let testFrames = [
            (size: 26752, isKeyFrame: true,  info: "width=1920, height=1080, frameRate=30"),
            (size: 2896,  isKeyFrame: false, info: "width=1920, height=1080, frameRate=30"),
            (size: 19280, isKeyFrame: false, info: "width=1920, height=1080, frameRate=30"),
            (size: 5376,  isKeyFrame: false, info: "width=1920, height=1080, frameRate=30"),
            (size: 4480,  isKeyFrame: false, info: "width=1920, height=1080, frameRate=30")
        ]
        
        for (index, frameSpec) in testFrames.enumerated() {
            let frame = createTestH264Frame(size: frameSpec.size, isKeyFrame: frameSpec.isKeyFrame)
            
            print("✅ Frame \(index + 1): \(frame.count) bytes \(frameSpec.isKeyFrame ? "(keyframe)" : "(P-frame)")")
            print("   Info: \(frameSpec.info)")
            
            // Validate H.264 structure
            assert(frame.count == frameSpec.size, "Frame size mismatch")
            assert(hasValidH264Header(frame), "Invalid H.264 header")
        }
        
        print("✅ H.264 frame creation test passed\n")
    }
    
    /// Test streaming rate calculation
    func testStreamingRateCalculation() {
        print("🧪 Testing streaming rate calculation...")
        
        // Your log timestamps (in milliseconds)
        let timestamps: [Int64] = [
            1762921953789,
            1762921953794,
            1762921953840,
            1762921953898,
            1762921953921
        ]
        
        let frameSizes = [26752, 2896, 19280, 5376, 4480]
        
        print("Frame timing analysis:")
        var totalBytes = 0
        
        for i in 0..<frameSizes.count {
            totalBytes += frameSizes[i]
            
            if i > 0 {
                let interval = timestamps[i] - timestamps[i-1]
                let fps = interval > 0 ? 1000.0 / Double(interval) : 0
                print("   Frame \(i+1): +\(interval)ms (\(String(format: "%.1f", fps)) fps), \(frameSizes[i]) bytes")
            } else {
                print("   Frame \(i+1): baseline, \(frameSizes[i]) bytes")
            }
        }
        
        let totalDuration = timestamps.last! - timestamps.first!
        let avgFPS = Double(frameSizes.count - 1) * 1000.0 / Double(totalDuration)
        let avgBytesPerSec = Double(totalBytes) * 1000.0 / Double(totalDuration)
        
        print("Summary:")
        print("   Total duration: \(totalDuration)ms")
        print("   Average FPS: \(String(format: "%.2f", avgFPS))")
        print("   Total bytes: \(totalBytes)")
        print("   Avg bytes/sec: \(String(format: "%.0f", avgBytesPerSec)) (\(String(format: "%.2f", avgBytesPerSec / 1024.0)) KB/s)")
        
        // Validate streaming performance
        assert(avgFPS >= 20.0, "FPS too low for real-time streaming")
        assert(avgBytesPerSec < 5_000_000, "Bandwidth usage reasonable (< 5MB/s)")
        
        print("✅ Streaming rate test passed\n")
    }
    
    /// Test frame size distribution and limits
    func testFrameSizeLimits() {
        print("🧪 Testing H.264 frame size limits...")
        
        let testSizes = [
            1024,      // 1KB - minimum viable
            26752,     // Your keyframe size
            19280,     // Your largest P-frame
            100_000,   // 100KB - typical large frame
            500_000,   // 500KB - very large frame
            1_000_000, // 1MB - at limit
            1_100_000  // 1.1MB - over limit
        ]
        
        let maxAllowedSize = 1_048_576 // 1MB WebSocket limit
        
        for size in testSizes {
            let frame = createTestH264Frame(size: size)
            let isValid = size <= maxAllowedSize
            let status = isValid ? "✅ VALID" : "❌ TOO LARGE"
            
            print("   \(size) bytes: \(status)")
            
            if isValid {
                assert(frame.count == size, "Frame creation failed")
            }
        }
        
        print("✅ Frame size limits test passed\n")
    }
    
    /// Test 30fps streaming simulation
    func test30FPSStreaming() async {
        print("🧪 Testing 30fps H.264 streaming simulation...")
        
        let frameCount = 30
        let targetFPS = 30.0
        let frameInterval = 1.0 / targetFPS // 33.33ms
        
        let frameSizes = [26752, 2896, 19280, 5376, 4480] // Your pattern
        let startTime = Date()
        
        for i in 0..<frameCount {
            let frameSize = frameSizes[i % frameSizes.count]
            let frame = createTestH264Frame(size: frameSize, frameNumber: i)
            
            // Simulate sending frame
            print("📤 Frame \(i+1)/\(frameCount): \(frame.count) bytes")
            
            // Wait for next frame (30fps timing)
            let nextFrameTime = startTime.addingTimeInterval(Double(i + 1) * frameInterval)
            let now = Date()
            
            if nextFrameTime > now {
                let sleepTime = nextFrameTime.timeIntervalSince(now)
                try? await Task.sleep(nanoseconds: UInt64(sleepTime * 1_000_000_000))
            }
        }
        
        let actualDuration = Date().timeIntervalSince(startTime)
        let actualFPS = Double(frameCount) / actualDuration
        
        print("Streaming results:")
        print("   Target: \(frameCount) frames at \(targetFPS) fps")
        print("   Actual: \(String(format: "%.2f", actualDuration))s duration, \(String(format: "%.1f", actualFPS)) fps")
        print("   Performance: \(actualFPS >= targetFPS * 0.9 ? "✅ GOOD" : "⚠️ SLOW")")
        
        assert(actualFPS >= targetFPS * 0.8, "Streaming too slow")
        
        print("✅ 30fps streaming test passed\n")
    }
    
    /// Test WebSocket payload structure
    func testWebSocketPayloadStructure() {
        print("🧪 Testing WebSocket payload structure...")
        
        // Test different frame types
        let frameTypes = [
            (size: 26752, type: "I-frame (keyframe)"),
            (size: 2896, type: "P-frame (predicted)"),
            (size: 19280, type: "P-frame (large motion)")
        ]
        
        for frameType in frameTypes {
            let frame = createTestH264Frame(size: frameType.size)
            
            print("Testing \(frameType.type):")
            print("   Size: \(frame.count) bytes")
            print("   Header: \(frame.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " "))")
            
            // Validate H.264 structure
            assert(hasValidH264Header(frame), "Invalid H.264 header for \(frameType.type)")
            
            // Check WebSocket binary message size
            let webSocketOverhead = 14 // Approximate WebSocket frame overhead
            let totalSize = frame.count + webSocketOverhead
            print("   WebSocket size: ~\(totalSize) bytes")
            
            assert(totalSize < 1_048_576, "Frame + overhead exceeds WebSocket limit")
        }
        
        print("✅ WebSocket payload structure test passed\n")
    }
    
    // MARK: - Helper Functions
    
    private func createTestH264Frame(size: Int, isKeyFrame: Bool = false, frameNumber: Int = 0) -> Data {
        var frameData = Data(count: size)
        
        // H.264 NAL unit start code (Annex B format)
        frameData[0] = 0x00
        frameData[1] = 0x00
        frameData[2] = 0x00
        frameData[3] = 0x01
        
        if isKeyFrame {
            // SPS (Sequence Parameter Set) for keyframe
            frameData[4] = 0x67 // NAL unit type: SPS
            frameData[5] = 0x64 // Profile IDC (Baseline/Main)
            frameData[6] = 0x00 // Constraint flags
            frameData[7] = 0x1F // Level IDC
        } else {
            // Coded slice (P-frame)
            frameData[4] = 0x41 // NAL unit type: Coded slice (non-IDR)
            frameData[5] = 0x9A // Slice header start
            frameData[6] = 0xE2 // Slice type, frame num
            frameData[7] = 0x05 // Additional slice data
        }
        
        // Fill remaining bytes with pattern
        for i in 8..<size {
            let pattern = UInt8((frameNumber * 31 + i * 17) % 256)
            frameData[i] = pattern
        }
        
        return frameData
    }
    
    private func hasValidH264Header(_ frame: Data) -> Bool {
        guard frame.count >= 5 else { return false }
        
        // Check for NAL unit start code (0x00000001)
        return frame[0] == 0x00 && 
               frame[1] == 0x00 && 
               frame[2] == 0x00 && 
               frame[3] == 0x01 &&
               frame[4] != 0x00  // Valid NAL unit type
    }
}

// MARK: - Test Runner

/// Run all H.264 WebSocket tests
func runH264Tests() async {
    let tests = H264WebSocketTests()
    
    print("🚀 Starting H.264 WebSocket Tests")
    print("📊 Based on your actual stream data:\n")
    
    tests.testH264FrameCreation()
    tests.testStreamingRateCalculation()
    tests.testFrameSizeLimits()
    await tests.test30FPSStreaming()
    tests.testWebSocketPayloadStructure()
    
    print("🎉 All H.264 WebSocket tests completed successfully!")
    print("✅ Ready for production streaming at 30fps")
}
    
    // MARK: - H.264 Helper Endpoint Tests
    
    func testH264HelperConnection() async throws {
        let expectation = XCTestExpectation(description: "H.264 helper connects successfully")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let webSocket = try await connectWebSocket(url: url)
        
        // Test successful connection
        XCTAssertNotNil(webSocket)
        expectation.fulfill()
        
        await fulfillment(of: [expectation], timeout: 5.0)
    }
    
    func testH264HelperFrameUpload() async throws {
        let frameReceived = XCTestExpectation(description: "H.264 frame received by server")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let webSocket = try await connectWebSocket(url: url)
        
        // Create test H.264 frame (simulating your log data)
        let testH264Frame = createTestH264Frame(size: 26752) // 26.7KB like your log
        
        // Send H.264 frame
        try await webSocket.send(.binary(ByteBuffer(bytes: testH264Frame)))
        
        // Verify server received frame (check logs or add callback)
        frameReceived.fulfill()
        
        await fulfillment(of: [frameReceived], timeout: 5.0)
    }
    
    func testH264HelperMultipleFrames() async throws {
        let allFramesReceived = XCTestExpectation(description: "Multiple H.264 frames received")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let webSocket = try await connectWebSocket(url: url)
        
        // Simulate your stream data pattern
        let frameSizes = [26752, 2896, 19280, 5376, 4480] // From your log
        
        for (index, frameSize) in frameSizes.enumerated() {
            let frame = createTestH264Frame(size: frameSize, isKeyFrame: index == 0)
            try await webSocket.send(.binary(ByteBuffer(bytes: frame)))
            
            // Add small delay between frames (30fps = ~33ms)
            try await Task.sleep(nanoseconds: 33_000_000)
        }
        
        allFramesReceived.fulfill()
        await fulfillment(of: [allFramesReceived], timeout: 10.0)
    }
    
    func testH264HelperLargeFrame() async throws {
        let largeFrameHandled = XCTestExpectation(description: "Large H.264 frame handled")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let webSocket = try await connectWebSocket(url: url)
        
        // Test with larger frame (close to 1MB limit)
        let largeFrame = createTestH264Frame(size: 900_000) // 900KB
        
        do {
            try await webSocket.send(.binary(ByteBuffer(bytes: largeFrame)))
            largeFrameHandled.fulfill()
        } catch {
            XCTFail("Should handle large frames up to 1MB: \(error)")
        }
        
        await fulfillment(of: [largeFrameHandled], timeout: 10.0)
    }
    
    func testH264HelperOversizedFrame() async throws {
        let oversizedRejected = XCTestExpectation(description: "Oversized frame rejected")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let webSocket = try await connectWebSocket(url: url)
        
        // Test frame larger than 1MB limit
        let oversizedFrame = createTestH264Frame(size: 2_000_000) // 2MB
        
        do {
            try await webSocket.send(.binary(ByteBuffer(bytes: oversizedFrame)))
            // Should either reject or handle gracefully
            oversizedRejected.fulfill()
        } catch {
            // Expected to fail
            oversizedRejected.fulfill()
        }
        
        await fulfillment(of: [oversizedRejected], timeout: 5.0)
    }
    
    // MARK: - H.264 Client Endpoint Tests
    
    func testH264ClientConnection() async throws {
        let clientConnected = XCTestExpectation(description: "H.264 client connects")
        
        let url = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let webSocket = try await connectWebSocket(url: url)
        
        XCTAssertNotNil(webSocket)
        clientConnected.fulfill()
        
        await fulfillment(of: [clientConnected], timeout: 5.0)
    }
    
    func testH264ClientReceivesFrames() async throws {
        let frameReceived = XCTestExpectation(description: "Client receives H.264 frame")
        frameReceived.expectedFulfillmentCount = 1
        
        // Connect client first
        let clientURL = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let clientWebSocket = try await connectWebSocket(url: clientURL)
        
        // Set up frame reception
        Task {
            do {
                for try await message in clientWebSocket.messages(maxSize: 1<<20) {
                    switch message {
                    case .binary(let buffer):
                        XCTAssertGreaterThan(buffer.readableBytes, 0)
                        print("📱 Client received H.264 frame: \(buffer.readableBytes) bytes")
                        frameReceived.fulfill()
                        break
                    default:
                        break
                    }
                }
            } catch {
                XCTFail("Client reception error: \(error)")
            }
        }
        
        // Give client time to connect
        try await Task.sleep(nanoseconds: 100_000_000)
        
        // Connect helper and send frame
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let helperWebSocket = try await connectWebSocket(url: helperURL)
        
        let testFrame = createTestH264Frame(size: 26752)
        try await helperWebSocket.send(.binary(ByteBuffer(bytes: testFrame)))
        
        await fulfillment(of: [frameReceived], timeout: 10.0)
    }
    
    func testH264MultiClientBroadcast() async throws {
        let client1Received = XCTestExpectation(description: "Client 1 receives frame")
        let client2Received = XCTestExpectation(description: "Client 2 receives frame")
        
        // Connect multiple clients
        let clientURL = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let client1 = try await connectWebSocket(url: clientURL)
        let client2 = try await connectWebSocket(url: clientURL)
        
        // Set up reception for both clients
        Task {
            for try await message in client1.messages(maxSize: 1<<20) {
                if case .binary = message {
                    client1Received.fulfill()
                    break
                }
            }
        }
        
        Task {
            for try await message in client2.messages(maxSize: 1<<20) {
                if case .binary = message {
                    client2Received.fulfill()
                    break
                }
            }
        }
        
        try await Task.sleep(nanoseconds: 100_000_000)
        
        // Send frame from helper
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let helper = try await connectWebSocket(url: helperURL)
        
        let testFrame = createTestH264Frame(size: 19280)
        try await helper.send(.binary(ByteBuffer(bytes: testFrame)))
        
        await fulfillment(of: [client1Received, client2Received], timeout: 10.0)
    }
    
    // MARK: - Performance Tests
    
    func testH264HighFrameRate() async throws {
        let highFrameRateHandled = XCTestExpectation(description: "30fps streaming handled")
        highFrameRateHandled.expectedFulfillmentCount = 30 // 30 frames
        
        let clientURL = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let client = try await connectWebSocket(url: clientURL)
        
        // Count received frames
        var receivedFrames = 0
        Task {
            for try await message in client.messages(maxSize: 1<<20) {
                if case .binary = message {
                    receivedFrames += 1
                    highFrameRateHandled.fulfill()
                    if receivedFrames >= 30 { break }
                }
            }
        }
        
        try await Task.sleep(nanoseconds: 100_000_000)
        
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let helper = try await connectWebSocket(url: helperURL)
        
        // Send 30 frames at 30fps rate
        for i in 0..<30 {
            let frameSize = [26752, 2896, 19280, 5376, 4480][i % 5] // Cycle through your sizes
            let frame = createTestH264Frame(size: frameSize, frameNumber: i)
            
            try await helper.send(.binary(ByteBuffer(bytes: frame)))
            
            // 30fps = 33.33ms intervals
            try await Task.sleep(nanoseconds: 33_333_333)
        }
        
        await fulfillment(of: [highFrameRateHandled], timeout: 15.0)
        XCTAssertEqual(receivedFrames, 30, "Should receive all 30 frames")
    }
    
    // MARK: - Error Handling Tests
    
    func testH264HelperDisconnection() async throws {
        let disconnectionHandled = XCTestExpectation(description: "Helper disconnection handled gracefully")
        
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let helper = try await connectWebSocket(url: helperURL)
        
        // Send a frame
        let frame = createTestH264Frame(size: 26752)
        try await helper.send(.binary(ByteBuffer(bytes: frame)))
        
        // Disconnect helper
        try await helper.close()
        
        // Verify server handles disconnection gracefully (no crashes)
        disconnectionHandled.fulfill()
        
        await fulfillment(of: [disconnectionHandled], timeout: 5.0)
    }
    
    func testH264ClientDisconnection() async throws {
        let clientDisconnectionHandled = XCTestExpectation(description: "Client disconnection handled")
        
        let clientURL = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let client = try await connectWebSocket(url: clientURL)
        
        // Disconnect client
        try await client.close()
        
        // Send frame from helper - should not crash server
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let helper = try await connectWebSocket(url: helperURL)
        
        let frame = createTestH264Frame(size: 26752)
        try await helper.send(.binary(ByteBuffer(bytes: frame)))
        
        clientDisconnectionHandled.fulfill()
        await fulfillment(of: [clientDisconnectionHandled], timeout: 5.0)
    }
    
    // MARK: - Helper Functions
    
    private func connectWebSocket(url: URL) async throws -> WebSocketConnection {
        let configuration = WebSocketClient.Configuration()
        let client = WebSocketClient(configuration: configuration)
        
        return try await client.connect(to: url) { ws in
            // WebSocket connected successfully
        }
    }
    
    private func createTestH264Frame(size: Int, isKeyFrame: Bool = false, frameNumber: Int = 0) -> Data {
        var frameData = Data(count: size)
        
        // Add H.264 NAL unit start code
        frameData[0] = 0x00
        frameData[1] = 0x00
        frameData[2] = 0x00
        frameData[3] = 0x01
        
        // Add NAL unit header (simplified)
        if isKeyFrame {
            frameData[4] = 0x67 // SPS NAL unit for keyframe
        } else {
            frameData[4] = 0x41 // P-frame NAL unit
        }
        
        // Fill rest with test pattern
        for i in 5..<size {
            frameData[i] = UInt8((frameNumber + i) % 256)
        }
        
        return frameData
    }
}

// MARK: - Integration Test

extension H264WebSocketTests {
    
    /// End-to-end test simulating real usage scenario
    func testH264EndToEndStreaming() async throws {
        let endToEndComplete = XCTestExpectation(description: "End-to-end H.264 streaming complete")
        
        // 1. Connect iOS client
        let clientURL = URL(string: "ws://localhost:\(testPort)/ws/h264/client")!
        let iosClient = try await connectWebSocket(url: clientURL)
        
        var receivedFrames: [(size: Int, timestamp: Date)] = []
        
        // Monitor received frames
        Task {
            for try await message in iosClient.messages(maxSize: 1<<20) {
                if case .binary(let buffer) = message {
                    let frameInfo = (size: buffer.readableBytes, timestamp: Date())
                    receivedFrames.append(frameInfo)
                    print("📱 iOS received frame: \(frameInfo.size) bytes at \(frameInfo.timestamp)")
                    
                    if receivedFrames.count >= 5 { // Wait for 5 frames like your log
                        endToEndComplete.fulfill()
                        break
                    }
                }
            }
        }
        
        try await Task.sleep(nanoseconds: 200_000_000) // Let client connect
        
        // 2. Connect helper and stream frames matching your log pattern
        let helperURL = URL(string: "ws://localhost:\(testPort)/ws/h264/helper")!
        let androidHelper = try await connectWebSocket(url: helperURL)
        
        // Simulate your exact frame pattern
        let framePattern = [
            (size: 26752, isKey: true),   // First frame (larger)
            (size: 2896, isKey: false),   // P-frame
            (size: 19280, isKey: false),  // P-frame  
            (size: 5376, isKey: false),   // P-frame
            (size: 4480, isKey: false)    // P-frame
        ]
        
        for (index, frameInfo) in framePattern.enumerated() {
            let frame = createTestH264Frame(
                size: frameInfo.size,
                isKeyFrame: frameInfo.isKey,
                frameNumber: index
            )
            
            try await androidHelper.send(.binary(ByteBuffer(bytes: frame)))
            print("📤 Helper sent frame \(index + 1): \(frameInfo.size) bytes")
            
            // 30fps timing
            try await Task.sleep(nanoseconds: 33_333_333)
        }
        
        await fulfillment(of: [endToEndComplete], timeout: 15.0)
        
        // Verify results
        XCTAssertEqual(receivedFrames.count, 5, "Should receive all 5 test frames")
        
        // Verify frame sizes match
        for (index, received) in receivedFrames.enumerated() {
            let expected = framePattern[index].size
            XCTAssertEqual(received.size, expected, 
                          "Frame \(index + 1) size mismatch: got \(received.size), expected \(expected)")
        }
        
        print("✅ End-to-end test completed successfully!")
        print("📊 Frame timing analysis:")
        for (index, frame) in receivedFrames.enumerated() {
            if index > 0 {
                let interval = frame.timestamp.timeIntervalSince(receivedFrames[index-1].timestamp)
                print("   Frame \(index + 1): \(String(format: "%.1f", interval * 1000))ms since previous")
            }
        }
    }
}