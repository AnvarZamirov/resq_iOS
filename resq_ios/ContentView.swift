//
//  ContentView.swift
//  resq_ios
//
//  Created by Анвар Замиров on 3/5/26.
//

import SwiftUI

private enum ActiveSheet: Identifiable {
    case contacts
    case sms

    var id: Int {
        switch self {
        case .contacts: return 0
        case .sms: return 1
        }
    }
}

struct ContentView: View {
    @StateObject private var bluetoothService = BluetoothService()
    @StateObject private var viewModel: SOSViewModel
    @State private var showContacts = false
    @State private var activeSheet: ActiveSheet?

    init() {
        let bt = BluetoothService()
        _bluetoothService = StateObject(wrappedValue: bt)
        _viewModel = StateObject(wrappedValue: SOSViewModel(bluetoothService: bt))
    }

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.10, blue: 0.18)
                .ignoresSafeArea()

            VStack {
                // Верхние статусы
                VStack(alignment: .leading, spacing: 8) {
                    Text(bluetoothService.statusText)
                        .font(.system(size: 14))
                        .foregroundColor(bluetoothService.isConnected ? .green : .gray)

                    Button {
                        bluetoothService.connectToSim800L()
                    } label: {
                        Text("Подключить SIM800L")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .cornerRadius(8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)

                Spacer()

                // Статус SOS
                Text(viewModel.sosStatusText)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(viewModel.sosStatusColor)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)

                // Кнопка SOS
                Button(action: {
                    if !viewModel.isSendingSOS {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.sendEmergencySOS()
                        }
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.91, green: 0.27, blue: 0.38))
                            .frame(width: 200, height: 200)
                            .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 8)

                        VStack {
                            Text("SOS")
                                .font(.system(size: 48, weight: .black))
                                .foregroundColor(.white)
                            Text("Нажмите в случае беды")
                                .font(.system(size: 14))
                                .foregroundColor(.white)
                                .padding(.top, 8)
                        }
                    }
                    .scaleEffect(viewModel.isSendingSOS ? 0.9 : 1.0)
                }
                .padding(.vertical, 32)

                Spacer()

                HStack {
                    // Кнопка контактов (слева снизу)
                    Button {
                        showContacts = true
                    } label: {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                            .frame(width: 56, height: 56)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .clipShape(Circle())
                            .shadow(radius: 8)
                    }

                    Spacer()

                    // Кнопка настроек (справа снизу) – пока открывает те же контакты
                    Button {
                        showContacts = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                            .frame(width: 56, height: 56)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .clipShape(Circle())
                            .shadow(radius: 8)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onChange(of: showContacts) { value in
            if value {
                activeSheet = .contacts
            } else if activeSheet == .contacts {
                activeSheet = nil
            }
        }
        .onChange(of: viewModel.showSmsComposer) { value in
            if value {
                activeSheet = .sms
            } else if activeSheet == .sms {
                activeSheet = nil
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .contacts:
                ContactsView(
                    initialContacts: viewModel.selectedContacts
                ) { newContacts in
                    viewModel.saveContacts(newContacts)
                    showContacts = false
                }
            case .sms:
                SMSComposerView(
                    recipients: viewModel.pendingRecipients,
                    body: viewModel.pendingMessage
                ) { _ in
                    viewModel.isSendingSOS = false
                    viewModel.sosStatusText = "SOS отправлен (через SMS)"
                    viewModel.sosStatusColor = .green
                    viewModel.showSmsComposer = false
                }
            }
        }
    }
}

#Preview {
    ContentView()
}

