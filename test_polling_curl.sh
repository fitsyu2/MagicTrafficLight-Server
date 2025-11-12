#!/bin/bash
# Simple bash test for iOS polling endpoint using curl

echo "🧪 Testing iOS Polling Endpoint with curl"
echo "=========================================="

BASE_URL="http://localhost:8080"

# Test 1: Poll when no frame exists (should get 404)
echo -e "\n📱 Test 1: Polling without any frames (expect 404)"
response=$(curl -s -w "\nSTATUS:%{http_code}" "$BASE_URL/api/android/frame/latest")
echo "Response: $response"

# Test 2: Upload a test frame first
echo -e "\n📱 Test 2: Upload a test frame via Android endpoint"

# Create a small test RGBA frame (10x10 = 400 bytes)
test_file="/tmp/test_rgba_frame.bin"
dd if=/dev/urandom of="$test_file" bs=400 count=1 2>/dev/null

upload_response=$(curl -s -w "\nSTATUS:%{http_code}" \
    -X POST \
    -H "Content-Type: application/octet-stream" \
    -H "X-Frame-Width: 10" \
    -H "X-Frame-Height: 10" \
    -H "X-Frame-Format: RGBA_8888" \
    --data-binary "@$test_file" \
    "$BASE_URL/api/android/frame")

echo "Upload Response: $upload_response"

# Test 3: Now poll for the frame (should get 200 with frame data)
echo -e "\n📱 Test 3: Poll for the uploaded frame (expect 200)"

poll_response=$(curl -s -w "\nSTATUS:%{http_code}" \
    -D /tmp/poll_headers.txt \
    "$BASE_URL/api/android/frame/latest" \
    -o /tmp/polled_frame.bin)

echo "Poll Response: $poll_response"
echo -e "\nResponse Headers:"
cat /tmp/poll_headers.txt

# Check file size
if [ -f /tmp/polled_frame.bin ]; then
    frame_size=$(wc -c < /tmp/polled_frame.bin)
    echo -e "\nPolled frame size: $frame_size bytes"
    
    # Compare with original
    original_size=$(wc -c < "$test_file")
    echo "Original frame size: $original_size bytes"
    
    if [ "$frame_size" -eq "$original_size" ]; then
        echo "✅ Frame sizes match!"
    else
        echo "❌ Frame size mismatch"
    fi
fi

# Test 4: Multiple rapid polls (should get same frame)
echo -e "\n📱 Test 4: Rapid polling (should get consistent results)"
for i in {1..3}; do
    echo "  Poll $i:"
    rapid_response=$(curl -s -w " STATUS:%{http_code}" \
        -H "X-Frame-Width" \
        "$BASE_URL/api/android/frame/latest" \
        -o "/tmp/rapid_$i.bin")
    echo "    $rapid_response"
    
    if [ -f "/tmp/rapid_$i.bin" ]; then
        size=$(wc -c < "/tmp/rapid_$i.bin")
        echo "    Frame size: $size bytes"
    fi
done

# Cleanup
rm -f /tmp/test_rgba_frame.bin /tmp/polled_frame.bin /tmp/poll_headers.txt /tmp/rapid_*.bin

echo -e "\n🎉 Test complete!"