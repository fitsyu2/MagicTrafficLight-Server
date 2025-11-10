# Use Swift official image for runtime (includes Swift libraries)
FROM swift:5.9-jammy

# Install FFmpeg for video processing
RUN apt-get update && apt-get install -y \
    ffmpeg \
    && rm -rf /var/lib/apt/lists/*

# Set working directory
WORKDIR /app

# Copy package files first for dependency caching
COPY Package.swift ./

# Resolve dependencies
RUN swift package resolve

# Copy source code and sample files
COPY Sources ./Sources
COPY sample_640x480.yuv ./

# Build the application in release mode
RUN swift build --configuration release

# Expose port (Railway will set PORT env var)
EXPOSE 8080

# Run the server with environment-based port
CMD ["./.build/release/MiniTrafficLightServer"]