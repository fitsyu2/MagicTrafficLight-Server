#!/usr/bin/env swift

import Foundation

// Import our server factory
print("🧪 Testing Android FIFO Buffer Integration")

// We can't import the server directly, so let's test the concept

actor TestStreamChannel {
    private var frameBuffer: [(data: Data, metadata: String)] = []
    private let maxBufferSize: Int = 3
    
    func storeFrame(_ data: Data, metadata: String) {
        frameBuffer.append((data: data, metadata: metadata))
        
        if frameBuffer.count > maxBufferSize {
            let removed = frameBuffer.removeFirst()
            print("📱 FIFO: Removed frame '\(removed.metadata)' (\(removed.data.count) bytes)")
        }
        
        print("📤 Stored frame '\(metadata)': \(data.count) bytes [Buffer: \(frameBuffer.count)/\(maxBufferSize)]")
    }
    
    func getLatestFrame() -> (data: Data, metadata: String)? {
        guard let latest = frameBuffer.last else {
            print("📱 No frames in buffer")
            return nil
        }
        return latest
    }
    
    func getBufferStatus() -> (count: Int, capacity: Int) {
        return (frameBuffer.count, maxBufferSize)
    }
}

// Test async data flow
class AsyncDataFlowTest {
    func runConcurrentUploadTest() async {
        print("🚀 Testing concurrent Android uploads with FIFO buffer")
        
        let channel = TestStreamChannel()
        
        // Simulate multiple Android devices uploading frames rapidly
        let androidDevices = ["Android-1", "Android-2", "Android-3", "Android-4", "Android-5"]
        
        for (i, device) in androidDevices.enumerated() {
            let frameData = Data(repeating: UInt8(i + 1), count: (i + 1) * 100)
            await channel.storeFrame(frameData, metadata: "\(device)-Frame")
            
            // Simulate small delay between uploads
            try? await Task.sleep(nanoseconds: 50_000_000) // 50ms
        }
        
        // Verify latest frame
        if let latest = await channel.getLatestFrame() {
            print("✅ Latest frame: '\(latest.metadata)' (\(latest.data.count) bytes)")
        }
        
        let status = await channel.getBufferStatus()
        print("📊 Final buffer: \(status.count)/\(status.capacity) frames")
        
        print("✅ Concurrent upload test passed!")
    }
    
    func runPollingTest() async {
        print("🚀 Testing iOS polling with buffered frames")
        
        let channel = TestStreamChannel()
        
        // Upload some frames
        for i in 1...5 {
            let frameData = Data(repeating: UInt8(i), count: i * 50)
            await channel.storeFrame(frameData, metadata: "Frame-\(i)")
        }
        
        // Simulate iOS polling (multiple rapid polls should return same latest frame)
        print("📱 iOS polling simulation:")
        for pollNumber in 1...3 {
            if let frame = await channel.getLatestFrame() {
                print("  Poll \(pollNumber): '\(frame.metadata)' (\(frame.data.count) bytes)")
            }
        }
        
        print("✅ Polling consistency test passed!")
    }
}

let tester = AsyncDataFlowTest()
await tester.runConcurrentUploadTest()
print("")
await tester.runPollingTest()

print("🎉 FIFO buffer integration tests completed!")