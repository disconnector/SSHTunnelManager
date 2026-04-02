import Foundation

struct BastionConfig: Codable, Equatable {
    var bastionHost: String
    var bastionPort: Int
    var bastionUser: String

    init(bastionHost: String = "", bastionPort: Int = 2222, bastionUser: String = "") {
        self.bastionHost = bastionHost
        self.bastionPort = bastionPort
        self.bastionUser = bastionUser
    }

    var isConfigured: Bool {
        !bastionHost.isEmpty && !bastionUser.isEmpty
    }
}
