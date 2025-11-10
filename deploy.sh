#!/bin/bash

# MiniTrafficLight Server Railway Deployment Script

echo "🚄 Starting Railway deployment for MiniTrafficLight Server..."

# Check if Railway CLI is installed
if ! command -v railway &> /dev/null; then
    echo "❌ Railway CLI not found. Installing..."
    npm install -g @railway/cli
fi

# Check if logged in
if ! railway whoami &> /dev/null; then
    echo "🔐 Please login to Railway first:"
    echo "railway login"
    exit 1
fi

# Initialize project if not already done
if [ ! -f ".railway/config.json" ]; then
    echo "🎯 Initializing Railway project..."
    railway init
fi

# Build and deploy
echo "🚀 Deploying to Railway..."
railway up

# Get deployment URL
echo "🌐 Getting deployment URL..."
railway domain

echo "✅ Deployment complete!"
echo ""
echo "📋 Next steps:"
echo "1. Copy the Railway URL from above"
echo "2. Update the iOS app TeleVisionView.swift if needed"
echo "3. Test the connection from the iOS app"
echo ""
echo "🔗 Available endpoints:"
echo "• Demo traffic: https://your-url.railway.app/demo/traffic"
echo "• MJPEG stream: https://your-url.railway.app/stream/mjpeg"
echo "• Single frame: https://your-url.railway.app/frame"
echo "• Server info: https://your-url.railway.app/"