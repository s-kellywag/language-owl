import Foundation

enum SyncError: Error, Equatable {
    case notConfigured
    case refused            // 401 or 403: the sign-in is no longer valid
    case forbiddenPath      // the app writes only under answers/
    case http(Int)
    case badResponse
}

/// GitHub REST contents API against the learner's private data repository. Writes only under answers/.
struct GitHubClient: RemoteWriter {
    var repo: String                 // "owner/name"
    var token: String
    var session: URLSession = .shared

    static let writableFolder = "answers/"

    private func request(_ path: String, method: String = "GET", body: Data? = nil) throws -> URLRequest {
        let parts = repo.split(separator: "/")
        guard parts.count == 2, !token.isEmpty,
              let url = URL(string: "https://api.github.com/repos/\(parts[0])/\(parts[1])/contents/\(path)") else {
            throw SyncError.notConfigured
        }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        r.httpBody = body
        return r
    }

    private func status(_ resp: URLResponse) throws -> Int {
        guard let h = resp as? HTTPURLResponse else { throw SyncError.badResponse }
        if h.statusCode == 401 || h.statusCode == 403 { throw SyncError.refused }
        return h.statusCode
    }

    private func sha(of path: String) async throws -> String? {
        let (data, resp) = try await session.data(for: try request(path))
        let code = try status(resp)
        if code == 404 { return nil }
        guard code == 200 else { throw SyncError.http(code) }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["sha"] as? String
    }

    /// Reads a file (sessions/ or corrections/); nil when it does not exist yet.
    func get(path: String) async throws -> Data? {
        var r = try request(path)
        r.setValue("application/vnd.github.raw+json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: r)
        let code = try status(resp)
        if code == 404 { return nil }
        guard code == 200 else { throw SyncError.http(code) }
        return data
    }

    func put(path: String, data: Data) async throws {
        guard path.hasPrefix(Self.writableFolder), !path.contains("..") else { throw SyncError.forbiddenPath }
        var body: [String: Any] = ["message": "Answers \(path)", "content": data.base64EncodedString()]
        if let s = try await sha(of: path) { body["sha"] = s }
        let json = try JSONSerialization.data(withJSONObject: body)
        let (_, resp) = try await session.data(for: try request(path, method: "PUT", body: json))
        let code = try status(resp)
        guard code == 200 || code == 201 else { throw SyncError.http(code) }
    }
}
