import Foundation
import Combine
import SwiftUI
import MessageUI
import CoreLocation

final class SOSViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var selectedContacts: [EmergencyContact] = []
    @Published var isSendingSOS: Bool = false
    @Published var sosStatusText: String = ""
    @Published var sosStatusColor: Color = .white
    @Published var showSmsComposer: Bool = false
    @Published var pendingMessage: String = ""
    @Published var pendingRecipients: [String] = []
    @Published var isWaitingLocation: Bool = false
    @Published var lastSosCoordinate: CLLocationCoordinate2D?

    let bluetoothService: BluetoothService
    private var cancellables = Set<AnyCancellable>()
    private let locationManager = CLLocationManager()
    private var currentCoordinate: CLLocationCoordinate2D?
    private var lastKnownLocation: CLLocation?
    private var pendingChannel: PendingChannel?
    private var locationTimeoutWorkItem: DispatchWorkItem?

    private enum PendingChannel {
        case sms
        case sim800
    }

    init(bluetoothService: BluetoothService) {
        self.bluetoothService = bluetoothService
        super.init()
        loadContacts()
        setupLocation()
        // Сразу пытаемся получать координаты, чтобы к моменту SOS уже была свежая точка
        requestLocation()
    }

    // MARK: - Contacts

    func loadContacts() {
        selectedContacts = ContactsStore.shared.load()
    }

    func saveContacts(_ contacts: [EmergencyContact]) {
        let limited = Array(contacts.prefix(3))
        selectedContacts = limited
        ContactsStore.shared.save(limited)
        sosStatusText = "Готово к отправке (\(limited.count) контактов)"
        sosStatusColor = .white
    }

    // MARK: - SOS

    func sendEmergencySOS() {
        guard !selectedContacts.isEmpty else {
            sosStatusText = "Сначала выберите контакты в настройках"
            sosStatusColor = .red
            return
        }

        // Перед отправкой пытаемся получить максимально точную геолокацию
        requestLocation()

        // Если уже есть точка с хорошей точностью — отправляем сразу
        if hasAccurateLocation() {
            if bluetoothService.isConnected {
                sendViaSim800L()
            } else {
                sendViaSms()
            }
            return
        }

        // Иначе ждём точной координаты
        isWaitingLocation = true
        sosStatusText = "Определение местоположения..."
        sosStatusColor = .yellow
        pendingChannel = bluetoothService.isConnected ? .sim800 : .sms

        // Таймаут ожидания: не отправляем, если не удалось получить реальную точную геопозицию
        locationTimeoutWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.isWaitingLocation {
                self.isWaitingLocation = false
                self.pendingChannel = nil
                self.sosStatusText = "Не удалось получить точную геопозицию. Включите Precise Location и повторите."
                self.sosStatusColor = .red
            }
        }
        locationTimeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: workItem)
    }

    private func sendViaSim800L() {
        isSendingSOS = true
        sosStatusText = "Отправка SOS через SIM800L..."
        sosStatusColor = .red

        guard let (latitude, longitude) = currentAccurateLocation() else {
            isSendingSOS = false
            sosStatusText = "Нет точной геопозиции для отправки SOS"
            sosStatusColor = .red
            return
        }
        let coord = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        lastSosCoordinate = coord
        let googleLink = "https://maps.google.com/?q=\(latitude),\(longitude)"
        let appleLink = "http://maps.apple.com/?ll=\(latitude),\(longitude)"

        let group = DispatchGroup()
        var successCount = 0

        for contact in selectedContacts {
            group.enter()
            let message = """
            SOS! Мне нужна помощь!
            Моя метка на карте:
            Google: \(googleLink)
            Apple: \(appleLink)
            """
            let phone = contact.phone.filter { $0.isNumber || $0 == "+" }
            bluetoothService.sendSMSViaSim800L(phone: phone, message: message) { success in
                if success { successCount += 1 }
                group.leave()
            }
        }

        group.notify(queue: .main) {
            self.isSendingSOS = false
            if successCount == self.selectedContacts.count {
                self.sosStatusText = "SOS отправлен \(successCount) контактам через SIM800L"
                self.sosStatusColor = .green
            } else {
                self.sosStatusText = "Ошибка отправки через SIM800L"
                self.sosStatusColor = .red
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self.sosStatusText = ""
            }
        }
    }

    private func sendViaSms() {
        guard MFMessageComposeViewController.canSendText() else {
            sosStatusText = "Устройство не может отправлять SMS"
            sosStatusColor = .red
            return
        }

        isSendingSOS = true
        sosStatusText = "Отправка SOS..."
        sosStatusColor = .red

        guard let (latitude, longitude) = currentAccurateLocation() else {
            isSendingSOS = false
            sosStatusText = "Нет точной геопозиции для отправки SOS"
            sosStatusColor = .red
            return
        }
        let coord = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        lastSosCoordinate = coord
        let googleLink = "https://maps.google.com/?q=\(latitude),\(longitude)"
        let appleLink = "http://maps.apple.com/?ll=\(latitude),\(longitude)"
        let message = """
        SOS! Мне срочно нужна помощь!
        Моя метка на карте:
        Google: \(googleLink)
        Apple: \(appleLink)
        """
        let recipients = selectedContacts
            .map { $0.phone.filter { $0.isNumber || $0 == "+" } }

        pendingMessage = message
        pendingRecipients = recipients
        showSmsComposer = true
    }

    private func sendPendingChannel() {
        guard let channel = pendingChannel else { return }
        pendingChannel = nil

        switch channel {
        case .sms:
            sendViaSms()
        case .sim800:
            sendViaSim800L()
        }
    }

    // MARK: - Location

    private func setupLocation() {
        locationManager.delegate = self
        locationManager.activityType = .otherNavigation
        locationManager.distanceFilter = kCLDistanceFilterNone
        locationManager.pausesLocationUpdatesAutomatically = false
        if #available(iOS 14.0, *) {
            locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        } else {
            locationManager.desiredAccuracy = kCLLocationAccuracyBest
        }
    }

    func requestLocation() {
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = locationManager.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }

        switch status {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if #available(iOS 14.0, *),
               locationManager.accuracyAuthorization == .reducedAccuracy {
                locationManager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "SOSPreciseLocation")
            }
            // Начинаем постоянное обновление, чтобы всегда иметь свежие координаты
            locationManager.startUpdatingLocation()
            locationManager.requestLocation()
        default:
            break
        }
    }

    private func currentAccurateLocation() -> (Double, Double)? {
        guard hasAccurateLocation(), let location = lastKnownLocation else { return nil }
        let coordinate = location.coordinate
        return (coordinate.latitude, coordinate.longitude)
    }

    private func hasAccurateLocation() -> Bool {
        guard let location = lastKnownLocation else { return false }

        let accuracy = location.horizontalAccuracy
        let isFresh = abs(location.timestamp.timeIntervalSinceNow) < 15
        let isPrecise = accuracy > 0 && accuracy <= 30

        if #available(iOS 14.0, *) {
            return isFresh && isPrecise && locationManager.accuracyAuthorization == .fullAccuracy
        }

        return isFresh && isPrecise
    }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        lastKnownLocation = last
        currentCoordinate = last.coordinate
        lastSosCoordinate = last.coordinate

        // Если ждём точной координаты и она достигнута — отправляем SOS
        if isWaitingLocation && hasAccurateLocation() {
            isWaitingLocation = false
            locationTimeoutWorkItem?.cancel()
            sosStatusText = "Координаты определены, отправка SOS..."
            sosStatusColor = .red
            sendPendingChannel()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.startUpdatingLocation()
        } else {
            manager.stopUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error)")
    }
}


