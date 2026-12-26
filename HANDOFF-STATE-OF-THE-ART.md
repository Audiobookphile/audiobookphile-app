# Audiobookphile App — State-of-the-Art Hardening Handoff (2026-12-26, wave 4)

## Where things stand

**main = `a0d18255`, all 4 CI checks SUCCESS** (merge of #49 player split;
#50 fixed the ci-rerun `--repo` bug first). The repaired auto-rerun proved
itself live on the main push run: attempt 1 Skip job was scheduler-cancelled,
attempt 2 requeued automatically, attempt 3 all green.

**Grandfather list is EMPTY.** The last oversized file, `AudioPlayerService`
(1188 lines), has been split into per-concern extensions; `swiftlint --strict`
now lints every `Sources/` file with no exclusions, and CI asserts that the
exclusion list stays empty (`scripts/verify-lint-baseline.sh`).

**Latest verification (local)**: 143 XCTests + 33 Swift Testing tests, 0
failures; `swiftlint --strict` 0 violations / 266 files; `actionlint` clean;
`shellcheck` clean on the new guard script.

## Landed (cumulative)

1. **API split** — `AudiobookphileAPI.swift` 1792→672 lines; `+Discovery/+Library/+Playback` extensions, top-level `KeychainManager` + `APIError`, DTOs in `Core/Models/APIDTOs.swift`.
2. **Race fixes** — `CacheSnapshotWriter`, `PreferencesSyncQueue`, hydration revisions (AppState), logout invalidation, true-LRU `CacheMemoryBox`, cover-loader generation tokens.
3. **Player** — single-mechanism timers, 11 redundant main-actor hops removed (3 documented as load-bearing), semantics byte-identical.
4. **Skip parity** — `OTPCodeFilter` (UTF-16 caps) for all six 2FA inputs; SearchView min-length uses `utf16.count`.
5. **View componentization** — SettingsView 1227→412, StatsView 837→242, AudioPlayerView 723→492, DownloadsView 1114→197 (DownloadService + models + row views).
6. **Player service split (wave 4)** — `AudioPlayerService.swift` 1207→219 lines of state/init, with verbatim per-concern extension files:
   - `AudioPlayerService+Session.swift` — close/request/start/auto-resume
   - `AudioPlayerService+Transport.swift` — play/pause/seek/rate/smart-rewind/retry
   - `AudioPlayerService+Queue.swift` — loadQueue/topUpQueue/makePlayerItem/URL resolution
   - `AudioPlayerService+Callbacks.swift` — all engine callbacks, seek-epoch machinery
   - `AudioPlayerService+Bookmarks.swift`, `+SleepTimer.swift`, `+Sync.swift`
   - `ProMotionManager` moved to `Core/UI/ProMotionManager.swift`
   Access-control change only: cross-file members went `private`→internal (`public private(set)`→`public internal(set)` for the seek epochs / `isPlayRequested`). No logic edited.
7. **Tests** — new Swift Testing suite `TrackIndexResolutionTests` (7 tests) pins the documented inclusive end-of-book invariant of `findTrackIndexAndOffset`.
8. **CI/workflows** — `scripts/verify-lint-baseline.sh` + `Lint Baseline Guard` step in the SwiftLint job (with step-tree wiring) + lefthook pre-commit hook. Guard fails if a `Sources/` path re-enters the `file_length` exclusion list.

## Known follow-ups (in priority order)

- Watch the wave-4 PR CI to green (CI runs `skip verify`, which is not available locally).
- Consider `#if` guard normalization only after verifying whether `SKIP` is defined in Fuse Android builds (do NOT churn 133 branches blindly).
- Keep Swift Testing suites on the supported subset (`@Test/@Suite/#expect/#require` — no parameterization per skip-fuse).
- Asc key rotation day is a 1-file edit (`scripts/asc-credentials.sh` reads env; fallbacks still inline in workflows).

## Gotchas for agents

- Never `swift build`/`swift test` at package root (Skip 1.9.x graph duplication); use `xcodebuild build-for-testing -scheme Audiobookphile -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO -quiet` to compile, and `xcodebuild test -scheme App -destination "platform=iOS Simulator,name=<iPhone>"` to run tests (the `Audiobookphile` scheme has no test action).
- Strict Conventional Commits enforced by commit-msg hook; pre-commit builds; pre-push runs full suite + security audit.
- Swift extensions cannot add stored properties: new state belongs in the class declaration, only methods in `AudioPlayerService+*.swift`.
- The skipped-update from `Task.sleep` loops: prefer Timers in player (Skip-transpiles today; keep single mechanism).
