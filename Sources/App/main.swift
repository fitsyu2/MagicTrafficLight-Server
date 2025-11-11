import Foundation
import MiniTrafficLightServerLib
import Logging
import Dispatch

let logger = Logger(label: "mini-traffic-light.app")
let app = createApplication()

Task {
    let port = Int(ProcessInfo.processInfo.environment["PORT"] ?? "8080") ?? 8080
    logger.info("starting service on port \(port)")
    try await app.runService()
}
dispatchMain()
