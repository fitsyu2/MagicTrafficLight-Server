#!/usr/bin/env python3
"""
Test script for the new iOS polling endpoint /api/android/frame/latest
This script tests the complete flow: Android upload → iOS polling
"""

import requests
import struct
import random
import time
from typing import Tuple

def generate_rgba_frame(width: int = 1920, height: int = 1080) -> bytes:
    """Generate a test RGBA_8888 frame with random colors"""
    frame_size = width * height * 4  # 4 bytes per pixel for RGBA
    frame = bytearray()
    
    # Generate random RGBA pixels
    for _ in range(width * height):
        r = random.randint(0, 255)
        g = random.randint(0, 255) 
        b = random.randint(0, 255)
        a = 255  # Full opacity
        frame.extend([r, g, b, a])
    
    return bytes(frame)

def test_android_upload(base_url: str, frame_data: bytes, width: int, height: int) -> bool:
    """Upload an RGBA frame via Android endpoint"""
    url = f"{base_url}/api/android/frame"
    
    headers = {
        'Content-Type': 'application/octet-stream',
        'X-Frame-Width': str(width),
        'X-Frame-Height': str(height),
        'X-Frame-Format': 'RGBA_8888'
    }
    
    try:
        response = requests.post(url, data=frame_data, headers=headers, timeout=10)
        if response.status_code == 200:
            result = response.json()
            print(f"✓ Android upload successful: {result['message']}")
            print(f"  Frame size: {result['frameSize']} bytes")
            print(f"  Broadcast to: {result['clientCount']} clients")
            return True
        else:
            print(f"✗ Android upload failed: {response.status_code}")
            print(f"  Response: {response.text}")
            return False
    except Exception as e:
        print(f"✗ Android upload error: {e}")
        return False

def test_ios_polling(base_url: str) -> Tuple[bool, dict]:
    """Poll for the latest frame via iOS endpoint"""
    url = f"{base_url}/api/android/frame/latest"
    
    try:
        response = requests.get(url, timeout=10)
        
        if response.status_code == 200:
            # Check headers
            headers = response.headers
            frame_info = {
                'width': headers.get('X-Frame-Width'),
                'height': headers.get('X-Frame-Height'), 
                'format': headers.get('X-Frame-Format'),
                'timestamp': headers.get('X-Frame-Timestamp'),
                'frame_size': headers.get('X-Frame-Size'),
                'content_type': headers.get('Content-Type'),
                'body_size': len(response.content)
            }
            
            print(f"✓ iOS polling successful:")
            print(f"  Width: {frame_info['width']}")
            print(f"  Height: {frame_info['height']}")
            print(f"  Format: {frame_info['format']}")
            print(f"  Timestamp: {frame_info['timestamp']}")
            print(f"  Expected size: {frame_info['frame_size']}")
            print(f"  Actual size: {frame_info['body_size']}")
            print(f"  Content-Type: {frame_info['content_type']}")
            
            return True, frame_info
            
        elif response.status_code == 404:
            result = response.json()
            print(f"⚠ No frame available: {result['message']}")
            return False, {}
        else:
            print(f"✗ iOS polling failed: {response.status_code}")
            print(f"  Response: {response.text}")
            return False, {}
            
    except Exception as e:
        print(f"✗ iOS polling error: {e}")
        return False, {}

def test_polling_without_frame(base_url: str) -> bool:
    """Test polling when no frame is available"""
    url = f"{base_url}/api/android/frame/latest"
    
    try:
        response = requests.get(url, timeout=10)
        
        if response.status_code == 404:
            result = response.json()
            expected_fields = ['success', 'message', 'timestamp']
            
            if all(field in result for field in expected_fields):
                print(f"✓ 404 response correct: {result['message']}")
                return True
            else:
                print(f"✗ 404 response missing fields: {result}")
                return False
        else:
            print(f"✗ Expected 404 but got: {response.status_code}")
            return False
            
    except Exception as e:
        print(f"✗ 404 test error: {e}")
        return False

def main():
    """Run comprehensive polling endpoint tests"""
    # Use localhost for testing - change to Railway URL for production testing
    base_url = "http://localhost:8080"
    
    print("🧪 Testing iOS Polling Endpoint for Android Frames")
    print("=" * 60)
    
    # Test 1: Polling when no frame is available
    print("\n📱 Test 1: Polling without any frames")
    test_polling_without_frame(base_url)
    
    # Test 2: Upload frame and then poll
    print("\n📱 Test 2: Upload frame then poll")
    
    # Generate test frame
    width, height = 640, 480
    frame_data = generate_rgba_frame(width, height)
    expected_size = len(frame_data)
    
    print(f"Generated test frame: {width}x{height}, {expected_size} bytes")
    
    # Upload via Android endpoint
    upload_success = test_android_upload(base_url, frame_data, width, height)
    
    if upload_success:
        # Small delay to ensure frame is processed
        time.sleep(0.1)
        
        # Poll via iOS endpoint
        poll_success, frame_info = test_ios_polling(base_url)
        
        if poll_success:
            # Validate frame data
            expected_width = str(width)
            expected_height = str(height)
            expected_format = "RGBA_8888"
            
            validation_passed = True
            
            if frame_info['width'] != expected_width:
                print(f"✗ Width mismatch: expected {expected_width}, got {frame_info['width']}")
                validation_passed = False
                
            if frame_info['height'] != expected_height:
                print(f"✗ Height mismatch: expected {expected_height}, got {frame_info['height']}")
                validation_passed = False
                
            if frame_info['format'] != expected_format:
                print(f"✗ Format mismatch: expected {expected_format}, got {frame_info['format']}")
                validation_passed = False
                
            if frame_info['body_size'] != expected_size:
                print(f"✗ Size mismatch: expected {expected_size}, got {frame_info['body_size']}")
                validation_passed = False
                
            if frame_info['content_type'] != 'application/octet-stream':
                print(f"✗ Content-Type mismatch: expected application/octet-stream, got {frame_info['content_type']}")
                validation_passed = False
                
            if validation_passed:
                print("✅ All validations passed!")
            else:
                print("❌ Some validations failed")
        
    # Test 3: Multiple uploads and polls
    print("\n📱 Test 3: Multiple frame uploads and polls")
    
    for i in range(3):
        print(f"\n  Round {i+1}/3:")
        
        # Upload a new frame
        new_frame = generate_rgba_frame(320, 240)
        upload_ok = test_android_upload(base_url, new_frame, 320, 240)
        
        if upload_ok:
            time.sleep(0.05)
            poll_ok, _ = test_ios_polling(base_url)
            if not poll_ok:
                print(f"    ✗ Poll failed in round {i+1}")
                break
        else:
            print(f"    ✗ Upload failed in round {i+1}")
            break
    
    print("\n🎉 Testing complete!")

if __name__ == "__main__":
    main()