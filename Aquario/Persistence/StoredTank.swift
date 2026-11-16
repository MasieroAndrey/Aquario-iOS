import Foundation
import SwiftData

@Model final class StoredTank {
    @Attribute(.unique) var id: UUID
    @Attribute(.externalStorage) var payload: Data
    init(id: UUID, payload: Data) { self.id = id; self.payload = payload }
}
