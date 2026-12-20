# mt-ios

Native iOS app (SwiftUI) for [Missing Table](https://github.com/silverbeer/missing-table):
league tables, match scores, team follows, push notifications on score updates.
For club managers, fans and players. Read-only — live scoring stays in the Android app.

Linear: epic **MT iOS App**, repo label `MTI`.

## What's in the app

Login is required (MT is invite-only). Tabs, by role (ported from the web app):

| Tab | Who | What |
|---|---|---|
| **LIVE** | everyone, only while a match is live | live scoreboard + clock, activity stream, chat (Supabase Realtime) |
| **Table** | everyone | standings (GP W D L PTS) |
| **Matches** | everyone | week navigation, multi-select divisions (remembered), match view: scorers, cards, timeline, lineups |
| **Cups** | everyone | tournaments by season → group standings, matches by group and knockout round → match; large tournaments (MLS NEXT Fest) by age group and day, in venue-time kickoff slots, with league / conference / stage / group filters, team search and a conference-vs-conference table |
| **Rating** | everyone | Leaderboards: cross-conference Homegrown stat boards (U15–U19), one board at a time → team. Power Rating: the national or by-conference list, the pro academies' own list (U16–U19) → why a team is rated where it is, and how the rating works |
| **My Club** | club roles incl. club fans (parents) | club teams → Matches / Roster / Stats (Golden Boot) → player page |
| **Profile** | everyone | player card + season stats and editor (players), follows, notifications, switch account |

## Layout

| Path | What |
|---|---|
| `project.yml` | XcodeGen spec. The `.xcodeproj` is generated, never committed. |
| `App/` | SwiftUI app target (`com.missingtable`). |
| `AppTests/` | App unit tests (run on simulator). |
| `MTKit/` | Swift package: models + API client. No UIKit/SwiftUI — testable with `swift test`. |
| `scripts/` | `test.sh`, `run-sim.sh`, `sim-destination.sh`, `make-icon.swift` (app icon, see `design/icon/`). |
| `design/icon/` | App icon source: SVG layers for Icon Composer, font, how to regenerate. |

## Toolchain

- Xcode (from the App Store), then once:
  ```bash
  sudo xcode-select -s /Applications/Xcode.app
  sudo xcodebuild -license accept
  xcodebuild -runFirstLaunch
  xcodebuild -downloadPlatform iOS
  ```
  The standalone Command Line Tools are not enough — they lack the iOS SDK and simulator.
- `brew install xcodegen`

## Colours

MT's palette lives in `App/Sources/Shared/MtColours.swift`. It is generated in missing-table from
`frontend/design/colours.json` and shared with the web and Android apps. **Never edit it here**: change
`colours.json`, run `npm run colours:build` there, then copy the file over unchanged:

```bash
cp ../missing-table/frontend/design/MtColours.swift App/Sources/Shared/MtColours.swift
```

| For | Use |
|---|---|
| Links, icons, selected tab | `.tint` / `Color.accentColor` (`AccentColor` in the asset catalog: `mtBrand500` light, `mtBrand300` dark) |
| A fill behind white text (`.borderedProminent`, chips) | `.tint(.mtBrand500)`. Not the accent: white on its dark value is only 2.7:1 |
| Error text, "LIVE" as text | `mtDanger` |
| A red badge behind white text | `mtDangerSolid` |
| Postponed, overdue, in progress | `mtWarning` |
| A rating that went up or down | `Color.mtChange(.up)` |
| A win or loss | `Color.mtResult("W")`; as a fill, put `mtCard` text on it, not white |
| Match of the Day | `mtHighlight` for text, `mtAccent400` for the rail and tint |
| The pitch | `mtPitch` |

`mtResult`, `mtChange` and `mtHighlight` are this app's own, in `Color+MT.swift`. If the palette changes, update
`AccentColor` too: it is a copy of two of its values. Apple's text styles, controls and list backgrounds,
the yellow and red cards, and club and player colours stay as they are. Aim for at least 4.5:1 for text,
in light and dark.

## Run

```bash
swift test --package-path MTKit   # fast: models + client
scripts/test.sh                   # everything, on a simulator
scripts/run-sim.sh                # build + launch in the Simulator
xcodegen generate && open MissingTable.xcodeproj   # work in Xcode
```

## TestFlight

`.github/workflows/testflight.yml` archives a Release build and uploads it to TestFlight, on manual
dispatch or a `v*` tag. Signing is automatic via an App Store Connect API key; the build number is the
workflow run number.

One-time setup (needs the Apple Developer account):
1. App Store Connect → Users and Access → Integrations → App Store Connect API → new key with **Admin** role (cloud-managed distribution signing fails with App Manager).
2. Store it in 1Password `agents` vault, item `mt-ios-asc`, fields `key_id`, `issuer_id`, `team_id`, `private_key` (the `.p8` contents).
3. Create the app record in App Store Connect with bundle id `com.missingtable`.
4. `scripts/set-release-secrets.sh`, then `uv run --python 3.13 scripts/create-distribution-signing.py` (Apple Distribution certificate + App Store profile as Actions secrets; rerun yearly when the profile expires).
5. `gh workflow run TestFlight`, then add testers in App Store Connect → TestFlight → Internal Testing.
## Debug launch arguments

Debug builds read these (via `scripts/run-sim.sh <args>` or `xcrun simctl launch … <args>`) so screens can be
opened and screenshotted without tapping:

| Argument | Opens |
|---|---|
| `-MTTab live\|table\|matches\|cups\|ranking\|club\|profile` | that tab |
| `-club.selectedId <id> -MTTeam <id> -MTTeamSection roster\|stats` | a team page (My Club tab) |
| `-MTTournament <id>` | that tournament (with `-MTTab cups`; must be in the selected season) |
| `-MTMatch <id>` | a match, as from a notification |
| `-MTLiveMatch <id>` | the LIVE view for a match |
| `-MTTableTeam "IFA"` | that team from the Table, as a tap would (keeps the Table's filter) |
| `-MTStatsCompetitions "League,Flex"` | Stats tab with those competitions selected (with `-MTTeamSection stats`) |
| `-MTMatchesFilter YES` | the Matches filter sheet (with `-MTTab matches`) |
| `-ranking.view power -ranking.age U16` | the Power Rating (with `-MTTab ranking`) |
| `-MTRatingTeam 19` | that team's Power Rating details (with `-ranking.view power`) |
| `-MTRatingHow YES` | How the Power Rating works (with `-ranking.view power`) |
| `-MTEditProfile 1` | the profile editor |

## CI

GitHub Actions runs `swift test` (MTKit) and the app tests on a simulator. While Actions is unavailable
(SB-1254: account spending limit), PRs are merged after running the same checks locally:

```bash
swift test --package-path MTKit && scripts/test.sh
```

## Push notifications

Score updates arrive via APNs for teams you follow (backend: missing-table `notifications/apns_sender.py`).
Permission is requested after the first follow. Debug builds register as `sandbox`, release builds as
`production` — a mismatch makes Apple reject the token and the backend drops it.

Simulate a push in the Simulator (tapping it opens match 1):

```bash
xcrun simctl push booted com.missingtable push/goal.apns
```
