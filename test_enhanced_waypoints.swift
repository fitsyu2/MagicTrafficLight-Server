#!/usr/bin/env swift

import Foundation

// Test data with enhanced waypoint structure (simulating iOS polyline extraction)
let enhancedWaypointTestData: [String: Any] = [
    "type": "help_request",
    "data": [
        "from": "Enhanced Waypoint Test User",
        "message": "Testing enhanced waypoint data with polyline coordinates",
        "location": [
            "latitude": 37.7749,
            "longitude": -122.4194,
            "accuracy": 3.0,
            "timestamp": "2025-11-12T03:30:00Z"
        ],
        "route": [
            "isNavigating": true,
            "currentStepIndex": 0,
            "totalSteps": 2,
            "remainingDistance": 850.0,
            "estimatedTimeRemaining": 240.0,
            "destination": [
                "name": "Union Square",
                "latitude": 37.787994,
                "longitude": -122.407437,
                "address": "333 Post St, San Francisco, CA"
            ],
            "waypoints": [
                // Step 1 - multiple coordinates from polyline
                [
                    "stepIndex": 0,
                    "coordinateIndex": 0,
                    "latitude": 37.7749,
                    "longitude": -122.4194,
                    "instructions": "Head north on Market St",
                    "distance": 350.0,
                    "isCurrentStep": true,
                    "isFirstCoordinateInStep": true
                ],
                [
                    "stepIndex": 0,
                    "coordinateIndex": 1,
                    "latitude": 37.7753,
                    "longitude": -122.4193,
                    "instructions": "Head north on Market St",
                    "distance": 350.0,
                    "isCurrentStep": true,
                    "isFirstCoordinateInStep": false
                ],
                [
                    "stepIndex": 0,
                    "coordinateIndex": 2,
                    "latitude": 37.7757,
                    "longitude": -122.4191,
                    "instructions": "Head north on Market St",
                    "distance": 350.0,
                    "isCurrentStep": true,
                    "isFirstCoordinateInStep": false
                ],
                [
                    "stepIndex": 0,
                    "coordinateIndex": 3,
                    "latitude": 37.7761,
                    "longitude": -122.4189,
                    "instructions": "Head north on Market St",
                    "distance": 350.0,
                    "isCurrentStep": true,
                    "isFirstCoordinateInStep": false
                ],
                // Step 2 - multiple coordinates from polyline
                [
                    "stepIndex": 1,
                    "coordinateIndex": 0,
                    "latitude": 37.7765,
                    "longitude": -122.4187,
                    "instructions": "Turn right onto Powell St",
                    "distance": 500.0,
                    "isCurrentStep": false,
                    "isFirstCoordinateInStep": true
                ],
                [
                    "stepIndex": 1,
                    "coordinateIndex": 1,
                    "latitude": 37.7769,
                    "longitude": -122.4185,
                    "instructions": "Turn right onto Powell St",
                    "distance": 500.0,
                    "isCurrentStep": false,
                    "isFirstCoordinateInStep": false
                ],
                [
                    "stepIndex": 1,
                    "coordinateIndex": 2,
                    "latitude": 37.7773,
                    "longitude": -122.4183,
                    "instructions": "Turn right onto Powell St",
                    "distance": 500.0,
                    "isCurrentStep": false,
                    "isFirstCoordinateInStep": false
                ],
                [
                    "stepIndex": 1,
                    "coordinateIndex": 3,
                    "latitude": 37.7777,
                    "longitude": -122.4181,
                    "instructions": "Turn right onto Powell St",
                    "distance": 500.0,
                    "isCurrentStep": false,
                    "isFirstCoordinateInStep": false
                ],
                [
                    "stepIndex": 1,
                    "coordinateIndex": 4,
                    "latitude": 37.7880,
                    "longitude": -122.4074,
                    "instructions": "Turn right onto Powell St",
                    "distance": 500.0,
                    "isCurrentStep": false,
                    "isFirstCoordinateInStep": false
                ]
            ]
        ]
    ]
]

print("🧪 Enhanced Waypoint Test Data")
print("================================")

if let data = enhancedWaypointTestData["data"] as? [String: Any],
   let route = data["route"] as? [String: Any],
   let waypoints = route["waypoints"] as? [[String: Any]] {
    
    print("📊 Total waypoint coordinates: \(waypoints.count)")
    print("📍 Route steps analysis:")
    
    // Group waypoints by step
    let groupedByStep = Dictionary(grouping: waypoints) { waypoint in
        waypoint["stepIndex"] as? Int ?? -1
    }
    
    for stepIndex in groupedByStep.keys.sorted() {
        if let stepWaypoints = groupedByStep[stepIndex] {
            let firstWaypoint = stepWaypoints.first!
            let instructions = firstWaypoint["instructions"] as? String ?? "Unknown"
            print("   Step \(stepIndex + 1): \(instructions)")
            print("     - Coordinates in polyline: \(stepWaypoints.count)")
            print("     - First coordinate: (\(firstWaypoint["latitude"]!), \(firstWaypoint["longitude"]!))")
            if let lastWaypoint = stepWaypoints.last {
                print("     - Last coordinate: (\(lastWaypoint["latitude"]!), \(lastWaypoint["longitude"]!))")
            }
        }
    }
}

print("\n💡 This demonstrates the enhanced waypoint structure:")
print("   • Each polyline coordinate is now a separate waypoint")
print("   • stepIndex groups waypoints by route step") 
print("   • coordinateIndex shows position within step polyline")
print("   • isFirstCoordinateInStep helps identify step boundaries")
print("   • Helpers now receive ALL coordinates shown on the iOS map")