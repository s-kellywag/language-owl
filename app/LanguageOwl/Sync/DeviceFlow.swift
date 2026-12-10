import Foundation

/// "Sign in with GitHub" by device flow. Needs the client id of a GitHub App that the learner registers under their
/// own account. The id is a build setting (GITHUB_CLIENT_ID in app/Config.xcconfig, which is gitignored) that reaches
/// the app through Info.plist; with no id the Settings screen offers the access-token fallback instead.
/// GitHub App user tokens expire after about 8 hours, so the access is renewed with the refresh token.
struct DeviceFlow {
    static var clientID: String {
        let v = (Bundle.main.object(forInfoDictionaryKey: "GitHubClientID") as? String ?? "").trimmingCharacters(in: .whitespaces)
        return v.hasPrefix("$(") ? "" : v
    }
    static var isAvailable: Bool { !clientID.isEmpty }

    struct Code: Equatable {
        var deviceCode: String
        var userCode: String
        var verificationURI: String
        var interval: Int
    }

    var session: URLSession = .shared

    private func post(_ url: String, _ form: [String: String]) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = form.map { "\($0.key)=\($0.value)" }.joined(separator: "&").data(using: .utf8)
        let (d, _) = try await session.data(for: r)
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
    }

    func start() async throws -> Code {
        let j = try await post("https://github.com/login/device/code", ["client_id": Self.clientID])
        guard let dc = j["device_code"] as? String, let uc = j["user_code"] as? String,
              let uri = j["verification_uri"] as? String else { throw SyncError.badResponse }
        return Code(deviceCode: dc, userCode: uc, verificationURI: uri, interval: (j["interval"] as? Int) ?? 5)
    }

    /// Polls until the learner confirms the code on GitHub, then keeps the access in the Keychain.
    func finish(_ code: Code, secrets: SecretStore) async throws {
        var wait = code.interval
        for _ in 0..<120 {
            try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
            let j = try await post("https://github.com/login/oauth/access_token", [
                "client_id": Self.clientID, "device_code": code.deviceCode,
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code"])
            if let t = j["access_token"] as? String { store(j, token: t, secrets: secrets); return }
            switch j["error"] as? String {
            case "authorization_pending": continue
            case "slow_down": wait += 5
            default: throw SyncError.refused
            }
        }
        throw SyncError.refused
    }

    /// Renews expiring access with the refresh token.
    func refresh(secrets: SecretStore) async throws {
        guard let rt = secrets.get(SecretKey.refreshToken) else { throw SyncError.refused }
        let j = try await post("https://github.com/login/oauth/access_token", [
            "client_id": Self.clientID, "grant_type": "refresh_token", "refresh_token": rt])
        guard let t = j["access_token"] as? String else { throw SyncError.refused }
        store(j, token: t, secrets: secrets)
    }

    private func store(_ j: [String: Any], token: String, secrets: SecretStore) {
        secrets.set(token, for: SecretKey.accessToken)
        secrets.set(j["refresh_token"] as? String, for: SecretKey.refreshToken)
        if let s = j["expires_in"] as? Double {
            secrets.set(String(Date().addingTimeInterval(s).timeIntervalSince1970), for: SecretKey.expiresAt)
        }
    }
}
