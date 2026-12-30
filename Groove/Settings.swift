import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var spotify: SpotifyModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("deckTheme") private var selectedTheme = DeckTheme.charcoal.rawValue
    @AppStorage("keepScreenAwake") private var keepAwake = true
    @AppStorage("recordMotion") private var recordMotion = true
    @State private var clientID = UserDefaults.standard.string(forKey: "spotifyClientID") ?? ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    HStack(spacing: 12) {
                        ForEach(DeckTheme.allCases) { theme in
                            Button { selectedTheme = theme.rawValue } label: {
                                VStack(spacing: 8) {
                                    Circle().fill(theme.plate).overlay {
                                        Circle().strokeBorder(theme.accent, lineWidth: selectedTheme == theme.rawValue ? 3 : 0)
                                        if selectedTheme == theme.rawValue {
                                            Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(theme.accent)
                                        }
                                    }.frame(width: 42, height: 42)
                                    Text(theme.name).font(.caption2).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain).accessibilityLabel(theme.name).accessibilityAddTraits(selectedTheme == theme.rawValue ? .isSelected : [])
                        }
                    }.padding(.vertical, 8)
                    Toggle("Keep display awake", isOn: $keepAwake)
                    Toggle("Decorative record motion", isOn: $recordMotion)
                }
                Section {
                    TextField("Spotify Client ID", text: $clientID)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button {
                        UIPasteboard.general.string = SpotifyModel.redirectURL
                    } label: {
                        HStack {
                            Text(SpotifyModel.redirectURL).font(.system(.footnote, design: .monospaced)).foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "doc.on.doc")
                        }
                    }
                    if spotify.connected {
                        Button("Disconnect Spotify", role: .destructive) { spotify.signOut() }
                    } else {
                        Button(spotify.connecting ? "Connecting…" : "Sign in with Spotify") { spotify.connect(clientID: clientID) }.disabled(spotify.connecting)
                    }
                    Text(spotify.status).font(.footnote).foregroundStyle(.secondary)
                    Link("Open Spotify Developer Dashboard", destination: URL(string: "https://developer.spotify.com/dashboard")!)
                } header: {
                    Text("Spotify account")
                } footer: {
                    Text("Use your existing developer Client ID. Register the callback above exactly in your Spotify app settings. Never enter a client secret or password here. The app uses Spotify's secure sign-in and stores tokens in the iPad Keychain. Spotify Premium and developer access may be required.")
                }
                Section {
                    Button(spotify.demo ? "Exit preview" : "Preview without connecting") {
                        if spotify.demo { spotify.signOut() } else { spotify.startDemo() }
                        dismiss()
                    }
                    .disabled(spotify.connected)
                } footer: {
                    Text("Groove is an independent playback remote. Spotify plays the music on your active device; Groove does not stream or download audio.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
