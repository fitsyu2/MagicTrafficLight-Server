# Deploy MiniTrafficLight Server to Railway

## Prerequisites
1. Install Railway CLI: `npm install -g @railway/cli`
2. Login to Railway: `railway login`

## Deployment Steps

1. Navigate to the server directory:
   ```bash
   cd /Users/fitrahsyuhada/Projects/MiniTrafficLight/Server
   ```

2. Initialize Railway project:
   ```bash
   railway init
   ```

3. Deploy to Railway:
   ```bash
   railway up
   ```

4. Get your deployment URL:
   ```bash
   railway domain
   ```

## After Deployment

1. Copy the Railway URL (e.g., `https://your-app-name.railway.app`)
2. Update the iOS app's TeleVisionView.swift with the Railway URL
3. Replace localhost URLs with your Railway deployment URL

## Endpoints on Railway
- Root info: `https://your-railway-url.railway.app/`
- MJPEG stream: `https://your-railway-url.railway.app/stream/mjpeg`
- Single frame: `https://your-railway-url.railway.app/frame`
- Demo traffic: `https://your-railway-url.railway.app/demo/traffic`

## Configuration
The server automatically detects Railway's PORT environment variable and binds to 0.0.0.0 for external access.