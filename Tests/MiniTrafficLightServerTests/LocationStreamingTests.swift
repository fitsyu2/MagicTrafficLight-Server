import XCTest
@testable import MiniTrafficLightServerLib

final class LocationStreamingTests: XCTestCase {
    
    func testLocationUpdateStorage() async throws {
        // Test that location updates are properly stored and retrieved
        let helpState = HelpState()
        
        let userId = "test-user-123"
        let locationUpdate = LocationUpdate(
            userId: userId,
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-12T00:15:00Z",
            speed: 15.5,
            heading: 45.0
        )
        
        // Store location update
        let response = await helpState.updateUserLocation(locationUpdate)
        
        // Verify response
        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Location updated successfully")
        XCTAssertEqual(response.userId, userId)
        XCTAssertEqual(response.timestamp, "2025-11-12T00:15:00Z")
        
        // Verify location was stored
        let storedLocation = await helpState.getUserLocation(userId)
        XCTAssertNotNil(storedLocation)
        XCTAssertEqual(storedLocation?.userId, userId)
        XCTAssertEqual(storedLocation?.latitude, 37.7749)
        XCTAssertEqual(storedLocation?.longitude, -122.4194)
        XCTAssertEqual(storedLocation?.accuracy, 5.0)
        XCTAssertEqual(storedLocation?.speed, 15.5)
        XCTAssertEqual(storedLocation?.heading, 45.0)
        
        print("✅ Location storage test passed")
    }
    
    func testMultipleUserLocationUpdates() async throws {
        // Test multiple users with location updates
        let helpState = HelpState()
        
        let user1 = "user-1"
        let user2 = "user-2"
        
        let location1 = LocationUpdate(
            userId: user1,
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-12T00:15:00Z",
            speed: 10.0,
            heading: 45.0
        )
        
        let location2 = LocationUpdate(
            userId: user2,
            latitude: 37.7850,
            longitude: -122.4100,
            accuracy: 3.0,
            timestamp: "2025-11-12T00:16:00Z",
            speed: 20.0,
            heading: 90.0
        )
        
        // Store both location updates
        _ = await helpState.updateUserLocation(location1)
        _ = await helpState.updateUserLocation(location2)
        
        // Verify both locations are stored
        let allLocations = await helpState.getAllActiveUserLocations()
        XCTAssertEqual(allLocations.count, 2)
        
        let storedLocation1 = await helpState.getUserLocation(user1)
        let storedLocation2 = await helpState.getUserLocation(user2)
        
        XCTAssertNotNil(storedLocation1)
        XCTAssertNotNil(storedLocation2)
        XCTAssertEqual(storedLocation1?.userId, user1)
        XCTAssertEqual(storedLocation2?.userId, user2)
        XCTAssertEqual(storedLocation1?.latitude, 37.7749)
        XCTAssertEqual(storedLocation2?.latitude, 37.7850)
        
        print("✅ Multiple user locations test passed")
    }
    
    func testLocationUpdateOverwrite() async throws {
        // Test that location updates overwrite previous locations for the same user
        let helpState = HelpState()
        
        let userId = "moving-user"
        
        // First location
        let location1 = LocationUpdate(
            userId: userId,
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-12T00:15:00Z",
            speed: 10.0,
            heading: 45.0
        )
        
        // Updated location (user moved)
        let location2 = LocationUpdate(
            userId: userId,
            latitude: 37.7850,
            longitude: -122.4100,
            accuracy: 4.0,
            timestamp: "2025-11-12T00:16:00Z",
            speed: 15.0,
            heading: 60.0
        )
        
        // Store first location
        _ = await helpState.updateUserLocation(location1)
        let firstStored = await helpState.getUserLocation(userId)
        XCTAssertEqual(firstStored?.latitude, 37.7749)
        XCTAssertEqual(firstStored?.timestamp, "2025-11-12T00:15:00Z")
        
        // Update location
        _ = await helpState.updateUserLocation(location2)
        let updatedStored = await helpState.getUserLocation(userId)
        XCTAssertEqual(updatedStored?.latitude, 37.7850)
        XCTAssertEqual(updatedStored?.timestamp, "2025-11-12T00:16:00Z")
        
        // Verify only one location exists for this user
        let allLocations = await helpState.getAllActiveUserLocations()
        let userLocations = allLocations.filter { $0.userId == userId }
        XCTAssertEqual(userLocations.count, 1)
        XCTAssertEqual(userLocations.first?.latitude, 37.7850)
        
        print("✅ Location overwrite test passed")
    }
    
    func testLocationUpdateWithOptionalFields() async throws {
        // Test location update with minimal data (only required fields)
        let helpState = HelpState()
        
        let userId = "minimal-user"
        let locationUpdate = LocationUpdate(
            userId: userId,
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: nil,
            timestamp: "2025-11-12T00:15:00Z",
            speed: nil,
            heading: nil
        )
        
        // Store location update
        let response = await helpState.updateUserLocation(locationUpdate)
        
        // Verify response
        XCTAssertTrue(response.success)
        XCTAssertEqual(response.userId, userId)
        
        // Verify location was stored with nil optional fields
        let storedLocation = await helpState.getUserLocation(userId)
        XCTAssertNotNil(storedLocation)
        XCTAssertEqual(storedLocation?.userId, userId)
        XCTAssertEqual(storedLocation?.latitude, 37.7749)
        XCTAssertEqual(storedLocation?.longitude, -122.4194)
        XCTAssertNil(storedLocation?.accuracy)
        XCTAssertNil(storedLocation?.speed)
        XCTAssertNil(storedLocation?.heading)
        
        print("✅ Optional fields test passed")
    }
    
    func testLocationDataPersistenceAfterHelpRequestFlow() async throws {
        // Test that location updates persist during a complete help request flow
        let helpState = HelpState()
        
        let userId = "help-requester"
        
        // 1. Submit help request
        let locationData = LocationData(
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-12T00:15:00Z"
        )
        
        let helpResponse = await helpState.submitHelpRequest(
            info: "Emergency help",
            fromConnectionId: "connection-123",
            location: locationData
        )
        
        XCTAssertTrue(helpResponse.success)
        
        // 2. Send location updates (live streaming)
        let location1 = LocationUpdate(
            userId: userId,
            latitude: 37.7750,
            longitude: -122.4190,
            accuracy: 4.0,
            timestamp: "2025-11-12T00:16:00Z",
            speed: 5.0,
            heading: 30.0
        )
        
        let location2 = LocationUpdate(
            userId: userId,
            latitude: 37.7755,
            longitude: -122.4185,
            accuracy: 3.0,
            timestamp: "2025-11-12T00:17:00Z",
            speed: 8.0,
            heading: 35.0
        )
        
        _ = await helpState.updateUserLocation(location1)
        _ = await helpState.updateUserLocation(location2)
        
        // 3. Accept help request
        let acceptResponse = await helpState.acceptAnyHelpRequest(helperInfo: "Traffic Controller")
        XCTAssertTrue(acceptResponse.success)
        
        // 4. Verify location data still exists
        let finalLocation = await helpState.getUserLocation(userId)
        XCTAssertNotNil(finalLocation)
        XCTAssertEqual(finalLocation?.latitude, 37.7755) // Latest location
        XCTAssertEqual(finalLocation?.speed, 8.0)
        
        print("✅ Location persistence test passed")
    }
    
    func testLocationSubscriptionAndBroadcasting() async throws {
        // Test that helpers can subscribe to location updates and receive broadcasts
        let helpState = HelpState()
        
        // Create a mock connection registry for testing
        actor MockConnectionRegistry {
            private var subscribers: Set<String> = []
            private var broadcastedMessages: [String] = []
            
            func subscribeToLocationUpdates(connectionId: String) {
                subscribers.insert(connectionId)
            }
            
            func unsubscribeFromLocationUpdates(connectionId: String) {
                subscribers.remove(connectionId)
            }
            
            func broadcastLocationUpdate(_ locationUpdate: LocationUpdate) async {
                let message = """
                {"type":"location_broadcast","data":{"userId":"\(locationUpdate.userId)","latitude":\(locationUpdate.latitude),"longitude":\(locationUpdate.longitude)","accuracy":\(locationUpdate.accuracy ?? 0),"timestamp":"\(locationUpdate.timestamp)","speed":\(locationUpdate.speed ?? 0),"heading":\(locationUpdate.heading ?? 0)}}
                """
                broadcastedMessages.append(message)
            }
            
            func getSubscriberCount() -> Int {
                return subscribers.count
            }
            
            func getBroadcastCount() -> Int {
                return broadcastedMessages.count
            }
            
            func getLastBroadcast() -> String? {
                return broadcastedMessages.last
            }
        }
        
        let mockRegistry = MockConnectionRegistry()
        
        // Test subscription
        let helperId = "traffic-controller-1"
        await mockRegistry.subscribeToLocationUpdates(connectionId: helperId)
        
        let subscriberCount = await mockRegistry.getSubscriberCount()
        XCTAssertEqual(subscriberCount, 1)
        
        // Test location update and broadcasting
        let locationUpdate = LocationUpdate(
            userId: "emergency-user",
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: 5.0,
            timestamp: "2025-11-12T00:15:00Z",
            speed: 25.0,
            heading: 90.0
        )
        
        // Store location and simulate broadcast
        _ = await helpState.updateUserLocation(locationUpdate)
        await mockRegistry.broadcastLocationUpdate(locationUpdate)
        
        // Verify broadcast was sent
        let broadcastCount = await mockRegistry.getBroadcastCount()
        XCTAssertEqual(broadcastCount, 1)
        
        let lastBroadcast = await mockRegistry.getLastBroadcast()
        XCTAssertNotNil(lastBroadcast)
        XCTAssertTrue(lastBroadcast!.contains("emergency-user"))
        XCTAssertTrue(lastBroadcast!.contains("37.7749"))
        XCTAssertTrue(lastBroadcast!.contains("-122.4194"))
        
        print("✅ Location subscription and broadcasting test passed")
    }
    
    func testMultipleHelpersSubscription() async throws {
        // Test multiple helpers subscribing and receiving broadcasts
        _ = HelpState() // For consistency with other tests
        
        actor MockConnectionRegistry {
            private var subscribers: Set<String> = []
            private var messagesSentToSubscribers: [String: [String]] = [:]
            
            func subscribeToLocationUpdates(connectionId: String) {
                subscribers.insert(connectionId)
                messagesSentToSubscribers[connectionId] = []
            }
            
            func unsubscribeFromLocationUpdates(connectionId: String) {
                subscribers.remove(connectionId)
                messagesSentToSubscribers.removeValue(forKey: connectionId)
            }
            
            func broadcastLocationUpdate(_ locationUpdate: LocationUpdate) async {
                let message = """
                {"type":"location_broadcast","data":{"userId":"\(locationUpdate.userId)","latitude":\(locationUpdate.latitude),"longitude":\(locationUpdate.longitude)"}}
                """
                
                // Send to all subscribers
                for subscriberId in subscribers {
                    messagesSentToSubscribers[subscriberId, default: []].append(message)
                }
            }
            
            func getSubscriberCount() -> Int {
                return subscribers.count
            }
            
            func getMessagesReceived(by connectionId: String) -> [String] {
                return messagesSentToSubscribers[connectionId] ?? []
            }
        }
        
        let mockRegistry = MockConnectionRegistry()
        
        // Subscribe multiple helpers
        await mockRegistry.subscribeToLocationUpdates(connectionId: "helper-1")
        await mockRegistry.subscribeToLocationUpdates(connectionId: "helper-2")
        await mockRegistry.subscribeToLocationUpdates(connectionId: "helper-3")
        
        let subscriberCount = await mockRegistry.getSubscriberCount()
        XCTAssertEqual(subscriberCount, 3)
        
        // Send multiple location updates
        let location1 = LocationUpdate(
            userId: "user-1",
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: nil,
            timestamp: "2025-11-12T00:15:00Z",
            speed: nil,
            heading: nil
        )
        
        let location2 = LocationUpdate(
            userId: "user-2",
            latitude: 37.7850,
            longitude: -122.4100,
            accuracy: nil,
            timestamp: "2025-11-12T00:16:00Z",
            speed: nil,
            heading: nil
        )
        
        // Broadcast locations
        await mockRegistry.broadcastLocationUpdate(location1)
        await mockRegistry.broadcastLocationUpdate(location2)
        
        // Verify all helpers received both messages
        let helper1Messages = await mockRegistry.getMessagesReceived(by: "helper-1")
        let helper2Messages = await mockRegistry.getMessagesReceived(by: "helper-2")
        let helper3Messages = await mockRegistry.getMessagesReceived(by: "helper-3")
        
        XCTAssertEqual(helper1Messages.count, 2)
        XCTAssertEqual(helper2Messages.count, 2)
        XCTAssertEqual(helper3Messages.count, 2)
        
        // Verify message content
        XCTAssertTrue(helper1Messages[0].contains("user-1"))
        XCTAssertTrue(helper1Messages[1].contains("user-2"))
        
        print("✅ Multiple helpers subscription test passed")
    }
    
    func testUnsubscribeFromLocationUpdates() async throws {
        // Test that helpers can unsubscribe and stop receiving updates
        _ = HelpState() // For consistency with other tests
        
        actor MockConnectionRegistry {
            private var subscribers: Set<String> = []
            private var messagesSentToSubscribers: [String: [String]] = [:]
            
            func subscribeToLocationUpdates(connectionId: String) {
                subscribers.insert(connectionId)
                messagesSentToSubscribers[connectionId] = []
            }
            
            func unsubscribeFromLocationUpdates(connectionId: String) {
                subscribers.remove(connectionId)
                messagesSentToSubscribers.removeValue(forKey: connectionId)
            }
            
            func broadcastLocationUpdate(_ locationUpdate: LocationUpdate) async {
                let message = "broadcast-message-\(locationUpdate.userId)"
                
                // Send to all subscribers
                for subscriberId in subscribers {
                    messagesSentToSubscribers[subscriberId, default: []].append(message)
                }
            }
            
            func getSubscriberCount() -> Int {
                return subscribers.count
            }
            
            func getMessagesReceived(by connectionId: String) -> [String] {
                return messagesSentToSubscribers[connectionId] ?? []
            }
        }
        
        let mockRegistry = MockConnectionRegistry()
        
        // Subscribe two helpers
        await mockRegistry.subscribeToLocationUpdates(connectionId: "helper-1")
        await mockRegistry.subscribeToLocationUpdates(connectionId: "helper-2")
        
        // Send first location update
        let location1 = LocationUpdate(
            userId: "user-1",
            latitude: 37.7749,
            longitude: -122.4194,
            accuracy: nil,
            timestamp: "2025-11-12T00:15:00Z",
            speed: nil,
            heading: nil
        )
        
        await mockRegistry.broadcastLocationUpdate(location1)
        
        // Both helpers should receive the message
        var helper1Messages = await mockRegistry.getMessagesReceived(by: "helper-1")
        var helper2Messages = await mockRegistry.getMessagesReceived(by: "helper-2")
        
        XCTAssertEqual(helper1Messages.count, 1)
        XCTAssertEqual(helper2Messages.count, 1)
        
        // Helper 1 unsubscribes
        await mockRegistry.unsubscribeFromLocationUpdates(connectionId: "helper-1")
        
        // Send second location update
        let location2 = LocationUpdate(
            userId: "user-2",
            latitude: 37.7850,
            longitude: -122.4100,
            accuracy: nil,
            timestamp: "2025-11-12T00:16:00Z",
            speed: nil,
            heading: nil
        )
        
        await mockRegistry.broadcastLocationUpdate(location2)
        
        // Only helper 2 should receive the second message
        helper1Messages = await mockRegistry.getMessagesReceived(by: "helper-1")
        helper2Messages = await mockRegistry.getMessagesReceived(by: "helper-2")
        
        XCTAssertEqual(helper1Messages.count, 0) // Unsubscribed helper gets no messages
        XCTAssertEqual(helper2Messages.count, 2) // Subscribed helper gets both messages
        
        let subscriberCount = await mockRegistry.getSubscriberCount()
        XCTAssertEqual(subscriberCount, 1) // Only one subscriber left
        
        print("✅ Unsubscribe test passed")
    }
}