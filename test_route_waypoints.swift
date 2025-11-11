#!/usr/bin/env swift

import Foundation

// Test the enhanced help request with route waypoints
func testEnhancedHelpRequest() {
    print("🧪 Testing Enhanced Help Request with Route Waypoints")
    print(String(repeating: "=", count: 60))
    
    // Simulate iOS help request with navigation data
    let helpRequestWithRoute: [String: Any] = [
        "type": "help_request",
        "data": [
            "from": "test-ios-user-123",
            "message": "Help needed - stuck at traffic light with navigation active",
            "location": [
                "latitude": 37.7749,
                "longitude": -122.4194,
                "accuracy": 5.0,
                "timestamp": "2025-11-11T22:15:00Z"
            ],
            "route": [
                "isNavigating": true,
                "currentStepIndex": 2,
                "totalSteps": 5,
                "remainingDistance": 1200.0,
                "estimatedTimeRemaining": 180.0,
                "waypoints": [
                    [
                        "stepIndex": 0,
                        "latitude": 37.7749,
                        "longitude": -122.4194,
                        "instructions": "Head north on Market St",
                        "distance": 250.0,
                        "isCurrentStep": false
                    ],
                    [
                        "stepIndex": 1,
                        "latitude": 37.7760,
                        "longitude": -122.4180,
                        "instructions": "Turn right onto Van Ness Ave",
                        "distance": 400.0,
                        "isCurrentStep": false
                    ],
                    [
                        "stepIndex": 2,
                        "latitude": 37.7790,
                        "longitude": -122.4210,
                        "instructions": "Continue straight through traffic light",
                        "distance": 300.0,
                        "isCurrentStep": true
                    ],
                    [
                        "stepIndex": 3,
                        "latitude": 37.7820,
                        "longitude": -122.4240,
                        "instructions": "Turn left onto Golden Gate Ave",
                        "distance": 150.0,
                        "isCurrentStep": false
                    ],
                    [
                        "stepIndex": 4,
                        "latitude": 37.7830,
                        "longitude": -122.4250,
                        "instructions": "Arrive at destination",
                        "distance": 100.0,
                        "isCurrentStep": false
                    ]
                ],
                "destination": [
                    "name": "Golden Gate Park",
                    "latitude": 37.7830,
                    "longitude": -122.4250,
                    "address": "Golden Gate Park, San Francisco, CA"
                ]
            ],
            "deviceInfo": [
                "model": "iPhone 15 Pro",
                "systemVersion": "17.0",
                "appVersion": "1.0.0"
            ]
        ]
    ]
    
    // Convert to JSON
    do {
        let jsonData = try JSONSerialization.data(withJSONObject: helpRequestWithRoute, options: .prettyPrinted)
        let jsonString = String(data: jsonData, encoding: .utf8)!
        
        print("📤 Sample Enhanced Help Request JSON:")
        print(jsonString)
        print()
        print("🔍 This request includes:")
        print("  📍 Precise location with GPS accuracy")
        print("  🗺️ Complete navigation route with 5 waypoints") 
        print("  🚦 Current step: 'Continue straight through traffic light'")
        print("  🎯 Destination: Golden Gate Park")
        print("  📱 Device info: iPhone 15 Pro iOS 17.0")
        print("  ⏱️ Estimated time remaining: 3 minutes")
        print("  📏 Remaining distance: 1200 meters")
        print()
        print("✅ This enhanced data helps traffic controllers provide:")
        print("  • Context-aware assistance")
        print("  • Route-specific traffic light timing")
        print("  • Better understanding of user's destination")
        print("  • Device-specific optimizations")
        
    } catch {
        print("❌ Failed to create JSON: \(error)")
    }
}

// Run the test
testEnhancedHelpRequest()