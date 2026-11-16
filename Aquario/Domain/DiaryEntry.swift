import Foundation

struct DiaryEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var day: String
    var notes = ""
    var photo: Data?
}
