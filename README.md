# Groove for iPad

An original, native SwiftUI Spotify playback remote and listening-room display for iPadOS 16 or later. Its decorative turntable is a locally drawn, original interface, not a copy of another app. It includes portrait and landscape layouts, a full-screen mode, five finishes, optional decorative record motion, a screen-awake setting, album artwork and remote playback controls.

Groove contains **no music or recorded audio**. Spotify plays music through its official app or Spotify Connect. Groove uses the official access-controlled Spotify Web API for metadata and remote commands. Live Spotify access depends on your account and developer app configuration.

## Build on Windows using GitHub Actions (no Mac)

1. Extract the entire ZIP. The `.github` folder must be included.
2. On your Windows computer, open PowerShell and check `gh auth status`. If needed, sign in with `gh auth login --web`. You also need Git.
3. In the extracted Groove-iPad folder, run `Build-Groove.cmd` (or run `powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Groove.ps1` in that folder).
4. Confirm PUBLIC only if you agree to publishing the project source. The script creates a new public repository under your GitHub account, starts a standard hosted Mac build, waits for it, and downloads `Output\Groove.ipa`. GitHub currently provides standard hosted runner time free for public repositories. You may instead create a repository and run the included workflow manually; private runner usage can consume your quota.
5. If a build fails, open the GitHub Actions run link printed by the script and inspect the compile logs.

This is **source code**, not a pre-built or signed IPA. The workflow compiles an unsigned device build and creates an IPA ready for Sideloadly. This project has not been compiled on macOS or tested on a physical iPad in the source preparation environment.

## Install on iPad

1. Plug the iPad into Windows via USB, unlock it, and trust the computer if prompted.
2. Open Sideloadly, choose the iPad, drag `Groove.ipa` into it, and sign using your Apple ID.
3. Enable automatic app refresh if desired. Use the same Apple ID and bundle identifier when refreshing or updating.
4. On the iPad, complete Developer Mode and developer-profile trust prompts if required.
5. Open Groove. Choose **Preview the player** to test the original interface without a Spotify connection.

Free Apple ID installations generally expire after seven days; Sideloadly can attempt to refresh automatically using your Windows computer if connected and set up. Free signing supports a limited number of sideloaded apps. No paid Apple Developer subscription is required.

## Connect Spotify

Spotify currently requires the owner of a Development Mode app to have Premium, and limits developers to one Client ID. Reuse your existing Spotify developer app rather than creating another one.

1. In https://developer.spotify.com/dashboard, open your existing Spotify developer app and go to Settings.
2. Add this callback URI exactly (do not remove your existing app's callbacks):

   `groove-ipad://callback`

3. Save. Make sure your Spotify account is an authorized user if the dashboard requires it.
4. Copy the **Client ID**, not the client secret.
5. In Groove on your iPad, open Settings, paste the Client ID, and tap **Sign in with Spotify**. Approve the requested scopes on Spotify's own sign-in page.
6. Start music in the Spotify app or on an active Spotify Connect device. Return to Groove; it polls playback state every five seconds while active.

Spotify access rules including account eligibility and endpoint restrictions are controlled by Spotify. Playback control requires a supported Spotify Premium account. Groove does not bypass any Spotify account restrictions or charges.

## Privacy and implementation

- OAuth Authorization Code with PKCE and a unique random state per login. The client secret is never requested.
- Credentials stay in the iPad Keychain; the public Client ID is stored in local app preferences.
- No third-party server, analytics, tracking, audio downloads, or built-in music.
- Album metadata and artwork are loaded from Spotify and link back to Spotify.
- Rate limit responses respect Retry-After; polling pauses when the app is not active.
- The record animation is decorative, not synchronized to track audio or beat.
- Disconnect from Settings to remove the stored tokens; revoke access via your Spotify account if needed.

## Build yourself on a Mac

Open `Groove.xcodeproj` in Xcode, select the Groove scheme and your iPad. Configure personal signing if installing directly. The GitHub workflow provides unsigned IPA packaging instead.

## Reference documentation

- https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security
- https://developer.spotify.com/documentation/web-api/concepts/authorization-code-pkce-flow
- https://developer.spotify.com/documentation/web-api/concepts/redirect_uri
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- https://sideloadly.io/faq

Independent app; not affiliated with Spotify, Apple, or MD Vinyl.
