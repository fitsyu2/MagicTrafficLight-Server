# YUV420 File Streaming

This server now supports streaming pre-converted YUV420 files directly, which is more efficient than real-time video conversion.

## How to Convert Videos to YUV420

You can convert your video files to YUV420 format using FFmpeg:

### Basic Conversion
```bash
# Convert any video to YUV420 format
ffmpeg -i input_video.mov -pix_fmt yuv420p -f rawvideo output.yuv

# For specific resolution (recommended for consistency)
ffmpeg -i input_video.mov -s 1920x1080 -pix_fmt yuv420p -f rawvideo sample_1920x1080.yuv
ffmpeg -i input_video.mov -s 640x480 -pix_fmt yuv420p -f rawvideo sample_640x480.yuv
```

### Advanced Options
```bash
# With frame rate control
ffmpeg -i input_video.mov -r 30 -s 1920x1080 -pix_fmt yuv420p -f rawvideo sample_1920x1080.yuv

# Extract specific duration (first 10 seconds)
ffmpeg -i input_video.mov -t 10 -s 1920x1080 -pix_fmt yuv420p -f rawvideo sample_1920x1080.yuv

# From image sequence
ffmpeg -i frame_%04d.png -pix_fmt yuv420p -f rawvideo sample.yuv
```

## File Placement

Place your converted YUV420 file in one of these locations:

1. `./sample.yuv` (same directory as server executable)
2. `./sample_1920x1080.yuv` (automatically detected as 1920x1080)
3. `./sample_640x480.yuv` (automatically detected as 640x480)
4. `/tmp/sample.yuv`

The server will automatically detect and load the first available file on startup.

## Naming Convention

Include resolution in the filename for automatic detection:
- `sample_1920x1080.yuv` → Detected as 1920×1080
- `sample_640x480.yuv` → Detected as 640×480
- `sample.yuv` → Defaults to 1920×1080

## Server Endpoints

- **YUV420 Stream**: `http://localhost:8080/yuv420/stream` - Synthetic frames
- **YUV420 Sample**: `http://localhost:8080/yuv420/sample` - From your YUV file
- **Root Info**: `http://localhost:8080/` - Server status and endpoints

## YUV420 Format

The server streams YUV420 data with this binary format:
```
[4 bytes: width (big-endian)]
[4 bytes: height (big-endian)]
[4 bytes: Y plane size (big-endian)]
[4 bytes: U plane size (big-endian)]
[4 bytes: V plane size (big-endian)]
[Y plane data]
[U plane data]
[V plane data]
```

## File Format Details

YUV420 files contain raw pixel data:
- **Y plane**: Full resolution (width × height bytes)
- **U plane**: Quarter resolution ((width/2) × (height/2) bytes)
- **V plane**: Quarter resolution ((width/2) × (height/2) bytes)

Total file size = width × height × 1.5 bytes per frame

## Testing Your Setup

1. Convert a video: `ffmpeg -i test.mov -s 640x480 -pix_fmt yuv420p -f rawvideo sample_640x480.yuv`
2. Place file in server directory
3. Start server: `./MiniTrafficLightServer --port 8080`
4. Check logs for "📹 Loaded YUV420 file"
5. Test endpoint: `curl http://localhost:8080/yuv420/sample`

## iOS Client

The iOS app's TeleVisionView is already configured to parse this YUV420 streaming format and convert it to CVPixelBuffer for display.