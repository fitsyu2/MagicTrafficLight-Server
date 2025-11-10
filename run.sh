#!/bin/bash

# MiniTrafficLight Server Runner Script

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default values
PORT=8080
HOST="0.0.0.0"
VERBOSE=false
BUILD=true

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to show usage
show_usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -p, --port PORT        Server port (default: 8080)"
    echo "  -h, --host HOST        Bind hostname (default: 0.0.0.0)"
    echo "  -v, --verbose          Enable verbose logging"
    echo "  --no-build             Skip building the server"
    echo "  --help                 Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                                    # Run with defaults"
    echo "  $0 -p 3000                          # Run on port 3000"
    echo "  $0 -h 192.168.1.100 -p 8080        # Specific host and port"
    echo "  $0 --verbose                         # Enable debug logging"
    echo "  $0 --no-build                       # Skip build step"
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -p|--port)
            PORT="$2"
            shift 2
            ;;
        -h|--host)
            HOST="$2"
            shift 2
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        --no-build)
            BUILD=false
            shift
            ;;
        --help)
            show_usage
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            show_usage
            exit 1
            ;;
    esac
done

print_status "Starting MiniTrafficLight Server"
print_status "Port: $PORT"
print_status "Host: $HOST"
print_status "Verbose: $VERBOSE"

# Check if we're in the right directory
if [ ! -f "Package.swift" ]; then
    print_error "Package.swift not found. Make sure you're in the Server directory."
    exit 1
fi

# Build the server if requested
if [ "$BUILD" = true ]; then
    print_status "Building server..."
    
    if swift build; then
        print_success "Build completed successfully"
    else
        print_error "Build failed"
        exit 1
    fi
else
    print_warning "Skipping build step"
fi

# Check if video files exist
if [ -f "sample_1080p_30fps.mov" ]; then
    print_success "Found video file: sample_1080p_30fps.mov"
else
    print_warning "Video file not found. Only demo streams will be available."
fi

# Get local IP address for convenience
LOCAL_IP=$(ifconfig | grep "inet " | grep -v 127.0.0.1 | head -1 | awk '{print $2}')
if [ ! -z "$LOCAL_IP" ]; then
    print_status "Local IP address: $LOCAL_IP"
    print_status "iOS app can connect to: http://$LOCAL_IP:$PORT/stream/mjpeg"
fi

# Prepare command arguments
ARGS=("--hostname" "$HOST" "--port" "$PORT")
if [ "$VERBOSE" = true ]; then
    ARGS+=("--verbose")
fi

print_status "Starting server with arguments: ${ARGS[*]}"
print_status "Available endpoints:"
echo "  • Health check: http://$HOST:$PORT/health"
echo "  • MJPEG stream: http://$HOST:$PORT/stream/mjpeg"
echo "  • Demo traffic: http://$HOST:$PORT/demo/traffic"
echo "  • WebSocket stream: ws://$HOST:$PORT/stream/websocket"
echo "  • Single frame: http://$HOST:$PORT/stream/frame"
if [ -f "sample_1080p_30fps.mov" ]; then
    echo "  • Video file: http://$HOST:$PORT/video/sample_1080p_30fps.mov"
fi
echo ""
print_status "Press Ctrl+C to stop the server"
echo ""

# Run the server
swift run MiniTrafficLightServer "${ARGS[@]}"