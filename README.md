# WealthOS iOS

Native SwiftUI client for the existing WealthOS NestJS API.

The app name is intentionally temporary — branding will be updated once the final name is chosen.

## What’s included

- Sign in, Google Sign-In, and account registration
- Keychain-backed access token with automatic API refresh-cookie flow
- Home monthly summary from `GET /review/monthly`
- Transactions list with type filter, pull-to-refresh, tap-to-edit, and swipe-to-delete
- Add and edit transactions using accounts, categories, and subcategories from the API; choose date and time, and transfers choose both a From and To account
- Accounts tab with balance summary, grouped accounts, and create/edit/delete
- Categories screen (from Accounts and Settings) with nested subcategories, usage counts, type filter, create/edit/delete, and subcategory sync from existing transaction history
- Settings with appearance (System / Light / Dark), API server override, and sign out
- iOS 26 Liquid Glass styling: native glass tab bar, glass cards and buttons, glass inputs, and an adaptive background (material fallback on iOS 17–18)
- Temporary WealthOS app icon (gradient + rising-chart mark)
- Loading, empty, offline, and retry states with a live network monitor
- VoiceOver accessibility labels, values, hints, selected traits, and announcements for errors/toasts

## UI libraries

Swift Package Manager dependencies:

- [PopupView](https://github.com/exyte/PopupView) — toast notifications (MIT)
- [ButtonKit](https://github.com/Dean151/ButtonKit) — async buttons with loading and error states (MIT)
- [GoogleSignIn-iOS](https://github.com/google/GoogleSignIn-iOS) — official Google Sign-In SDK and SwiftUI button (Apache 2.0)

The tab bar uses the native SwiftUI `TabView`, so it automatically adopts the system Liquid Glass appearance on iOS 26+.

## Security notes

- Release builds require HTTPS and do not include the local-network App Transport Security exception.
- Debug builds permit HTTP only for localhost, `.local`, or private-network development hosts.
- Changing the API server clears the stored access token and refresh cookie; sign in again on the selected server.
- Access tokens are stored in the device-only Keychain and are available only while the device is unlocked.

## Google Sign-In setup

Google Sign-In uses the native GoogleSignIn SDK and is configured for an iOS OAuth client with Bundle ID `com.wealthos.ios`.

`Config/Info.plist` contains:

- `GIDClientID` — the iOS OAuth client ID.
- A reversed-client-ID URL scheme matching `GIDClientID`.
- `GIDServerClientID` — the web OAuth client ID used by the API, so the returned ID token's audience matches `GOOGLE_CLIENT_ID` on `POST /auth/google`.

If you change the bundle identifier (for example for personal team signing), create an iOS OAuth client in Google Cloud Console for the new bundle ID, then update `GIDClientID` and the URL scheme in `Config/Info.plist`. Reinstall the app after changing the URL scheme.

## Requirements

- Xcode 26+ (project uses Xcode 16+ synchronized groups)
- iOS 17+ deployment target
- Existing WealthOS API

Accept the Xcode license once if xcodebuild reports that it is not agreed:

```sh
sudo xcodebuild -license
```

## Open & run

1. Open `WealthIOS.xcodeproj` in Xcode.
2. Select the `WealthIOS` scheme and an iPhone simulator.
3. Run.

Default API server: `https://wealthos-api.vercel.app`

To use a local API, open **Server settings** on the sign-in screen or **Settings → API server**:

- Simulator: `http://localhost:5001`
- Physical device: `http://<your-mac-lan-ip>:5001`

Local HTTP is allowed via `NSAllowsLocalNetworking`; the API server must be bound to `0.0.0.0` or reachable on the LAN for a physical device.

## Auth design

- Access token is stored in the iOS Keychain.
- Refresh token remains in the existing API `httpOnly` cookie. `URLSession` shares `HTTPCookieStorage` so `POST /auth/refresh` works with the existing cookie-based API.
- Requests include the `x-requested-with: wealthos` CSRF header required by refresh/logout.
- Automatic refresh runs once on `401`, then retries the original request.

## Local API cache

- Accounts, categories, category usage, subcategories, transactions, and monthly reviews are cached in an app-private SwiftData store.
- Fresh entries are reused for five minutes; when the network is unavailable, entries up to 30 days old can be shown as a fallback.
- A cached user profile lets a previously authenticated session open offline; server writes still require a connection.
- Pull-to-refresh forces a server fetch, and successful writes invalidate the signed-in user's cached responses.
- Cache entries are scoped to the API server and signed-in user, stored with complete file protection, excluded from backups, and not synced with CloudKit. Signing out or changing servers clears the cache.

## API endpoints used

- `POST /auth/login`, `POST /auth/register`, `POST /auth/google`, `POST /auth/refresh`, `POST /auth/logout`, `GET /auth/me`
- `GET /review/monthly?month=YYYY-MM`
- `GET /transactions?limit=100&type=expense|income|transfer`
- `POST /transactions`, `DELETE /transactions/:id`
- `GET/POST /accounts`, `PATCH/DELETE /accounts/:id`
- `GET/POST /categories`, `GET /categories/usage`, `PATCH/DELETE /categories/:id`

## Notes

- Money is handled as integer paise throughout; input is converted with `Decimal` and never `Double`.
- When the final app name is chosen, update `CFBundleDisplayName`, bundle identifier, Xcode project/target names, and the Keychain service if desired.
