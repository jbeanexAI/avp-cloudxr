import FoveatedStreaming
import GameController
import OSLog
import SwiftUI

/// Sends the PlayStation VR2 Sense input that CloudXR does not stream (grip touch, Options, Create, battery) to the
/// SteamVR driver, over the message channel that the driver offers.
@MainActor
@Observable
final class ControllerInputChannel {
    static let enabledKey = "controllerInputChannel"

    // AVP Stream controller input message, version 1 (16 bytes):
    //   offset 0   4 bytes  magic "AVPI"
    //   offset 4   1 byte   version, 1
    //   offset 5   3 bytes  reserved, 0
    //   offset 8   4 bytes  left controller
    //   offset 12  4 bytes  right controller
    // Each controller:
    //   offset 0   1 byte   flags: 0x01 connected, 0x02 grip (L1/R1) touched, 0x04 Create (left) or Options (right)
    //                       pressed, 0x08 battery level valid, 0x10 charging
    //   offset 1   1 byte   battery level in percent, 0-100
    //   offset 2   2 bytes  reserved, 0
    // The headset app sends the whole state on every change and at least every 250 ms. A receiver takes version 1
    // messages of 16 bytes or more and ignores the bytes past 16; an incompatible change gets a new version.
    // Channel UUID 1C69691C-8282-4242-BD36-21949D1D0BA0. Its first three groups read the same byte-reversed, so the
    // RFC 4122 and Windows GUID byte orders give the same 16 bytes.
    static let channelUUID = UUID(uuidString: "1C69691C-8282-4242-BD36-21949D1D0BA0")!
    private static let heartbeatInterval: Duration = .milliseconds(250)
    private static let pollInterval: Duration = .milliseconds(16)
    private static let waitInterval: Duration = .milliseconds(100)
    private static let idleInterval: Duration = .milliseconds(500)
    private static let reopenInterval: Duration = .seconds(1)

    private struct ControllerState: Equatable {
        var isConnected = false
        var isGripTouched = false
        var isMenuPressed = false
        var batteryPercent: UInt8?
        var isCharging = false
    }

    private(set) var controllersStatus = "None"
    private(set) var channelStatus = "Not streaming"

    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var channel: FoveatedStreamingSession.MessageChannel?
    @ObservationIgnored private var nextOpenTime = ContinuousClock.now
    @ObservationIgnored private var lastMessage: Data?
    @ObservationIgnored private var lastSendTime: ContinuousClock.Instant?

    func start(session: FoveatedStreamingSession) {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.update(session: session) else { return }
                try? await Task.sleep(for: delay)
            }
        }
    }

    private func update(session: FoveatedStreamingSession) -> Duration {
        let (left, right) = Self.readControllers()
        setControllersStatus(left: left, right: right)

        guard UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true else {
            closeChannel()
            setChannelStatus("Off")
            return Self.idleInterval
        }
        guard session.status == .connected else {
            channel = nil
            setChannelStatus("Not streaming")
            return Self.idleInterval
        }

        let now = ContinuousClock.now
        if channel?.channelStatus == .closed {
            channel = nil
            nextOpenTime = now + Self.reopenInterval
        }
        if channel == nil, now >= nextOpenTime, let channelID = findChannelID(in: session) {
            channel = session.messageChannel(for: channelID)
            nextOpenTime = now + Self.reopenInterval
            lastMessage = nil
            if channel != nil {
                Logger.app.info("Opened the controller input channel")
            }
        }
        guard let channel, channel.channelStatus == .ready else {
            setChannelStatus("Waiting for the SteamVR driver")
            return Self.waitInterval
        }

        let message = Self.encode(left: left, right: right)
        if message != lastMessage || lastSendTime.map({ now - $0 >= Self.heartbeatInterval }) ?? true {
            do {
                try channel.sendMessage(message)
                lastMessage = message
                lastSendTime = now
                setChannelStatus("Sending")
            } catch {
                Logger.app.error("Controller input channel: send failed: \(error)")
                closeChannel()
                nextOpenTime = now + Self.reopenInterval
            }
        }
        return Self.pollInterval
    }

    private func findChannelID(in session: FoveatedStreamingSession) -> FoveatedStreamingSession.MessageChannel.ID? {
        session.availableMessageChannels.first { id in
            id == FoveatedStreamingSession.MessageChannel.ID(Self.channelUUID)
                || id.uuidRepresentation == Self.channelUUID
                || id.stringRepresentation.caseInsensitiveCompare(Self.channelUUID.uuidString) == .orderedSame
        }
    }

    private func closeChannel() {
        channel?.disconnect()
        channel = nil
    }

    private static func readControllers() -> (left: ControllerState, right: ControllerState) {
        var left = ControllerState()
        var right = ControllerState()
        for controller in GCController.controllers() {
            guard let name = controller.vendorName, name.contains("PlayStation VR2 Sense") else { continue }

            // On visionOS the Sense controllers call L1/R1 "Grip", and Create (left) and Options (right) "Button
            // Menu". Only the live state is read: taking input states from the queue or setting the change handlers
            // could starve another reader of the same controller.
            let buttons = controller.input.buttons
            var state = ControllerState(isConnected: true)
            state.isGripTouched = buttons["Grip"]?.touchedInput?.isTouched ?? false
            state.isMenuPressed = buttons["Button Menu"]?.pressedInput.isPressed ?? false
            if let battery = controller.battery, battery.batteryState != .unknown {
                state.batteryPercent = UInt8((min(max(battery.batteryLevel, 0), 1) * 100).rounded())
                state.isCharging = battery.batteryState == .charging
            }

            if name.hasSuffix("(L)") {
                left = state
            } else {
                right = state
            }
        }
        return (left, right)
    }

    private static func encode(left: ControllerState, right: ControllerState) -> Data {
        var bytes = Array("AVPI".utf8) + [1, 0, 0, 0]
        for state in [left, right] {
            var flags: UInt8 = 0
            if state.isConnected { flags |= 0x01 }
            if state.isGripTouched { flags |= 0x02 }
            if state.isMenuPressed { flags |= 0x04 }
            if state.batteryPercent != nil { flags |= 0x08 }
            if state.isCharging { flags |= 0x10 }
            bytes += [flags, state.batteryPercent ?? 0, 0, 0]
        }
        return Data(bytes)
    }

    private func setControllersStatus(left: ControllerState, right: ControllerState) {
        func describe(_ name: String, _ state: ControllerState, menu: String) -> String? {
            guard state.isConnected else { return nil }
            var parts = [name]
            if let battery = state.batteryPercent {
                parts.append(state.isCharging ? "\(battery)% charging" : "\(battery)%")
            }
            if state.isGripTouched { parts.append("grip touched") }
            if state.isMenuPressed { parts.append("\(menu) pressed") }
            return parts.joined(separator: ", ")
        }
        let status = [describe("Left", left, menu: "Create"), describe("Right", right, menu: "Options")]
            .compactMap { $0 }
            .joined(separator: "; ")
        let newStatus = status.isEmpty ? "None" : status
        if newStatus != controllersStatus {
            controllersStatus = newStatus
        }
    }

    private func setChannelStatus(_ status: String) {
        if status != channelStatus {
            channelStatus = status
        }
    }
}
