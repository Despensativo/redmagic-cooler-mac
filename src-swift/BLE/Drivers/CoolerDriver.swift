import Foundation
import CoreBluetooth

/// Events signaled back by a cooler driver to the BLE manager.
enum DriverUpdate: Equatable {
    case none
    case mode(CoolingMode)
    case fan(UInt8)
    case mountAttached(Bool)
    case telemetry(CoolerTelemetry)
    case lowTec(Bool)
}

/// Common protocol implemented by all brand-specific cooler drivers.
///
/// Each supported hardware family (REDMAGIC, Black Shark, Flydigi, etc.) has its
/// own driver isolating its unique GATT service UUIDs, characteristic layouts,
/// packet byte encoding, timing constraints, and telemetry polling routines.
///
/// This design guarantees that once a cooler is discovered and matched to its profile,
/// only its dedicated driver is instantiated and executed — preventing any cross-brand
/// command contamination or invalid byte writes.
protocol CoolerDriver: AnyObject {

    /// The profile associated with this driver.
    var profile: DeviceProfile { get }

    /// The primary service UUID that carries this cooler's characteristics.
    var serviceUUID: CBUUID { get }

    /// Set of characteristic UUIDs to subscribe to for notifications.
    var notifyingUUIDs: Set<CBUUID> { get }

    /// Set of characteristic UUIDs the driver writes to or reads from.
    var writableUUIDs: Set<CBUUID> { get }

    /// Called when the peripheral is connected and service discovery is initiated.
    func didConnect(peripheral: CBPeripheral)

    /// Called after GATT characteristics have been discovered.
    func didDiscoverCharacteristics(characteristics: [CBUUID: CBCharacteristic], peripheral: CBPeripheral)

    /// Applies the requested cooling mode and fan speed using the device's native command format.
    func apply(mode: CoolingMode, fanPercent: UInt8, peripheral: CBPeripheral)

    /// Sets the LED effect and color using the device's native lighting command format.
    func setLight(effect: UInt8, color: RGB, peripheral: CBPeripheral)

    /// Handles an incoming notification or read-back from a characteristic.
    func handleCharacteristicUpdate(characteristic: CBCharacteristic, peripheral: CBPeripheral) -> DriverUpdate

    /// Whether this cooler supports hardware Low-TEC (anti-freeze) control.
    var supportsLowTec: Bool { get }

    /// Enables or disables hardware Low-TEC protection (when supported).
    func setLowTec(enabled: Bool, peripheral: CBPeripheral)

    /// Whether this driver is currently streaming continuous software LED animation frames.
    /// Used by `CoolerBLEManager` to suppress routine per-frame write/readback log spam.
    var isAnimatingLight: Bool { get }

    /// Called when CoreBluetooth confirms (or fails) a `.withResponse` GATT write.
    func didFinishWrite(characteristic: CBCharacteristic, error: Error?)

    /// Cleans up timers, cancels pending dispatches, and releases references upon disconnect.
    func disconnect()
}

extension CoolerDriver {
    var supportsLowTec: Bool { false }
    var isAnimatingLight: Bool { false }
    func setLowTec(enabled: Bool, peripheral: CBPeripheral) {}
    func didFinishWrite(characteristic: CBCharacteristic, error: Error?) {}
}
