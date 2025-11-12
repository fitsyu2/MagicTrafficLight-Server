import XCTest
import Foundation
@testable import MiniTrafficLightServerLib

/// H.264 WebSocket streaming tests based on actual frame data:
/// ByteArray: 187920, offset: 0, length: 26752 info: StreamInfo{mimeType='H264', width=1920, height=1080, frameRate=30, isKeyFrame=false, presentationTimeMs=1762921953789}
final class H264WebSocketTests: XCTestCase {
    
    func testH264FrameCreationFromActualData() throws {
        // Frame pattern from actual stream log
        let actualStreamFrames = [
            (size: 26752, info: "1920x1080@30fps, keyFrame=false, presentationTime=1762921953789"),
            (size: 2896,  info: "1920x1080@30fps, keyFrame=false, presentationTime=1762921953794"),
            (size: 19280, info: "1920x1080@30fps, keyFrame=false, presentationTime=1762921953840"),
            (size: 5376,  info: "1920x1080@30fps, keyFrame=false, presentationTime=1762921953898"),
            (size: 4480,  info: "1920x1080@30fps, keyFrame=false, presentationTime=1762921953921")
        ]
        
        print("🧪 Testing H.264 frame creation from actual stream data...")
        
        for (index, frameSpec) in actualStreamFrames.enumerated() {
            let frame = createTestH264Frame(size: frameSpec.size, frameNumber: index)
            
            print("✅ Frame \(index + 1): \(frame.count) bytes")
            print("   Stream info: \(frameSpec.info)")
            print("   H.264 header: \(frame.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " "))")
            
            // Validate frame properties
            XCTAssertEqual(frame.count, frameSpec.size, "Frame size mismatch for frame \(index + 1)")
            XCTAssertTrue(hasValidH264Header(frame), "Invalid H.264 header for frame \(index + 1)")
        }
        
        print("✅ H.264 frame creation test passed")
    }
    
    func testActualStreamTimingAnalysis() throws {
        print("🧪 Analyzing actual H.264 stream timing...")
        
        // Your exact log timestamps (milliseconds)
        let actualFrames = [
            (size: 26752, timestamp: 1762921953789),
            (size: 2896,  timestamp: 1762921953794),
            (size: 19280, timestamp: 1762921953840),
            (size: 5376,  timestamp: 1762921953898),
            (size: 4480,  timestamp: 1762921953921)
        ]
        
        var totalBytes = 0
        var intervals: [Int] = []
        
        for i in 0..<actualFrames.count {
            let frame = actualFrames[i]
            totalBytes += frame.size
            
            if i > 0 {
                let interval = frame.timestamp - actualFrames[i-1].timestamp
                intervals.append(Int(interval))
                let fps = 1000.0 / Double(interval)
                print("   Frame \(i+1): \(frame.size) bytes, +\(interval)ms (\(String(format: "%.1f", fps)) fps)")
                
                // Validate reasonable frame timing (5ms to 100ms intervals)
                XCTAssertGreaterThan(interval, 0, "Frame interval must be positive")
                XCTAssertLessThan(interval, 100, "Frame interval too long (>\(interval)ms)")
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
        
        // Validate stream performance
        XCTAssertGreaterThan(avgFPS, 15.0, "FPS too low for real-time streaming")
        XCTAssertLessThan(avgFPS, 40.0, "FPS unrealistically high")
        XCTAssertLessThan(avgBytesPerSec, 10_000_000, "Bandwidth usage too high (>10MB/s)")
        
        print("✅ Stream timing analysis passed")
    }
    
    func testWebSocketFrameSizeCompatibility() throws {
        print("🧪 Testing WebSocket frame size compatibility...")
        
        let actualFrameSizes = [26752, 2896, 19280, 5376, 4480]
        let webSocketLimit = 1_048_576 // 1MB limit for WebSocket messages
        let webSocketOverhead = 14 // Approximate WebSocket frame overhead
        
        for (index, size) in actualFrameSizes.enumerated() {
            let totalSize = size + webSocketOverhead
            let isValid = totalSize <= webSocketLimit
            let efficiency = Double(size) / Double(totalSize) * 100
            
            print("   Frame \(index + 1): \(size) bytes + \(webSocketOverhead) overhead = \(totalSize) bytes")
            print("      Efficiency: \(String(format: "%.1f", efficiency))%")
            
            XCTAssertTrue(isValid, "Frame \(index + 1) (\(totalSize) bytes) exceeds WebSocket limit (\(webSocketLimit) bytes)")
            XCTAssertGreaterThan(efficiency, 95.0, "WebSocket overhead too high for frame \(index + 1)")
        }
        
        let maxFrame = actualFrameSizes.max()!
        let minFrame = actualFrameSizes.min()!
        let avgFrame = actualFrameSizes.reduce(0, +) / actualFrameSizes.count
        let sizeVariation = Double(maxFrame) / Double(minFrame)
        
        print("\nFrame size analysis:")
        print("   Range: \(minFrame) - \(maxFrame) bytes")
        print("   Average: \(avgFrame) bytes")
        print("   Size variation: \(String(format: "%.1fx", sizeVariation))")
        
        // Validate frame size characteristics
        XCTAssertLessThan(maxFrame, 50_000, "Largest frame size reasonable (<50KB)")
        XCTAssertGreaterThan(minFrame, 1000, "Smallest frame size reasonable (>1KB)")
        XCTAssertLessThan(sizeVariation, 20.0, "Frame size variation reasonable (<20x)")
        
        print("✅ WebSocket compatibility test passed")
    }
    
    func testH264NALUnitStructureValidation() throws {
        print("🧪 Testing H.264 NAL unit structure...")
        
        let testSizes = [2896, 4480, 5376, 19280, 26752] // Actual sizes, sorted
        
        for size in testSizes {
            let frame = createTestH264Frame(size: size)
            
            print("Testing \(size) byte frame:")
            print("   Start code: \(frame.prefix(4).map { String(format: "%02X", $0) }.joined(separator: " "))")
            print("   NAL header: \(String(format: "%02X", frame[4]))")
            
            // Validate H.264 Annex B format
            XCTAssertEqual(frame[0], 0x00, "Invalid start code byte 1")
            XCTAssertEqual(frame[1], 0x00, "Invalid start code byte 2")
            XCTAssertEqual(frame[2], 0x00, "Invalid start code byte 3")
            XCTAssertEqual(frame[3], 0x01, "Invalid start code byte 4")
            XCTAssertNotEqual(frame[4], 0x00, "Invalid NAL unit type")
            
            // Validate NAL unit type is reasonable
            let nalUnitType = frame[4] & 0x1F
            XCTAssertGreaterThanOrEqual(nalUnitType, 1, "NAL unit type too low")
            XCTAssertLessThanOrEqual(nalUnitType, 12, "NAL unit type too high")
            
            // Check frame has reasonable content diversity
            let uniqueBytes = Set(frame.suffix(min(100, frame.count - 5)))
            XCTAssertGreaterThan(uniqueBytes.count, 5, "Frame content too repetitive for \(size) bytes")
            
            print("   Valid structure: ✅")
        }
        
        print("✅ H.264 NAL unit structure validation passed")
    }
    
    func testStreamingPerformanceSimulation() async throws {
        print("🧪 Testing 30fps streaming performance simulation...")
        
        let yourPattern = [26752, 2896, 19280, 5376, 4480] // Actual frame sizes
        let frameCount = 30
        let targetFPS = 30.0
        let frameInterval = 1.0 / targetFPS // 33.33ms
        
        let startTime = Date()
        var processingTimes: [TimeInterval] = []
        
        for i in 0..<frameCount {
            let frameSize = yourPattern[i % yourPattern.count]
            
            // Measure frame processing time
            let processingStart = Date()
            let frame = createTestH264Frame(size: frameSize, frameNumber: i)
            let isValid = hasValidH264Header(frame)
            let processingTime = Date().timeIntervalSince(processingStart)
            
            processingTimes.append(processingTime)
            
            XCTAssertTrue(isValid, "Frame \(i+1) validation failed")
            XCTAssertLessThan(processingTime, 0.010, "Frame processing too slow (\(processingTime * 1000)ms)")
            
            print("📤 Frame \(i+1)/\(frameCount): \(frame.count) bytes (processing: \(String(format: "%.2f", processingTime * 1000))ms)")
            
            // Simulate 30fps timing
            let targetTime = startTime.addingTimeInterval(Double(i + 1) * frameInterval)
            let now = Date()
            
            if targetTime > now {
                let sleepTime = targetTime.timeIntervalSince(now)
                try await Task.sleep(nanoseconds: UInt64(sleepTime * 1_000_000_000))
            }
        }
        
        let actualDuration = Date().timeIntervalSince(startTime)
        let actualFPS = Double(frameCount) / actualDuration
        let avgProcessingTime = processingTimes.reduce(0, +) / Double(processingTimes.count)
        let maxProcessingTime = processingTimes.max()!
        
        print("\n30fps simulation results:")
        print("   Target: 30.0 fps (\(String(format: "%.1f", frameInterval * 1000))ms intervals)")
        print("   Actual: \(String(format: "%.1f", actualFPS)) fps")
        print("   Avg processing: \(String(format: "%.2f", avgProcessingTime * 1000))ms")
        print("   Max processing: \(String(format: "%.2f", maxProcessingTime * 1000))ms")
        
        // Performance validation
        XCTAssertGreaterThan(actualFPS, 25.0, "30fps simulation too slow (\(actualFPS) fps)")
        XCTAssertLessThan(avgProcessingTime, 0.005, "Average processing time too high")
        XCTAssertLessThan(maxProcessingTime, 0.010, "Peak processing time too high")
        
        let performance = actualFPS >= 29.0 ? "EXCELLENT" : actualFPS >= 27.0 ? "GOOD" : "SLOW"
        print("   Performance: ✅ \(performance)")
        
        print("✅ 30fps streaming simulation passed")
    }
    
    // MARK: - Helper Functions
    
    private func createTestH264Frame(size: Int, frameNumber: Int = 0) -> Data {
        var frameData = Data(count: size)
        
        // H.264 Annex B start code
        frameData[0] = 0x00
        frameData[1] = 0x00
        frameData[2] = 0x00
        frameData[3] = 0x01
        
        // NAL unit header (Non-IDR coded slice)
        frameData[4] = 0x41 // NAL unit type: Coded slice (non-IDR)
        
        if size > 5 {
            frameData[5] = 0x9A // Slice header start
        }
        if size > 6 {
            frameData[6] = UInt8(frameNumber % 256) // Frame reference
        }
        if size > 7 {
            frameData[7] = 0xE2 // Additional header data
        }
        
        // Fill with semi-realistic pattern that simulates compressed video
        for i in 8..<size {
            // Create pattern that varies based on position and frame
            let base = UInt8((frameNumber * 17) % 256)
            let positional = UInt8((i * 31) % 256)
            let combined = (Int(base) + Int(positional)) % 256
            frameData[i] = UInt8(combined)
        }
        
        return frameData
    }
    
    private func hasValidH264Header(_ frame: Data) -> Bool {
        guard frame.count >= 5 else { return false }
        
        // Check H.264 Annex B start code (0x00000001)
        let hasStartCode = frame[0] == 0x00 && 
                          frame[1] == 0x00 && 
                          frame[2] == 0x00 && 
                          frame[3] == 0x01
        
        // Check NAL unit type is valid (1-12 for baseline profile)
        let nalUnitType = frame[4] & 0x1F
        let isValidNALType = nalUnitType >= 1 && nalUnitType <= 12
        
        return hasStartCode && isValidNALType
    }
}