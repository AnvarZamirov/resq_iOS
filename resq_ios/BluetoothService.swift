import Foundation
import CoreBluetooth
import Combine

/// ВАЖНО: iOS НЕ поддерживает классический SPP‑Bluetooth (HC‑05/HC‑06) так же,
/// как Android. Для реальной работы с SIM800L нужен BLE‑модуль или другое подключение.
/// Этот сервис реализует только «макет» подключения и статусы, чтобы повторить UX.
final class BluetoothService: NSObject, ObservableObject {
    @Published var isConnected: Bool = false
    @Published var statusText: String = "❌ Устройство не подключено"

    // Для будущей реальной реализации через CoreBluetooth:
    private var centralManager: CBCentralManager?
    private var cancellables = Set<AnyCancellable>()

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func connectToSim800L() {
        // Макет поведения: имитируем успешное подключение через 1 секунду
        statusText = "Подключение к SIM800L..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self else { return }
            self.isConnected = true
            self.statusText = "✅ Устройство подключено"
        }
    }

    func disconnect() {
        isConnected = false
        statusText = "❌ Устройство не подключено"
    }

    func sendSMSViaSim800L(phone: String, message: String, completion: @escaping (Bool) -> Void) {
        // В реальном проекте здесь должны быть AT‑команды через последовательный порт / BLE.
        // Сейчас просто имитируем успех с задержкой.
        guard isConnected else {
            completion(false)
            return
        }

        DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
            completion(true)
        }
    }
}

extension BluetoothService: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        // Здесь можно обрабатывать состояние Bluetooth (On/Off, ограничения и т.п.)
        switch central.state {
        case .unsupported, .unauthorized, .poweredOff:
            DispatchQueue.main.async {
                self.isConnected = false
                self.statusText = "❌ Bluetooth недоступен"
            }
        default:
            break
        }
    }
}


