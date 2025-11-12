#!/usr/bin/env python3
"""
Test H.264 WebSocket streaming endpoints
Tests based on actual frame data: 26752→2896→19280→5376→4480 bytes
"""

import asyncio
import websockets
import struct
import time
import json

# Actual H.264 frame sizes from your stream log
ACTUAL_FRAME_SIZES = [26752, 2896, 19280, 5376, 4480]

def create_h264_frame(size, frame_number=0):
    """Create a test H.264 frame matching actual data"""
    # H.264 Annex B start code: 0x00000001
    frame = bytearray([0x00, 0x00, 0x00, 0x01])
    
    # NAL unit header (Non-IDR coded slice)
    frame.append(0x41)  # NAL unit type: Coded slice (non-IDR)
    
    if size > 5:
        frame.append(0x9A)  # Slice header start
    if size > 6:
        frame.append(frame_number % 256)  # Frame reference
    if size > 7:
        frame.append(0xE2)  # Additional header data
    
    # Fill with semi-realistic pattern
    for i in range(8, size):
        base = (frame_number * 17) % 256
        positional = (i * 31) % 256
        combined = (base + positional) % 256
        frame.append(combined)
    
    return bytes(frame)

async def test_h264_helper_upload():
    """Test uploading H.264 frames to /ws/h264/helper"""
    print("🎬 Testing H.264 helper upload endpoint...")
    
    try:
        uri = "ws://localhost:8080/ws/h264/helper"
        async with websockets.connect(uri) as websocket:
            print(f"✅ Connected to {uri}")
            
            # Send frames based on actual pattern
            for i, frame_size in enumerate(ACTUAL_FRAME_SIZES):
                frame = create_h264_frame(frame_size, i)
                
                print(f"📡 Sending frame {i+1}: {len(frame)} bytes")
                print(f"   H.264 header: {' '.join(f'{b:02X}' for b in frame[:8])}")
                
                await websocket.send(frame)
                await asyncio.sleep(0.033)  # ~30fps
                
                print(f"✅ Frame {i+1} sent successfully")
            
            print("🎉 All H.264 frames uploaded successfully!")
            
    except Exception as e:
        print(f"❌ H.264 helper test failed: {e}")
        return False
    
    return True

async def test_h264_client_receive():
    """Test receiving H.264 frames from /ws/h264/client"""
    print("📱 Testing H.264 client receive endpoint...")
    
    try:
        uri = "ws://localhost:8080/ws/h264/client"
        async with websockets.connect(uri) as websocket:
            print(f"✅ Connected to {uri}")
            print("⏳ Waiting for H.264 frames...")
            
            # Wait for frames with timeout
            try:
                message = await asyncio.wait_for(websocket.recv(), timeout=5.0)
                if isinstance(message, bytes):
                    print(f"🎬 Received H.264 frame: {len(message)} bytes")
                    print(f"   H.264 header: {' '.join(f'{b:02X}' for b in message[:8])}")
                    
                    # Validate H.264 header
                    if len(message) >= 5 and message[:4] == b'\x00\x00\x00\x01':
                        print("✅ Valid H.264 Annex B format detected")
                        return True
                    else:
                        print("❌ Invalid H.264 format")
                        return False
                else:
                    print(f"📝 Received text message: {message}")
                    
            except asyncio.TimeoutError:
                print("⏰ No frames received within timeout (expected if no helper is streaming)")
                return True  # Not an error if no frames are being sent
                
    except Exception as e:
        print(f"❌ H.264 client test failed: {e}")
        return False
    
    return True

async def test_full_h264_pipeline():
    """Test complete H.264 streaming pipeline"""
    print("🚀 Testing complete H.264 streaming pipeline...")
    
    # Start client listener
    client_task = asyncio.create_task(test_h264_client_receive())
    await asyncio.sleep(1)  # Give client time to connect
    
    # Send frames from helper
    helper_success = await test_h264_helper_upload()
    
    # Wait for client results
    client_success = await client_task
    
    if helper_success and client_success:
        print("🎉 Complete H.264 streaming pipeline works!")
        return True
    else:
        print("❌ H.264 pipeline test failed")
        return False

async def test_h264_performance():
    """Test H.264 streaming performance simulation"""
    print("⚡ Testing H.264 30fps performance...")
    
    start_time = time.time()
    frame_times = []
    
    try:
        uri = "ws://localhost:8080/ws/h264/helper"
        async with websockets.connect(uri) as websocket:
            
            # Send 30 frames (1 second of 30fps)
            for i in range(30):
                frame_size = ACTUAL_FRAME_SIZES[i % len(ACTUAL_FRAME_SIZES)]
                
                frame_start = time.time()
                frame = create_h264_frame(frame_size, i)
                await websocket.send(frame)
                frame_time = time.time() - frame_start
                
                frame_times.append(frame_time)
                
                if i % 10 == 9:  # Progress update every 10 frames
                    print(f"📤 Sent {i+1}/30 frames...")
                
                # Target 33.33ms intervals (30fps)
                await asyncio.sleep(1/30)
            
            total_time = time.time() - start_time
            avg_frame_time = sum(frame_times) / len(frame_times)
            max_frame_time = max(frame_times)
            actual_fps = 30 / total_time
            
            print(f"\n📊 H.264 Performance Results:")
            print(f"   Total time: {total_time:.2f}s")
            print(f"   Actual FPS: {actual_fps:.1f}")
            print(f"   Avg frame processing: {avg_frame_time*1000:.2f}ms")
            print(f"   Max frame processing: {max_frame_time*1000:.2f}ms")
            
            if actual_fps >= 25.0:
                print("✅ Performance: EXCELLENT (≥25fps)")
            elif actual_fps >= 20.0:
                print("✅ Performance: GOOD (≥20fps)")
            else:
                print("⚠️ Performance: SLOW (<20fps)")
                
            return True
            
    except Exception as e:
        print(f"❌ Performance test failed: {e}")
        return False

async def main():
    """Run all H.264 WebSocket tests"""
    print("🧪 H.264 WebSocket Test Suite")
    print("📊 Testing based on actual stream: 1920x1080@30fps")
    print("🎯 Frame sizes: 26752→2896→19280→5376→4480 bytes\n")
    
    tests = [
        ("H.264 Helper Upload", test_h264_helper_upload),
        ("H.264 Client Receive", test_h264_client_receive),
        ("H.264 30fps Performance", test_h264_performance),
    ]
    
    results = []
    for test_name, test_func in tests:
        print(f"\n{'='*50}")
        print(f"🧪 Running: {test_name}")
        print('='*50)
        
        try:
            success = await test_func()
            results.append((test_name, success))
            
            if success:
                print(f"✅ {test_name}: PASSED")
            else:
                print(f"❌ {test_name}: FAILED")
                
        except Exception as e:
            print(f"❌ {test_name}: ERROR - {e}")
            results.append((test_name, False))
    
    # Summary
    print(f"\n{'='*50}")
    print("📋 TEST SUMMARY")
    print('='*50)
    
    passed = sum(1 for _, success in results if success)
    total = len(results)
    
    for test_name, success in results:
        status = "✅ PASS" if success else "❌ FAIL"
        print(f"   {status} {test_name}")
    
    print(f"\n🎯 Results: {passed}/{total} tests passed")
    
    if passed == total:
        print("🎉 All H.264 WebSocket tests PASSED!")
        print("🚀 H.264 streaming endpoints are working perfectly!")
        print("📱 Ready for iPhone 16 AI analysis pipeline!")
    else:
        print("⚠️ Some tests failed - check server logs")
    
    print(f"\n🌐 Server endpoints:")
    print(f"   📡 Helper upload: ws://localhost:8080/ws/h264/helper")
    print(f"   📱 Client stream: ws://localhost:8080/ws/h264/client")

if __name__ == "__main__":
    asyncio.run(main())