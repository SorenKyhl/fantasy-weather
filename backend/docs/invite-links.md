# Invite links

Contract version 1 (January 2, 2027). For lanes screens, globe and android (the app side) and lane cast (the picture).

## The link

`https://fantasy-snowfall-dev.web.app/j/<invite code>`

The code is the league's 6-character invite code. The app gets the link in two ways, both from the same setting (`INVITE_URL_BASE` of `fs-api`):

| Where | What |
| --- | --- |
| `POST /leagues` answer | `share_url`, next to `invite_code` |
| `app_config/mobile.invite_url_base` | `https://fantasy-snowfall-dev.web.app/j/`. For any league at any time: `invite_url_base + leagues/{id}.invite_code`. |

Never build the link from a host name in the app: a custom domain later is a change of that one setting.

The link is a secret like the code: whoever holds it can join while a seat is free. It is in no event and no log line. Do not put it in a client event.

## What the app does with a link

The app opens on `/j/<code>` (universal link on iOS, app link on Android) or on `fantasysnowfall://j/<code>` (the button on the invite page). It takes the code from the path and goes to the join step with the code filled in. The join itself is `POST /leagues/join` as before, after Google sign-in. Only the API says whether the code is valid.

What each platform needs:

| Platform | Needs | Owner |
| --- | --- | --- |
| iOS | Associated Domains entitlement `applinks:fantasy-snowfall-dev.web.app`; URL scheme `fantasysnowfall` | lane globe (`app/ios/`) |
| Android | An intent filter with `android:autoVerify="true"` for `https://fantasy-snowfall-dev.web.app/j/`; scheme `fantasysnowfall` | lane android |
| Flutter | Read the first link and later links, route to join | lane screens |

The scheme `fantasysnowfall` is new: the app does not register it yet. Until it does, "Open the app" on the page does nothing on a phone that has the app.

## The host

Firebase Hosting, default site of `fantasy-snowfall-dev`. The files are in `backend/hosting/`. `make hosting-dev …` publishes them ([deploy.md](deploy.md)). No server code runs there.

| Address | Answer |
| --- | --- |
| `/.well-known/apple-app-site-association` | 200, `application/json`, no redirect. App id `7JTEG44RSW.com.mcmackmedia.fantasysnowfall`, path `/j/*`. |
| `/.well-known/assetlinks.json` | 200, `application/json`. Package `com.mcmackmedia.fantasysnowfall`, with the SHA-256 of each signing key that may open links. |
| `/j/<anything>` | 200, the invite page. |
| `/` | A one-line page. |

### Signing keys for Android

`assetlinks.json` now holds the debug key of this Mac (`~/.android/debug.keystore`), which signs every build today: the release build type uses the debug key too. Before a real release, add the SHA-256 of the release key, and the one of Play App Signing if Google signs the app (Play Console → Setup → App signing). A build signed with a key that is not listed opens links in the browser.

### The invite page

For a person without the app. It shows the code in six boxes, "Open the app" (`fantasysnowfall://j/<code>`), and a store button. The store button is hidden and a line says the app is not in the App Store yet, until `STORE_URL` in `hosting/public/j.js` is set (TestFlight or App Store address).

The page never asks a server about the code, so it cannot confirm that a code exists. It shows a code only when it has the shape of one. Scripts and pictures load from the host itself only (Content-Security-Policy), and no Referer header leaves the page.

### Preview in messages

The page has Open Graph and Twitter tags: title, description, a picture (`/og.png`, 1200 × 630) and a 6-second video (`/og.mp4`). The two files and the tag texts are lane cast's; they show a sample matchup and no invite code. The preview is the same for every code, and a preview fetch joins nothing: the page runs no server code. There is no `og:url` and no canonical link, because the page is one static file for every code; without them a client keeps the address that was shared, so a tap on the card opens the invite. The addresses in the tags name the host: a custom domain later must change them too.

### Change the domain later

The name is "Fantasy Snowfall" everywhere on the page ("Fantasy Snow" is only the label under the app icon). For a custom domain (Michael names `fantasysnow.com`; not set up):

1. Add the domain to the Hosting site and wait for its certificate. The two association files have no host inside: they work as they are.
2. Replace `fantasy-snowfall-dev.web.app` in `hosting/public/j.html` (the preview tags; a test names the one host allowed there) and run `make hosting-dev`.
3. Release `fs-api` with `INVITE_URL_BASE=https://<domain>/j/`. New links use it at once; `app_config/mobile.invite_url_base` changes with the release.
4. The app adds the domain to its associated domains (iOS) and its intent filter (Android). Keep the old host there and on Hosting, so links that were already sent still open.

Apple caches the association file on its own servers, for up to a day or more. A change of the app id or the path reaches phones late. In a development build, `applinks:fantasy-snowfall-dev.web.app?mode=developer` reads the file directly.
