import SwiftUI
import Contacts

struct ContactsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var allContacts: [EmergencyContact] = []
    @State private var selected: Set<EmergencyContact> = []
    @State private var isLoading = false
    @State private var permissionDenied = false
    @State private var newName: String = ""
    @State private var newPhone: String = ""

    let maxSelected = 3
    let onSave: ([EmergencyContact]) -> Void

    init(initialContacts: [EmergencyContact], onSave: @escaping ([EmergencyContact]) -> Void) {
        self.onSave = onSave
        _selected = State(initialValue: Set(initialContacts))
    }

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.10, blue: 0.18)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Верхняя панель
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Text("← Назад")
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .cornerRadius(8)
                    }

                    Text("Выберите экстренные контакты")
                        .foregroundColor(.white)
                        .font(.system(size: 20, weight: .bold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)

                // Панель с кнопкой и счетчиком
                HStack {
                    Button {
                        requestContacts()
                    } label: {
                        Text("Загрузить контакты")
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .cornerRadius(8)
                    }

                    Button {
                        resetSelection()
                    } label: {
                        Text("Очистить")
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.20, green: 0.20, blue: 0.28))
                            .cornerRadius(8)
                    }

                    Spacer()

                    Text("Выбрано: \(selected.count)/\(maxSelected)")
                        .foregroundColor(.gray)
                        .font(.system(size: 14))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                // Форма добавления контакта вручную
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Имя", text: $newName)
                            .textFieldStyle(.roundedBorder)
                            .foregroundColor(.white)
                            .tint(.white)
                        TextField("Телефон", text: $newPhone)
                            .keyboardType(.phonePad)
                            .textFieldStyle(.roundedBorder)
                            .foregroundColor(.white)
                            .tint(.white)
                    }

                    Button {
                        addManualContact()
                    } label: {
                        Text("Добавить")
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                            .cornerRadius(8)
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty ||
                              newPhone.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity((newName.trimmingCharacters(in: .whitespaces).isEmpty ||
                              newPhone.trimmingCharacters(in: .whitespaces).isEmpty) ? 0.5 : 1)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)


                if permissionDenied {
                    Text("Нет доступа к контактам. Разрешите доступ в настройках.")
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding()
                    Spacer()
                } else if isLoading {
                    ProgressView("Загрузка контактов...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .padding()
                    Spacer()
                } else {
                    List {
                        ForEach(allContacts) { contact in
                            ContactRow(
                                contact: contact,
                                isSelected: selected.contains(contact),
                                maxReached: selected.count >= maxSelected
                            ) { newState in
                                toggle(contact: contact, to: newState)
                            }
                            .listRowBackground(Color(red: 0.09, green: 0.13, blue: 0.24))
                        }
                    }
                    .scrollContentBackground(.hidden)
                }

                // Кнопка сохранения
                Button {
                    let result = Array(selected)
                    onSave(result)
                    dismiss()
                } label: {
                    Text("Сохранить контакты")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(red: 0.06, green: 0.20, blue: 0.38))
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
            }
        }
        .onAppear {
            if allContacts.isEmpty {
                requestContacts()
            }
        }
    }

    private func addManualContact() {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhone = newPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedPhone.isEmpty else { return }

        let contact = EmergencyContact(name: trimmedName, phone: trimmedPhone, relation: "Друг")

        // добавляем в общий список
        allContacts.append(contact)
        allContacts.sort { $0.name.lowercased() < $1.name.lowercased() }

        // если ещё не превышен лимит — сразу выделяем
        if selected.count < maxSelected {
            selected.insert(contact)
        }

        newName = ""
        newPhone = ""
    }

    private func toggle(contact: EmergencyContact, to newState: Bool) {
        if newState {
            if selected.count >= maxSelected && !selected.contains(contact) {
                return
            }
            selected.insert(contact)
        } else {
            selected.remove(contact)
        }
    }

    private func resetSelection() {
        selected.removeAll()
    }

    private func requestContacts() {
        isLoading = true
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { granted, _ in
            guard granted else {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.permissionDenied = true
                }
                return
            }

            DispatchQueue.global(qos: .userInitiated).async {
                self.loadContacts(from: store)
            }
        }
    }

    private func loadContacts(from store: CNContactStore) {
        let keys = [CNContactGivenNameKey,
                    CNContactFamilyNameKey,
                    CNContactPhoneNumbersKey] as [CNKeyDescriptor]

        let request = CNContactFetchRequest(keysToFetch: keys)
        var result: [EmergencyContact] = []

        do {
            try store.enumerateContacts(with: request) { contact, _ in
                guard let phone = contact.phoneNumbers.first?.value.stringValue,
                      !phone.isEmpty else { return }

                let name = "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespaces)
                let item = EmergencyContact(name: name.isEmpty ? phone : name,
                                            phone: phone,
                                            relation: "Друг")
                result.append(item)
            }
        } catch {
            print("Error fetching contacts: \(error)")
        }

        
        result.sort { $0.name.lowercased() < $1.name.lowercased() }

        DispatchQueue.main.async {
            self.isLoading = false
            self.permissionDenied = false
            self.allContacts = result
        }
    }
}

private struct ContactRow: View {
    let contact: EmergencyContact
    let isSelected: Bool
    let maxReached: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(contact.name)
                    .foregroundColor(.white)
                    .font(.system(size: 18, weight: .bold))
                Text(contact.phone)
                    .foregroundColor(.gray)
                    .font(.system(size: 14))
            }
            Spacer()
            Button {
                let newState = !isSelected
                if newState && maxReached && !isSelected {
                    
                    return
                }
                onToggle(newState)
            } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundColor(Color(red: 0.06, green: 0.20, blue: 0.38))
                    .font(.system(size: 24))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let newState = !isSelected
            if newState && maxReached && !isSelected {
                return
            }
            onToggle(newState)
        }
    }
}


