import CoreAudio
import Dispatch
import Foundation

public struct WatchOptions {
    /// Device to restore when HDMI disappears. Defaults to the built-in speaker.
    public var fallbackQuery: String?
    /// Debounce window for hot-plug events. HDMI handshakes often flap for a
    /// second or two; acting immediately makes the system look unstable.
    public var settleSeconds: TimeInterval
    /// How often to re-check routing when no CoreAudio event arrives.
    public var safetyInterval: TimeInterval

    public init(
        fallbackQuery: String? = nil,
        settleSeconds: TimeInterval = 5,
        safetyInterval: TimeInterval = 10
    ) {
        self.fallbackQuery = fallbackQuery
        self.settleSeconds = settleSeconds
        self.safetyInterval = safetyInterval
    }
}

public final class RouteWatcher {
    private let options: WatchOptions
    private let fallback: OutputDevice
    private let queue = DispatchQueue(label: "com.ybbapp.audio-route.watcher")

    private var lastHDMIPresent: Bool?
    private var previousOutputUID: String?
    private var generation = 0
    private var safetyTimer: DispatchSourceTimer?
    private var isReady = false

    public var logger: (String) -> Void = { message in
        let stamp = ISO8601DateFormatter().string(from: Date())
        print("[\(stamp)] \(message)")
        fflush(stdout)
    }

    public init(fallback: OutputDevice, options: WatchOptions) throws {
        guard !fallback.isHDMI else {
            throw AudioRouteError.message("Fallback device must not be an HDMI output.")
        }
        self.fallback = fallback
        self.options = options
    }

    public func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.registerListeners()
            self.reconcile(initial: true)
            self.startSafetyTimer()
            self.isReady = true
            self.logger("Watching: HDMI when connected, otherwise \(self.fallback.name)")
        }
        dispatchMain()
    }

    // MARK: - Routing

    private func apply(_ device: OutputDevice, reason: String) {
        let current = CoreAudio.defaultOutput()
        guard current != device.id else {
            logger("\(reason): already on \(device.name)")
            return
        }
        do {
            try CoreAudio.setDefaultOutput(device.id)
            logger("\(reason) -> \(device.name)")
        } catch {
            logger("\(reason): switch failed: \(error)")
        }
    }

    private func reconcile(initial: Bool) {
        let devices = AudioDevices.outputs()
        let hdmi = devices.first(where: \.isHDMI)
        let present = hdmi != nil

        defer { lastHDMIPresent = present }

        if initial {
            if let hdmi {
                apply(hdmi, reason: "Startup: HDMI connected")
            }
            return
        }

        guard present != lastHDMIPresent else { return }

        if let hdmi {
            let current = AudioDevices.defaultOutput()
            if let current, !current.isHDMI {
                previousOutputUID = current.uid
            }
            apply(hdmi, reason: "HDMI connected")
        } else {
            let restored = previousOutputUID.flatMap { uid in
                devices.first { $0.uid == uid && !$0.isHDMI }
            }
            let target = restored
                ?? devices.first { $0.uid == fallback.uid }
                ?? fallback
            apply(target, reason: "HDMI disconnected")
            previousOutputUID = nil
        }
    }

    /// The event-driven path only reacts to real HDMI transitions. This timer
    /// additionally repairs the case where another driver (eqMac and friends)
    /// silently takes the default output back while HDMI stays connected.
    private func safetyCheck() {
        let hdmi = AudioDevices.hdmiOutput()
        lastHDMIPresent = hdmi != nil

        guard let hdmi else { return }
        let current = CoreAudio.defaultOutput()
        guard current != hdmi.id, !AudioDevices.isHDMI(current) else { return }
        apply(hdmi, reason: "Safety check: HDMI idle but not default")
    }

    // MARK: - Events

    private func schedule(_ reason: String) {
        generation += 1
        let expected = generation
        queue.asyncAfter(deadline: .now() + max(1, options.settleSeconds)) { [weak self] in
            guard let self, self.isReady, expected == self.generation else { return }
            self.logger("Event: \(reason)")
            self.reconcile(initial: false)
        }
    }

    private func startSafetyTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(
            deadline: .now() + options.safetyInterval,
            repeating: options.safetyInterval
        )
        timer.setEventHandler { [weak self] in
            self?.safetyCheck()
        }
        timer.resume()
        safetyTimer = timer
    }

    private func registerListeners() {
        var devices = CoreAudio.address(kAudioHardwarePropertyDevices)
        let status = AudioObjectAddPropertyListenerBlock(
            CoreAudio.system,
            &devices,
            queue
        ) { [weak self] _, _ in
            self?.schedule("device list changed")
        }
        if status != noErr {
            logger("Failed to register device listener: \(status)")
        }

        for var addr in [
            CoreAudio.address(kAudioDevicePropertyDeviceIsAlive),
            CoreAudio.address(kAudioDevicePropertyDeviceHasChanged),
        ] {
            for id in CoreAudio.deviceIDs() {
                let status = AudioObjectAddPropertyListenerBlock(id, &addr, queue) {
                    [weak self] _, _ in
                    self?.schedule("device state changed")
                }
                if status != noErr, status != kAudioHardwareBadObjectError {
                    logger("Failed to listen to device \(id): \(status)")
                }
            }
        }
    }
}
