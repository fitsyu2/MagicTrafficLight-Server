# Use Swift official image for runtime (includes Swift libraries)
FROM swift:5.10-jammy

# Set working directory
WORKDIR /app

# Copy package files first for dependency caching
COPY Package.swift ./

# Resolve dependencies
RUN swift package resolve

# Copy source code and tests
COPY Sources ./Sources
COPY Tests ./Tests

# Build the application in release mode
RUN swift build --configuration release

# Expose port (Railway will set PORT env var)
EXPOSE 8080

# Run the server with environment-based port
CMD ["./.build/release/MiniTrafficLightServer"]