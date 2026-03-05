import Foundation
import Combine
import SwiftUI
import MessageUI

final class SOSViewModel: NSObject, ObservableObject {
    @Published var selectedContacts: [EmergencyContact] = []
    @Published var isSendingSOS: Bool = false
    @Published var sosStatusText: String = ""
    @Published var sosStatusColor: Color = .white
    @Published var showSmsComposer: Bool = false
    @Published var pendingMessage: String = ""
    @Published var pendingRecipients: [String] = []

    let bluetoothService: BluetoothService
    private var cancellables = Set<AnyCancellable>()

    init(bluetoothService: BluetoothService) {
        self.bluetoothService = bluetoothService
        super.init()
        loadContacts()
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

        if bluetoothService.isConnected {
            sendViaSim800L()
        } else {
            sendViaSms()
        }
    }

    private func sendViaSim800L() {
        isSendingSOS = true
        sosStatusText = "Отправка SOS через SIM800L..."
        sosStatusColor = .red

        let location = "Широта: 55.7558, Долгота: 37.6173"

        let group = DispatchGroup()
        var successCount = 0

        for contact in selectedContacts {
            group.enter()
            let message = "SOS! Мне нужна помощь! Местоположение: \(location)"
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

        let location = "Моё местоположение: тестовые координаты"
        let message = "SOS! Мне срочно нужна помощь! \(location)"
        let recipients = selectedContacts
            .map { $0.phone.filter { $0.isNumber || $0 == "+" } }

        pendingMessage = message
        pendingRecipients = recipients
        showSmsComposer = true
    }
}


