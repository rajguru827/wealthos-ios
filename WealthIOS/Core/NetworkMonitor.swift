import Foundation
import Network
import Observation

/// Tracks whether the device currently has a usable network path so the UI can
/// show an offline banner or offline-specific empty/error states.
@MainActor
@Observable
final class NetworkMonitor {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.wealthos.network-monitor")

    var isConnected = true
    var isExpensive = false
    var isConstrained = false

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let expensive = path.isExpensive
            let constrained = path.isConstrained
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isConnected != connected {
                    self.isConnected = connected
                }
                self.isExpensive = expensive
                self.isConstrained = constrained
            }
        }
        monitor.start(queue: queue)
    }
}
