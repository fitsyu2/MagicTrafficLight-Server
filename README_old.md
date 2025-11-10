# MiniTrafficLight Server

A Swift-based Hummingbird server that provides video streaming capabilities for the MiniTrafficLight iOS app.

## Features

- **MJPEG Streaming**: Real-time video streaming using MJPEG format
- **WebSocket Streaming**: Low-latency video streaming via WebSocket connections
- **Individual Frame API**: Get single frames on demand
- **Demo Traffic Scenes**: Generates synthetic traffic camera footage
- **Static Video Serving**: Serves video files (MOV, MP4, etc.)
- **Cross-Origin Support**: CORS enabled for web browser access

## Endpoints

### Health Check
- `GET /health` - Server health status

### Video Streaming
- `GET /stream/mjpeg` - MJPEG video stream (multipart/x-mixed-replace)
- `GET /stream/frame` - Single frame as JPEG
- `WS /stream/websocket` - WebSocket video stream
- `GET /video/**` - Static video file serving

### Demo Content
- `GET /demo/traffic` - Demo traffic camera stream with synthetic scenes

## Usage

### Running the Server

```bash
# Build the server
swift build

# Run with default settings (port 8080)
swift run MiniTrafficLightServer

# Run on custom port
swift run MiniTrafficLightServer --port 3000

# Run on specific hostname
swift run MiniTrafficLightServer --hostname 192.168.1.100 --port 8080

# Enable verbose logging
swift run MiniTrafficLightServer --verbose
```

### iOS App Integration

Update your iOS app's `TeleVisionView` to connect to the server:

```swift
// For MJPEG stream
streamURL = "http://localhost:8080/stream/mjpeg"

// For demo traffic camera
streamURL = "http://localhost:8080/demo/traffic"

// For WebSocket stream
streamURL = "ws://localhost:8080/stream/websocket"

// For video file
streamURL = "http://localhost:8080/video/sample_1080p_30fps.mov"
```

### Network Setup

1. **Local Development**: Use `localhost` or `127.0.0.1`
2. **Same WiFi Network**: Use your Mac's IP address (e.g., `192.168.1.100`)
3. **Remote Access**: Use your public IP with port forwarding

To find your Mac's IP address:
```bash
ifconfig | grep "inet " | grep -v 127.0.0.1
```

## Video Stream Formats

### MJPEG Stream
- **Content-Type**: `multipart/x-mixed-replace`
- **Frame Rate**: 30 FPS (configurable)
- **Format**: Sequential JPEG frames with multipart boundaries
- **Best for**: Real-time streaming with moderate bandwidth

### WebSocket Stream
- **Protocol**: WebSocket binary frames
- **Frame Rate**: 10 FPS (configurable)
- **Format**: Raw JPEG data in binary WebSocket messages
- **Best for**: Low-latency applications, interactive streaming

### Single Frame API
- **Content-Type**: `image/jpeg`
- **Format**: Standard JPEG image
- **Best for**: Periodic updates, thumbnails, snapshots

## Demo Scenes

The demo traffic stream generates synthetic traffic camera footage with:

1. **Day Scene**: Bright daylight with blue sky
2. **Night Scene**: Dark scene with minimal lighting
3. **Rain Scene**: Overcast with rain effects
4. **Busy Scene**: Multiple moving vehicles

Each scene cycles every 4 frames and includes:
- Animated moving vehicles
- Road markings and lanes
- Weather effects
- Time-based animations

## Configuration

### Environment Variables

```bash
export SERVER_PORT=8080
export SERVER_HOST=0.0.0.0
export FRAME_RATE=30
export DEMO_FRAME_RATE=2
```

### Command Line Options

- `--port, -p`: Server port (default: 8080)
- `--hostname, -h`: Bind hostname (default: 0.0.0.0)
- `--verbose, -v`: Enable debug logging

## Development

### Adding New Endpoints

1. Add route to `buildRouter()` function
2. Implement handler in `VideoStreamController`
3. Update iOS app connection URLs

### Custom Video Sources

To add support for real camera feeds:

1. Integrate with AVFoundation for camera capture
2. Add RTSP/RTMP stream parsing
3. Implement video file transcoding

### Performance Tuning

- Adjust frame rates based on network conditions
- Implement adaptive bitrate streaming
- Add frame compression options
- Cache frequently accessed frames

## Troubleshooting

### Common Issues

1. **Connection Refused**: Check if server is running and port is correct
2. **No Video**: Verify the stream URL and endpoint availability
3. **Poor Performance**: Reduce frame rate or image quality
4. **Network Issues**: Check firewall settings and network connectivity

### Debugging

Enable verbose logging:
```bash
swift run MiniTrafficLightServer --verbose
```

Check server endpoints:
```bash
curl http://localhost:8080/health
curl -I http://localhost:8080/stream/frame
```

### iOS App Debug

In `TeleVisionView.swift`, check the stream status and connection logs in the UI.

## Dependencies

- **Hummingbird**: Swift server framework
- **HummingbirdWebSocket**: WebSocket support
- **ArgumentParser**: Command line argument parsing
- **SwiftLog**: Logging framework

## License

Part of the MiniTrafficLight project.