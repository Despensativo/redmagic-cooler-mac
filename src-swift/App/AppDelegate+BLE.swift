import AppKit

/// Device callbacks from the active cooler connection.
extension AppDelegate: CoolerBLEManagerDelegate {

    func bleManager(_ manager: CoolerBLEManager,
                    needsDeviceSelection devices: [CoolerBLEManager.DiscoveredDevice]) {
        isSelectingDevice = true
        devicePicker.updateDevices(devices)
        refresh()
    }

    func bleManager(_ manager: CoolerBLEManager, didChangePhase phase: ConnectionPhase) {
        refresh()
    }

    func bleManager(_ manager: CoolerBLEManager, didChangeConnected isConnected: Bool) {
        if isConnected {
            // Seed the telemetry clock at connect, so a device that never sends
            // a frame still registers as silent rather than as "no data yet".
            lastTelemetryAt = Date().timeIntervalSince1970
            onConnected()
        } else {
            // Stale telemetry is worse than none — it would keep showing the
            // last reading as though the cooler were still reporting.
            telemetry = nil
            mountAttached = nil
            lastTelemetryAt = nil
            switchMonitor.reset()
        }
        refresh()
        writeProbeSnapshot()
    }

    /// Re-evaluates whether the cooler's physical switch looks off. Driven from
    /// the tick rather than from telemetry, because *silence* is one of the
    /// tells and silence produces no callback to hang this off.
    func updateSwitchMonitor() {
        guard let profile = ble.profile, profile.hasPhysicalPowerSwitch, ble.isConnected, let lastTelemetryAt else {
            switchMonitor.reset()
            return
        }
        let now = Date().timeIntervalSince1970
        switchMonitor.update(isCommandedOn: ble.mode.isOn,
                             fanRPM: telemetry?.fanRPM,
                             secondsSinceLastFrame: now - lastTelemetryAt,
                             now: now)
    }

    private func onConnected() {
        sampleThermal()
        if turnOffOnConnect {
            turnOffOnConnect = false
            autopilot.resetStandby(isStandby: true)
        }
        if ble.supportsLowTec {
            // Let BR64 finish its initial hardware state queries (0x06 0x20, 0x05 0x08,
            // 0x07 0x08, 0x06 0x08) after CCCD settles before overwriting the work mode,
            // so PD voltage tier and current hardware mode/gear are captured cleanly first.
            EventLogger.record("connected — deferring \(appMode.rawValue) sync 1.00s for BR64 initial state readback")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.00) { [weak self] in
                guard let self, self.ble.isConnected else { return }
                EventLogger.record("connected — syncing \(self.appMode.rawValue) mode to hardware")
                self.syncHardwareToActiveMode(force: true)
            }
        } else {
            EventLogger.record("connected — syncing \(appMode.rawValue) mode to hardware")
            syncHardwareToActiveMode(force: true)
        }

        // The cooler forgets its light state across a disconnect. Re-push it
        // again once the link has fully settled — writes sent immediately after
        // characteristic discovery can occasionally be dropped by the MCU.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.ble.isConnected else { return }
            self.led.reapply(dieC: self.thermal.dieTemperatureC, autopilot: self.autopilot)
        }
    }

    func bleManager(_ manager: CoolerBLEManager, didReceive telemetry: CoolerTelemetry) {
        self.telemetry = telemetry
        lastTelemetryAt = Date().timeIntervalSince1970
        refresh()
        writeProbeSnapshot()
    }

    func bleManager(_ manager: CoolerBLEManager, didChangeMountAttached attached: Bool) {
        mountAttached = attached
        refresh()
        writeProbeSnapshot()
    }

    func bleManagerDidChangeSettings(_ manager: CoolerBLEManager) {
        refresh()
        writeProbeSnapshot()
    }
}
