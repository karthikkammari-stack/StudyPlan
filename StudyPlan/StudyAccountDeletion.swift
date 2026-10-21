import Foundation

/// A bounded, server-acknowledged write: unlike an offline queued Firestore
/// write, this fails promptly so Finish account deletion can be retried.
enum StudyAccountDeletion {
    static func commit(uid: String, token: String, projectID: String) async throws {
        guard let project = projectID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let endpoint = URL(string: "https://firestore.googleapis.com/v1/projects/\(project)/databases/(default)/documents:commit") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let name = "projects/\(projectID)/databases/(default)/documents/users/\(uid)/state/plan"
        let body: [String: Any] = ["writes": [[
            "update": ["name": name, "fields": ["deleted": ["booleanValue": true]]],
            "updateTransforms": [["fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"]]
        ]]]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "StudyPlan.AccountDeletion", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "The server could not confirm deletion. Check your connection and the account-deletion rules, then retry."])
        }
    }
}
