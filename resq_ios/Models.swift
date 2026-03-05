import Foundation

struct EmergencyContact: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var phone: String
    var relation: String

    init(id: UUID = UUID(), name: String, phone: String, relation: String = "Друг") {
        self.id = id
        self.name = name
        self.phone = phone
        self.relation = relation
    }
}

final class ContactsStore {
    static let shared = ContactsStore()

    private let defaults = UserDefaults.standard
    private let key = "emergency_contacts_v1"

    func load() -> [EmergencyContact] {
        guard let data = defaults.data(forKey: key) else { return [] }
        do {
            return try JSONDecoder().decode([EmergencyContact].self, from: data)
        } catch {
            print("ContactsStore load error: \(error)")
            return []
        }
    }

    func save(_ contacts: [EmergencyContact]) {
        do {
            let data = try JSONEncoder().encode(contacts)
            defaults.set(data, forKey: key)
        } catch {
            print("ContactsStore save error: \(error)")
        }
    }
}


