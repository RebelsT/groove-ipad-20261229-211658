import Foundation
import Combine
import SwiftUI
import AuthenticationServices
import CryptoKit
import Security
import UIKit

struct Song: Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let artwork: URL?
    let spotifyURL: URL?
    let duration: Double
}

struct Playback: Equatable {
    let song: Song?
    let playing: Bool
    let progress: Double
    let device: String
    let date: Date
    let restricted: Bool
    var position: Double {
        let elapsed = playing ? max(0, Date().timeIntervalSince(date)) : 0
        return min(song?.duration ?? 0, progress + elapsed)
    }
}

private struct PlayerResponse: Decodable {
    struct Device: Decodable { let name: String?; let is_restricted: Bool? }
    struct Item: Decodable {
        struct Artist: Decodable { let name: String }
        struct Art: Decodable { let url: String }
        struct Album: Decodable { let name: String?; let images: [Art]? }
        struct Show: Decodable { let name: String? }
        let id: String?
        let name: String
        let duration_ms: Int?
        let artists: [Artist]?
        let album: Album?
        let show: Show?
        let images: [Art]?
        let external_urls: [String: String]?
        var song: Song {
            Song(id: id ?? name, title: name, artist: artists?.map(\.name).joined(separator: ", ") ?? show?.name ?? "Spotify", album: album?.name ?? show?.name ?? "", artwork: (album?.images?.first?.url ?? images?.first?.url).flatMap { URL(string: $0) }, spotifyURL: (external_urls?["spotify"]).flatMap { URL(string: $0) }, duration: Double(duration_ms ?? 0) / 1000)
        }
    }
    let item: Item?
    let is_playing: Bool?
    let progress_ms: Int?
    let device: Device?
    var playback: Playback {
        Playback(song: item?.song, playing: is_playing ?? false, progress: Double(progress_ms ?? 0) / 1000, device: device?.name ?? "Spotify", date: Date(), restricted: device?.is_restricted ?? false)
    }
}

private struct StoredToken: Codable {
    let access: String
    let refresh: String
    let expiration: Date
    let clientID: String
}

private struct TokenResponse: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int
}

private enum Keychain {
    static let service = "com.groove.tablet.spotify"
    static func read() -> StoredToken? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "session", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(StoredToken.self, from: data)
    }
    static func save(_ value: StoredToken) throws {
        let data = try JSONEncoder().encode(value)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "session"]
        let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw AppError("Could not update the secure login.") }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw AppError("Could not save the secure login.") }
    }
    static func clear() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "session"]
        SecItemDelete(query as CFDictionary)
    }
}

private struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private enum SpotifyAPI {
    static let redirect = "groove-ipad://callback"
    static let callbackScheme = "groove-ipad"
    static func randomString() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        let status = bytes.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else { throw AppError("Unable to create a secure login request.") }
        return encode(Data(bytes))
    }
    static func encode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func challenge(_ verifier: String) -> String { encode(Data(SHA256.hash(data: Data(verifier.utf8)))) }
    static func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        func e(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        return Data(fields.sorted { $0.key < $1.key }.map { "\(e($0.key))=\(e($0.value))" }.joined(separator: "&").utf8)
    }
    static func exchange(_ fields: [String: String], clientID: String, fallbackRefresh: String? = nil) async throws -> StoredToken {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form(fields.merging(["client_id": clientID]) { a, _ in a })
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw AppError("Spotify could not authorize this session. Verify the Client ID, callback URL and your account access, then reconnect.") }
        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        guard let refresh = token.refresh_token ?? fallbackRefresh else { throw AppError("Spotify did not provide a refresh token. Please reconnect.") }
        return StoredToken(access: token.access_token, refresh: refresh, expiration: Date().addingTimeInterval(Double(token.expires_in)), clientID: clientID)
    }
}

@MainActor
final class SpotifyModel: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var playback: Playback?
    @Published private(set) var connected = false
    @Published private(set) var isBusy = false
    @Published private(set) var connecting = false
    @Published private(set) var status = "Connect Spotify to get started."
    @Published private(set) var demo = false

    static let redirectURL = SpotifyAPI.redirect
    private var token: StoredToken?
    private var authSession: ASWebAuthenticationSession?
    private var refreshTask: Task<StoredToken, Error>?
    private var rateLimitUntil = Date.distantPast
    private var updating = false
    private var revision = UUID()
    private var demoTrack = 0

    override init() {
        super.init()
        let clientID = UserDefaults.standard.string(forKey: "spotifyClientID") ?? ""
        if let saved = Keychain.read(), saved.clientID == clientID, !clientID.isEmpty {
            token = saved
            connected = true
            status = "Connecting to Spotify…"
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })?.windows.first(where: \.isKeyWindow) ?? scenes.flatMap(\.windows).first ?? UIWindow(frame: .zero)
    }

    func connect(clientID raw: String) {
        let clientID = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clientID.range(of: "^[a-fA-F0-9]{32}$", options: .regularExpression) != nil else {
            status = "Enter the 32-character Spotify Client ID (not the secret)."; return
        }
        guard !connecting else { return }
        signOut()
        connecting = true
        status = "Opening Spotify sign-in…"
        do {
            let verifier = try SpotifyAPI.randomString()
            let state = try SpotifyAPI.randomString()
            var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
            components.queryItems = [
                URLQueryItem(name: "client_id", value: clientID),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "redirect_uri", value: SpotifyAPI.redirect),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                URLQueryItem(name: "code_challenge", value: SpotifyAPI.challenge(verifier)),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "scope", value: "user-read-playback-state user-read-currently-playing user-modify-playback-state")
            ]
            let generation = revision
            let session = ASWebAuthenticationSession(url: components.url!, callbackURLScheme: SpotifyAPI.callbackScheme) { [weak self] callback, error in
                Task { @MainActor in
                    guard let self, self.revision == generation else { return }
                    defer { self.connecting = false; self.authSession = nil }
                    guard error == nil, let callback else {
                        self.status = "Spotify sign-in cancelled or unavailable."; return
                    }
                    guard callback.scheme == SpotifyAPI.callbackScheme, callback.host == "callback",
                          let values = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
                          values.first(where: { $0.name == "state" })?.value == state,
                          let code = values.first(where: { $0.name == "code" })?.value else {
                        self.status = "Spotify sign-in could not be verified."; return
                    }
                    do {
                        let fresh = try await SpotifyAPI.exchange(["grant_type": "authorization_code", "code": code, "redirect_uri": SpotifyAPI.redirect, "code_verifier": verifier], clientID: clientID)
                        guard self.revision == generation else { return }
                        try Keychain.save(fresh)
                        self.token = fresh
                        UserDefaults.standard.set(clientID, forKey: "spotifyClientID")
                        self.connected = true
                        self.status = "Connected"
                        await self.refresh()
                    } catch { if self.revision == generation { self.status = error.localizedDescription } }
                }
            }
            session.presentationContextProvider = self
            authSession = session
            if !session.start() { authSession = nil; connecting = false; status = "Could not open Spotify sign-in." }
        } catch { connecting = false; status = error.localizedDescription }
    }

    func signOut() {
        revision = UUID()
        authSession?.cancel(); authSession = nil
        refreshTask?.cancel(); refreshTask = nil
        token = nil
        Keychain.clear()
        connected = false
        demo = false
        connecting = false
        isBusy = false
        updating = false
        playback = nil
        status = "Connect Spotify to get started."
        rateLimitUntil = .distantPast
    }

    private func accessToken(force: Bool = false) async throws -> String {
        guard let current = token else { throw AppError("Connect Spotify first.") }
        if !force, current.expiration > Date().addingTimeInterval(60) { return current.access }
        if let task = refreshTask { return (try await task.value).access }
        let generation = revision
        let task = Task {
            try await SpotifyAPI.exchange(["grant_type": "refresh_token", "refresh_token": current.refresh], clientID: current.clientID, fallbackRefresh: current.refresh)
        }
        refreshTask = task
        defer { if revision == generation { refreshTask = nil } }
        let fresh = try await task.value
        guard revision == generation else { throw CancellationError() }
        try Keychain.save(fresh)
        token = fresh
        return fresh.access
    }

    private func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [], retried: Bool = false) async throws -> (Data, Int) {
        let generation = revision
        guard Date() >= rateLimitUntil else { throw AppError("Spotify is limiting requests. Retrying automatically shortly.") }
        let bearer = try await accessToken(force: retried)
        guard revision == generation else { throw CancellationError() }
        var components = URLComponents(string: "https://api.spotify.com/v1/" + path)!
        if !query.isEmpty { components.queryItems = query }
        var req = URLRequest(url: components.url!)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard revision == generation else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw AppError("Unexpected Spotify response.") }
        if http.statusCode == 401 && !retried { return try await request(path, method: method, query: query, retried: true) }
        switch http.statusCode {
        case 200...299: return (data, http.statusCode)
        case 401: throw AppError("Your Spotify session expired. Reconnect in Settings.")
        case 403: throw AppError("Spotify denied this request. Check Premium and the developer app's authorized users.")
        case 404: throw AppError("No active Spotify device. Start a song in Spotify first.")
        case 429:
            let seconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 30
            rateLimitUntil = Date().addingTimeInterval(max(5, seconds))
            throw AppError("Spotify is limiting requests. Retrying automatically shortly.")
        default: throw AppError("Spotify returned an error (\(http.statusCode)). Try again shortly.")
        }
    }

    func refresh() async {
        guard connected, !updating, !isBusy, Date() >= rateLimitUntil else { return }
        updating = true
        let generation = revision
        defer { if revision == generation { updating = false } }
        do {
            let (data, code) = try await request("me/player")
            guard revision == generation, connected else { return }
            if code == 204 || data.isEmpty {
                playback = nil; status = "Start a song in Spotify."
            } else {
                playback = try JSONDecoder().decode(PlayerResponse.self, from: data).playback
                status = playback?.song == nil ? "Start a song in Spotify." : "Connected"
            }
        } catch is CancellationError {} catch { if revision == generation { status = error.localizedDescription } }
    }

    func poll() async {
        while !Task.isCancelled {
            await refresh()
            do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
        }
    }

    private func command(_ endpoint: String, method: String = "PUT", query: [URLQueryItem] = []) async {
        guard connected, !isBusy, playback?.restricted != true else { return }
        let generation = revision
        isBusy = true
        do {
            _ = try await request("me/player/" + endpoint, method: method, query: query)
            try await Task.sleep(nanoseconds: 350_000_000)
        } catch is CancellationError {} catch {
            if revision == generation { status = error.localizedDescription; isBusy = false }; return
        }
        guard revision == generation else { return }
        isBusy = false
        await refresh()
    }

    func toggle() async {
        if demo { updateDemo(playing: !(playback?.playing ?? false), position: playback?.position ?? 0); return }
        await command(playback?.playing == true ? "pause" : "play")
    }
    func previous() async {
        if demo { demoTrack = (demoTrack + 2) % 3; updateDemo(playing: true, position: 0); return }
        await command("previous", method: "POST")
    }
    func next() async {
        if demo { demoTrack = (demoTrack + 1) % 3; updateDemo(playing: true, position: 0); return }
        await command("next", method: "POST")
    }
    func seek(_ seconds: Double) async {
        if demo { updateDemo(playing: playback?.playing ?? false, position: seconds); return }
        let clamped = min(max(0, seconds), max(0, (playback?.song?.duration ?? 0) - 0.1))
        await command("seek", query: [URLQueryItem(name: "position_ms", value: String(Int(clamped * 1000)))])
    }

    func startDemo() {
        signOut(); demo = true; status = "Demo mode · no audio"
        demoTrack = 0; updateDemo(playing: true, position: 72)
    }
    private func updateDemo(playing: Bool, position: Double) {
        let names = ["Blue Hour", "After the Rain", "Sunday Morning"]
        let song = Song(id: "demo-\(demoTrack)", title: names[demoTrack], artist: "The Listening Room", album: "Groove preview", artwork: nil, spotifyURL: nil, duration: 240)
        playback = Playback(song: song, playing: playing, progress: min(240, max(0, position)), device: "Demo", date: Date(), restricted: false)
    }
}
