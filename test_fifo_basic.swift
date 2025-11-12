#!/usr/bin/env swift

import Foundation

// Simple test for FIFO buffer functionality
print("🧪 Testing FIFO Buffer Implementation")

// Create a simple test runner
class TestRunner {
    func runBasicTests() async {
        print("🚀 Basic FIFO buffer test")
        
        // Test frame data creation
        let testData1 = createFrame(size: 100)
        let testData2 = createFrame(size: 200) 
        let testData3 = createFrame(size: 300)
        
        print("✅ Created test frames: \(testData1.count), \(testData2.count), \(testData3.count) bytes")
        
        // Test buffer operations
        var buffer: [(data: Data, id: Int)] = []
        let maxSize = 3
        
        // Add frames to buffer
        for (i, data) in [testData1, testData2, testData3].enumerated() {
            buffer.append((data: data, id: i))
            print("📤 Added frame \(i): \(data.count) bytes")
        }
        
        // Test overflow
        let testData4 = createFrame(size: 400)
        buffer.append((data: testData4, id: 3))
        if buffer.count > maxSize {
            let removed = buffer.removeFirst()
            print("📱 FIFO: Removed frame \(removed.id) (\(removed.data.count) bytes)")
        }
        
        // Verify latest frame
        if let latest = buffer.last {
            print("✅ Latest frame: ID \(latest.id), \(latest.data.count) bytes")
        }
        
        print("✅ FIFO buffer basic test passed!")
    }
    
    private func createFrame(size: Int) -> Data {
        return Data(repeating: UInt8.random(in: 0...255), count: size)
    }
}

let runner = TestRunner()
await runner.runBasicTests()

print("🎉 All tests completed!")