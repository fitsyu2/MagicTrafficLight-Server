import XCTest
@testable import MiniTrafficLightServerLib

final class EnhancedHelpRequestTests: XCTestCase {
    
    func testBasicHelpRequestWithLocationData() async throws {
        // Test help request with location data
        let helpState = HelpState()
        
        let connectionId = "ios-client-with-location"
        let locationData = LocationData(
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-11T22:15:00Z"
        )
        
        let response = await helpState.submitHelpRequest(
            info: "User with location",
            fromConnectionId: connectionId,
            location: locationData
        )
        
        XCTAssertTrue(response.success)
        XCTAssertNotNil(response.requestId)
        XCTAssertEqual(response.message, "Help request submitted successfully")
        
        // Verify the request was stored with location data
        let pendingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(pendingRequests.count, 1)
        
        let request = pendingRequests.first!
        XCTAssertEqual(request.requesterConnectionId, connectionId)
        XCTAssertNotNil(request.location)
        XCTAssertEqual(request.location?.latitude, 37.7749)
        XCTAssertEqual(request.location?.longitude, -122.4194)
        XCTAssertEqual(request.location?.accuracy, 5.0)
        XCTAssertEqual(request.location?.timestamp, "2025-11-11T22:15:00Z")
        
        print("✅ Location data test passed")
    }
    
    func testHelpRequestWithNavigationRoute() async throws {
        // Test help request with complete navigation route
        let helpState = HelpState()
        
        let connectionId = "ios-client-navigating"
        
        // Create route waypoints
        let waypoints = [
            RouteWaypoint(
                stepIndex: 0,
                latitude: 37.7749,
                longitude: -122.4194,
                instructions: "Head north on Market St",
                distance: 250.0,
                isCurrentStep: false
            ),
            RouteWaypoint(
                stepIndex: 1,
                latitude: 37.7760,
                longitude: -122.4180,
                instructions: "Turn right onto Van Ness Ave",
                distance: 400.0,
                isCurrentStep: false
            ),
            RouteWaypoint(
                stepIndex: 2,
                latitude: 37.7790,
                longitude: -122.4210,
                instructions: "Continue straight through traffic light",
                distance: 300.0,
                isCurrentStep: true
            )
        ]
        
        let destination = DestinationData(
            name: "Golden Gate Park",
            latitude: 37.7830,
            longitude: -122.4250,
            address: "Golden Gate Park, San Francisco, CA"
        )
        
        let routeData = RouteData(
            isNavigating: true,
            currentStepIndex: 2,
            totalSteps: 3,
            remainingDistance: 700.0,
            estimatedTimeRemaining: 120.0,
            waypoints: waypoints,
            destination: destination
        )
        
        let response = await helpState.submitHelpRequest(
            info: "User navigating to destination",
            fromConnectionId: connectionId,
            route: routeData
        )
        
        XCTAssertTrue(response.success)
        XCTAssertNotNil(response.requestId)
        
        // Verify the request was stored with route data
        let pendingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(pendingRequests.count, 1)
        
        let request = pendingRequests.first!
        XCTAssertEqual(request.requesterConnectionId, connectionId)
        XCTAssertNotNil(request.route)
        XCTAssertTrue(request.route?.isNavigating ?? false)
        XCTAssertEqual(request.route?.currentStepIndex, 2)
        XCTAssertEqual(request.route?.totalSteps, 3)
        XCTAssertEqual(request.route?.remainingDistance, 700.0)
        XCTAssertEqual(request.route?.estimatedTimeRemaining, 120.0)
        
        // Verify waypoints
        XCTAssertEqual(request.route?.waypoints?.count, 3)
        let currentStep = request.route?.waypoints?.first { $0.isCurrentStep }
        XCTAssertNotNil(currentStep)
        XCTAssertEqual(currentStep?.stepIndex, 2)
        XCTAssertEqual(currentStep?.instructions, "Continue straight through traffic light")
        
        // Verify destination
        XCTAssertEqual(request.route?.destination?.name, "Golden Gate Park")
        XCTAssertEqual(request.route?.destination?.latitude, 37.7830)
        XCTAssertEqual(request.route?.destination?.longitude, -122.4250)
        
        print("✅ Navigation route test passed")
        print("   - Waypoints: \(request.route?.waypoints?.count ?? 0)")
        print("   - Current step: \(currentStep?.instructions ?? "unknown")")
        print("   - Destination: \(request.route?.destination?.name ?? "unknown")")
    }
    
    func testHelpRequestWithDeviceInfo() async throws {
        // Test help request with device information
        let helpState = HelpState()
        
        let connectionId = "ios-client-with-device-info"
        let deviceInfo = DeviceInfo(
            model: "iPhone 15 Pro",
            systemVersion: "17.0",
            appVersion: "1.0.0"
        )
        
        let response = await helpState.submitHelpRequest(
            info: "User with device info",
            fromConnectionId: connectionId,
            deviceInfo: deviceInfo
        )
        
        XCTAssertTrue(response.success)
        XCTAssertNotNil(response.requestId)
        
        // Verify the request was stored with device info
        let pendingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(pendingRequests.count, 1)
        
        let request = pendingRequests.first!
        XCTAssertNotNil(request.deviceInfo)
        XCTAssertEqual(request.deviceInfo?.model, "iPhone 15 Pro")
        XCTAssertEqual(request.deviceInfo?.systemVersion, "17.0")
        XCTAssertEqual(request.deviceInfo?.appVersion, "1.0.0")
        
        print("✅ Device info test passed")
        print("   - Device: \(request.deviceInfo?.model ?? "unknown")")
        print("   - iOS: \(request.deviceInfo?.systemVersion ?? "unknown")")
        print("   - App: \(request.deviceInfo?.appVersion ?? "unknown")")
    }
    
    func testComprehensiveHelpRequestWithAllData() async throws {
        // Test help request with all enhanced data: location, route, device info
        let helpState = HelpState()
        
        let connectionId = "ios-client-comprehensive"
        
        let locationData = LocationData(
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 3.0,
            timestamp: "2025-11-11T22:20:00Z"
        )
        
        let waypoints = [
            RouteWaypoint(
                stepIndex: 0,
                latitude: 37.7749,
                longitude: -122.4194,
                instructions: "Head north on Market St",
                distance: 250.0,
                isCurrentStep: true
            ),
            RouteWaypoint(
                stepIndex: 1,
                latitude: 37.7780,
                longitude: -122.4200,
                instructions: "Turn left onto Golden Gate Ave",
                distance: 500.0,
                isCurrentStep: false
            )
        ]
        
        let destination = DestinationData(
            name: "City Hall",
            latitude: 37.7780,
            longitude: -122.4200,
            address: "1 Dr Carlton B Goodlett Pl, San Francisco, CA 94102"
        )
        
        let routeData = RouteData(
            isNavigating: true,
            currentStepIndex: 0,
            totalSteps: 2,
            remainingDistance: 750.0,
            estimatedTimeRemaining: 180.0,
            waypoints: waypoints,
            destination: destination
        )
        
        let deviceInfo = DeviceInfo(
            model: "iPhone 14 Pro Max",
            systemVersion: "16.5",
            appVersion: "1.2.3"
        )
        
        let customMessage = "Help needed - traffic light malfunction at current location"
        
        let response = await helpState.submitHelpRequest(
            info: "Comprehensive user request",
            fromConnectionId: connectionId,
            location: locationData,
            route: routeData,
            deviceInfo: deviceInfo,
            message: customMessage
        )
        
        XCTAssertTrue(response.success)
        XCTAssertNotNil(response.requestId)
        
        // Verify all data was stored
        let pendingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(pendingRequests.count, 1)
        
        let request = pendingRequests.first!
        
        // Check basic info
        XCTAssertEqual(request.requesterConnectionId, connectionId)
        XCTAssertEqual(request.message, customMessage)
        
        // Check location
        XCTAssertNotNil(request.location)
        XCTAssertEqual(request.location?.accuracy, 3.0)
        
        // Check route
        XCTAssertNotNil(request.route)
        XCTAssertTrue(request.route?.isNavigating ?? false)
        XCTAssertEqual(request.route?.waypoints?.count, 2)
        XCTAssertEqual(request.route?.destination?.name, "City Hall")
        
        // Check device
        XCTAssertNotNil(request.deviceInfo)
        XCTAssertEqual(request.deviceInfo?.model, "iPhone 14 Pro Max")
        
        print("✅ Comprehensive enhanced help request test passed")
        print("   - Location accuracy: \(request.location?.accuracy ?? 0)m")
        print("   - Route waypoints: \(request.route?.waypoints?.count ?? 0)")
        print("   - Navigation active: \(request.route?.isNavigating ?? false)")
        print("   - Device: \(request.deviceInfo?.model ?? "unknown")")
        print("   - Custom message: \(request.message)")
    }
    
    func testEnhancedHelpRequestAcceptanceWithNotification() async throws {
        // Test that enhanced help requests work correctly with the acceptance/notification system
        let helpState = HelpState()
        
        let iosConnectionId = "ios-enhanced-client"
        
        // Create enhanced help request
        let locationData = LocationData(
            latitude: 37.7849,
            longitude: -122.4094,
            accuracy: 2.0,
            timestamp: "2025-11-11T22:25:00Z"
        )
        
        let destination = DestinationData(
            name: "Ferry Building",
            latitude: 37.7956,
            longitude: -122.3934,
            address: "Ferry Building, San Francisco, CA"
        )
        
        let routeData = RouteData(
            isNavigating: true,
            currentStepIndex: 1,
            totalSteps: 3,
            remainingDistance: 850.0,
            estimatedTimeRemaining: 240.0,
            waypoints: [],
            destination: destination
        )
        
        let submitResponse = await helpState.submitHelpRequest(
            info: "Enhanced iOS User: needs traffic help",
            fromConnectionId: iosConnectionId,
            location: locationData,
            route: routeData
        )
        
        XCTAssertTrue(submitResponse.success)
        XCTAssertNotNil(submitResponse.requestId)
        
        // Accept the enhanced help request
        let acceptResponse = await helpState.acceptAnyHelpRequest(helperInfo: "Traffic Controller")
        XCTAssertTrue(acceptResponse.success)
        XCTAssertEqual(acceptResponse.originalRequesterConnectionId, iosConnectionId)
        XCTAssertEqual(acceptResponse.helperInfo, "Traffic Controller")
        
        // Verify the enhanced request was processed correctly
        let pendingAfter = await helpState.getPendingRequests()
        XCTAssertTrue(pendingAfter.isEmpty)
        
        print("✅ Enhanced help request acceptance test passed")
        print("   - Original requester: \(iosConnectionId)")
        print("   - Location provided: (\(locationData.latitude), \(locationData.longitude))")
        print("   - Destination: \(destination.name)")
        print("   - Navigation active: \(routeData.isNavigating)")
        print("   - Accepted by: \(acceptResponse.helperInfo ?? "unknown")")
    }
    
    func testNonNavigatingUserHelpRequest() async throws {
        // Test help request when user is not navigating
        let helpState = HelpState()
        
        let connectionId = "stationary-user"
        let locationData = LocationData(
            latitude: 37.7849,
            longitude: -122.4094,
            accuracy: 8.0,
            timestamp: "2025-11-11T22:30:00Z"
        )
        
        let routeData = RouteData(isNavigating: false)
        
        let response = await helpState.submitHelpRequest(
            info: "Non-navigating user",
            fromConnectionId: connectionId,
            location: locationData,
            route: routeData
        )
        
        XCTAssertTrue(response.success)
        
        // Verify the request was stored correctly
        let pendingRequests = await helpState.getPendingRequests()
        XCTAssertEqual(pendingRequests.count, 1)
        
        let request = pendingRequests.first!
        XCTAssertNotNil(request.location)
        XCTAssertNotNil(request.route)
        XCTAssertFalse(request.route?.isNavigating ?? true)
        XCTAssertNil(request.route?.waypoints)
        XCTAssertNil(request.route?.destination)
        
        print("✅ Non-navigating user test passed")
        print("   - Location provided: ✓")
        print("   - Navigation active: \(request.route?.isNavigating ?? false)")
    }
}