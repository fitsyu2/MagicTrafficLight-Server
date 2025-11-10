# MiniTrafficLight Video Server

A Swift-based video streaming server for the MiniTrafficLight iOS app. Provides MJPEG video streams and synthetic traffic light data for testing the TeleVisionView component.

## Features

- **MJPEG Video Streaming**: Real-time Motion JPEG streams compatible with iOS
- **Demo Traffic Scenes**: Synthetic traffic light scenarios (day, night, rain, busy)
- **Single Frame Serving**: Individual frame capture for testing
- **CORS Support**: Cross-origin requests enabled for web testing
- **Lightweight**: Built with Swift's Network framework, no external dependencies

## Quick Start

### Build and Run

```bash
# Build the server
swift build

# Run with default settings (localhost:8080)
swift run MiniTrafficLightServer

# Run with custom host and port
swift run MiniTrafficLightServer --host 0.0.0.0 --port 8080
```

### Test the Server

```bash
# Test if server is running
curl http://localhost:8080/

# Test MJPEG stream (will show headers)
curl -I http://localhost:8080/stream/mjpeg

# Get a single frame
curl -o frame.jpg http://localhost:8080/frame
```

## API Endpoints

### Root Information
- **URL**: `/`
- **Method**: GET
- **Response**: JSON with available endpoints

### MJPEG Video Stream
- **URL**: `/stream/mjpeg`
- **Method**: GET
- **Content-Type**: `multipart/x-mixed-replace; boundary=frame`
- **Description**: Continuous MJPEG video stream at 10 FPS

### Single Frame
- **URL**: `/frame`
- **Method**: GET
- **Content-Type**: `image/jpeg`
- **Description**: Single frame capture

### Demo Traffic Stream
- **URL**: `/demo/traffic`
- **Method**: GET
- **Content-Type**: `multipart/x-mixed-replace; boundary=frame`
- **Description**: Demo traffic scenarios (day/night/rain/busy) at 5 FPS

## iOS App Integration

### Update TeleVisionView Stream URLs

Replace the hardcoded URLs in your iOS app with the server endpoints:

```swift
// In your TeleVisionView or video streaming component
let serverIP = "10.232.195.184"  // Your Mac's IP address
let mjpegStreamURL = "http://\(serverIP):8080/stream/mjpeg"
let demoTrafficURL = "http://\(serverIP):8080/demo/traffic"
```

### Example Integration

```swift
struct TeleVisionView: View {
    @State private var streamURL = "http://10.232.195.184:8080/stream/mjpeg"
    
    var body: some View {
        AsyncImage(url: URL(string: streamURL)) { image in
            image
                .resizable()
                .aspectRatio(contentMode: .fit)
        } placeholder: {
            ProgressView()
                .frame(width: 320, height: 240)
        }
        .onTapGesture {
            // Switch to demo traffic stream
            streamURL = "http://10.232.195.184:8080/demo/traffic"
        }
    }
}
```

## Network Configuration

### Find Your Mac's IP Address

```bash
# Get local IP address
ifconfig | grep "inet " | grep -v 127.0.0.1

# Or use the network menu in macOS System Preferences
```

### Firewall Configuration

Make sure macOS Firewall allows incoming connections on port 8080:

1. Go to **System Preferences** → **Security & Privacy** → **Firewall**
2. Click **Firewall Options**
3. Add **MiniTrafficLightServer** if prompted
4. Ensure "Block all incoming connections" is **not** checked

## Troubleshooting

### Server Won't Start

```bash
# Check if port is already in use
lsof -i :8080

# Try a different port
swift run MiniTrafficLightServer --port 8081
```

### iOS App Can't Connect

1. Verify server is running:
   ```bash
   curl http://localhost:8080/
   ```

2. Check network connectivity:
   ```bash
   # Test from iOS device network
   curl http://YOUR_MAC_IP:8080/
   ```

3. Ensure both devices are on the same WiFi network

4. Check macOS Firewall settings

### Stream Not Loading in iOS

1. Use `http://` not `https://` (no SSL)
2. Verify the Content-Type is `multipart/x-mixed-replace`
3. Check iOS app logs for network errors
4. Test with a browser first: `http://YOUR_MAC_IP:8080/stream/mjpeg`

## Development

### Project Structure

```
Server/
├── Package.swift                 # Swift Package Manager config
├── Sources/
│   └── MiniTrafficLightServer/
│       └── main.swift           # Server implementation
├── README.md                    # This file
└── run.sh                      # Convenience runner script
```

### Video Frame Generation

The server generates synthetic RGB frames representing traffic scenes:

- **Day Scene**: Blue sky, green landscape, gray road with traffic light
- **Night Scene**: Dark blue sky with streetlight effects
- **Rain Scene**: Gray cloudy sky with rain drop effects  
- **Busy Scene**: Day scene with moving red car animations

### Performance Notes

- **Frame Size**: 320x240 pixels (RGB24)
- **Frame Rate**: 10 FPS for MJPEG, 5 FPS for demo traffic
- **Memory Usage**: ~230KB per frame
- **CPU Usage**: Low (synthetic frame generation)

## Next Steps

1. **Real Video Integration**: Replace synthetic frames with actual camera input
2. **WebSocket Support**: Add WebSocket streaming for better iOS integration
3. **Authentication**: Add basic auth for production use
4. **Recording**: Add ability to save streams to files
5. **Multiple Streams**: Support multiple concurrent client connections

## License

This server is part of the MiniTrafficLight project.