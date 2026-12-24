# Stats Dashboard Redesign — Design

Date: 2026-12-24
Status: Proposed for approval
Scope: Statistics screens (`stats_page.dart` and its child widgets), PanAudio playback-history API polling, and the all-time Most Played page.

## Intent and why

The statistics area is meant to answer “what have I been listening to, and when?” but today it is slow to navigate, easy to misread, and sometimes wrong:

- Each of the four tabs owns its own fetch and polls the server on every arrow press, with no cache, request cancellation, loading state, or retry.
- Each tab has a different, undocumented date model (rolling 30 days, calendar month, last 7 days, single day) and several date bugs:
  - `PlaybackSongsMonthlyController.changeDate` skips a month, breaks for months <= 0, and ends at day 30 (missing 31st days and February edge cases).
  - Step arrows can navigate into future dates.
  - `PlaybackByArtistChart` shows “no data” when fewer than 7 artists exist and double-counts the artist at index 7 in its “Others” slice.
  - The PanAudio `/api/playback/historyByDate` and `/api/playback/historyartists` endpoints treat `endDate` as **exclusive**, while `/api/playback/historydays` treats it as **inclusive**. The current client does not account for this.
- The page indicator looks interactive but `onDotClicked` is empty.
- Loading states are blank centres (spinners commented out), errors are raw exception text, and there is no pull-to-refresh or offline/last-known data.
- `MostPlayedSongs` reads local Hive `playCount` instead of PanAudio’s playback history and indexes `songsList[0..8]`, crashing when fewer than 9 songs exist.
- The API already exposes more than the app uses: `/api/playback/history` returns all-time per-song plays/seconds, and `/api/playback/historydays` returns a complete daily series for a wide range — enough to drive summary cards, comparisons, and range filtering from a small cached dataset.

Success: a user opens Stats and immediately sees a trustworthy summary for a chosen period; every tab shows the same period; navigating between tabs and dates reuses cached data and feels instant; tapping charts/lists leads somewhere useful; failures have a clear retry path.

## Goals

- One shared stats data/cache layer over PanAudio GET endpoints, with correct half-open date handling and request de-duplication/cancellation.
- A consistent, interactive Statistics screen: shared period selector, summary header, four tabs (Day, Songs, Artists, Trend), working page indicator, explicit range labels, pull-to-refresh, loading/error/empty states.
- Better drill-downs: tappable trend bars open a day; day rows show time and skipped plays and open the album; song rows play the song or open its album; artist rows open the artist page.
- Use `/api/playback/history` for the all-time Most Played page (PanAudio) and eliminate per-row linear Hive scans.
- Preserve the existing entry points (Start page button, Stats app bar button to Most Played) and the existing Jellyfin stats support where the endpoints exist.

## Non-goals

- No backend changes, new API endpoints, or non-GET writes for playback data.
- No new third-party packages; use the existing `fl_chart`, `sizer`, `cached_network_image`, `http`, GetIt and Provider setup.
- No Subsonic statistics support (Subsonic already has no stats entry point).
- No changes to playback reporting or history recording.

## Anti-goals

- Refetching the same range when moving between tabs.
- Showing a blank screen or raw exception text while loading/failing.
- Presenting partial calendar periods next to full previous periods as if they were comparable.
- Hiding an artist chart just because the library has fewer than 7 artists.
- Mutating or depending on undefined server date-boundary behaviour.

## Constraints / verified API facts

Verified against `https://panaudio.connerpanaro.com/swagger/v1/swagger.json` and live GET calls:

| Endpoint | Returns | Date semantics |
|---|---|---|
| `GET /api/playback/playbackday?day=` | `PlaybackHistory[]` for one day, newest first; includes `seconds: 0` skip rows | date accepts `yyyy-MM-dd` and `MM-dd-yyyy` |
| `GET /api/playback/historydays?startDate=&endDate=` | `{day, totalSeconds}[]`; includes zero days | `endDate` **inclusive**; wide ranges work (e.g. full multi-year series) |
| `GET /api/playback/historyByDate?startDate=&endDate=` | `{songId, playbackCount, totalSeconds}[]` | `endDate` **exclusive** |
| `GET /api/playback/historyartists?startDate=&endDate=` | `{artistId, artistName, playCount, totalSeconds}[]` | `endDate` **exclusive** |
| `GET /api/playback/history` | all-time `{songId, playbackCount, totalSeconds}[]` for every song | no date params |

Other constraints:
- App code runs against `PanAudio`, `Jellyfin`, and `Subsonic`. `SubsonicHandler` throws on playback endpoints and Subsonic has no stats entry point. `JellyfinHandler` implements day history, song aggregates, and day totals, but `getPlaybackByArtists` throws `UnimplementedError`.
- PanAudio base URL comes from `GetStorage().read('serverUrl')`; `PanaudioRepo` methods currently use bare `http.get` with no timeout and swallow some errors.
- Jellyfin’s `getPlaybackDays` SQL query already selects `COUNT(*) AS PlayCount` alongside `TotalDuration`; the existing mapper drops it. Retaining it lets Jellyfin show a plays total without a separate artist request.
- Song display metadata lives in the local Hive `songs` box keyed by song ID; current code resolves each API row with `songsHelper.returnSongById`, a linear scan over all songs (`O(rows × library)`).
- Existing models: `PlaybackHistory`, `PlaybackDays`, `PlaybackArtists`, `PlaybackSongsMonthlyModel`; existing UI uses theme text styles, `sizer` dimensions, and `Card`/`canvasColor`.
- Tests are plain `flutter_test` unit tests (no widget-test harness for the full app).

## Approaches considered

1. **Incremental bug-fix pass** — keep four independent tabs and controllers, fix date maths, wire the dots, add loading states.
   - Pros: smallest diff; low risk to Jellyfin paths.
   - Cons: still four separate fetches/states, no shared range/summary, no caching/lazy loading, doesn't deliver the requested interaction improvement.
2. **Unified cached stats dashboard (chosen)** — shared stats service/controller with cached period windows, one summary + range header, four refactored tabs using the same period, lazy per-tab fetching, and fixed Jellyfin fallback.
   - Pros: best UX and performance; fixes all listed bugs; centralises date/API semantics in one tested place; still uses only existing GET endpoints.
   - Cons: larger refactor across stats widgets/controllers; requires careful state/share handling. Worth it because the current per-tab design is the root of the inconsistencies.
3. **Single scrolling analytics page** — stack summary, charts and lists on one long page without tabs.
   - Pros: simple mental model, no page indicator.
   - Cons: long page, heavy initial render, hard to scan on mobile, loses the current tabbed quick navigation, and still needs the same data/caching layer.
4. **Server-side aggregate endpoint** — would be cleanest for All-time/Year, but no such endpoint exists and backend work is out of scope; client-side aggregation from existing GETs is the available path.

Selected: **Approach 2**, as approved in conversation.

## Design

### 1. Period model and date ranges

Introduce a `StatsRange` enum: `today`, `week`, `month`, `year`, `all`.

All ranges end at today and are represented as half-open local `DateTime(start, endExclusive)` windows:

| Range chip | Window | Previous comparison window |
|---|---|---|
| Today | `[today 00:00, tomorrow 00:00)` | `[yesterday, today)` |
| Week | `[today-6d 00:00, tomorrow 00:00)` (last 7 days) | previous 7 days |
| Month | `[today-29d 00:00, tomorrow 00:00)` (last 30 days) | previous 30 days |
| Year | `[today-364d 00:00, tomorrow 00:00)` (last 365 days) | previous 365 days |
| All | `[2000-01-01, tomorrow)` (or all-time endpoints where available) | none; delta hidden |

Displayed labels use explicit dates, e.g. `Dec 18 – Dec 24, 2026`, so users always know what they are looking at. Rolling windows avoid comparing a partial calendar month/year with a full previous one.

**All-range trimming:** the wide daily response includes thousands of leading zero days. For `all`, trim leading zero days to the first day with listening for display/average purposes: the Trend chart starts at the first active month, and “daily average” is `totalSeconds / activeDayCount` (active = `totalSeconds > 0`). For Today/Week/Month/Year, average uses total seconds divided by the number of days in the window (including zero days). If there is no activity, average is 0 and the empty state is shown.

**Day tab vs range:** the Day tab is an independent day browser with its own focused day (default today). Navigating days there does not change the selected range, summary, or other tabs; changing the range does not move the focused day. The shared range selector drives Summary, Songs, Artists and Trend.

Date conversion belongs in the PanAudio data source, not the UI:
- `historyByDate` and `historyartists`: send `startDate = start`, `endDate = endExclusive` using `yyyy-MM-dd`.
- `historydays`: send `startDate = start`, `endDate = endExclusive - 1 day` (because this endpoint is inclusive).
- `playbackday`: send the focus day as `yyyy-MM-dd`.
- For bounded ranges, the daily-series request spans `[previousStart, endExclusive)` so the summary comparison can be computed locally with no extra request.

### 2. Data layer and caching

Add a `PlaybackStatsService` (registered via GetIt like existing controllers) and a `PlaybackStatsSource` interface with two implementations:

- **PanAudio source**: uses new/typed methods on `PanaudioRepo`:
  - `getPlaybackDays(start, endInclusive)` → existing `getPlaybackDays` with inclusive end.
  - `getPlaybackSongsInRange(start, endExclusive)` → existing `getPlaybackSongsMonthly` with corrected end.
  - `getPlaybackArtistsInRange(start, endExclusive)` → existing `getPlaybackArtists` with corrected end.
  - `getPlaybackCountsAllTime()` → new GET `/api/playback/history`.
  - `getPlaybackForDay(day)` → existing `playbackday`.
  - Repo playback GETs should use a shared helper with a timeout (e.g. 15s), URI query encoding, non-200 error handling, and `LogHandler` logging, and should prefer `yyyy-MM-dd` date strings.
- **Jellyfin source**: wraps the existing `JellyfinHandler` methods for day history, song aggregates and day totals. Retain `PlayCount` from the Jellyfin daily query in `PlaybackDays` (optional field) so the summary can show listening time and plays for Jellyfin without an artist fetch or eager song fetch. Artist aggregates are unsupported and return an explicit “not available” result (shown as a friendly empty state, not a request to the PanAudio repo). All-time range uses the same endpoints with the wide window. This preserves today’s Jellyfin day/songs/trend functionality without regressions.

Service behaviour:
- Cache per `(serverType, range, anchorDay)`:
  - daily series (current + previous periods),
  - artist aggregates,
  - song aggregates (loaded lazily),
  - day history keyed by `(serverType, date)`.
- In-memory session cache with a short TTL (e.g. 5 minutes); pull-to-refresh or the app-bar refresh button invalidates the current range cache and refetches. Keep the previous successful snapshot while a refresh is in flight so the screen does not blank. Cached stats are **not** persisted across app restarts; this is last-known session data, not an offline database.
- Refresh failure handling: an initial load with no data shows the error card with Retry; a failed refresh with previous data still on screen keeps the old data visible and shows a non-blocking stale/refresh-failed banner or snackbar with Retry.
- Deduplicate concurrent requests for the same key; track a generation/token for range/day changes and ignore stale responses that complete after the user has moved on.
- Hydrate song rows using one `Map<String, Songs>` built from the Hive songs box per load (or a cached map invalidated on sync), rather than `returnSongById` per row. Map unknown IDs to a placeholder song so history is not dropped.
- Expose loading/error/data state to the UI; log failures with `LogHandler` (as existing controllers do) and surface a retry action.

### 3. Stats controller and state

Add a `StatsController extends ChangeNotifier` owned by `StatsPage` (created in state, disposed with the page). State:
- `StatsRange selectedRange` (default `week`),
- current summary (total seconds, total plays, unique artists, delta vs previous period, range label),
- daily points for the current period and previous totals,
- songs/artists/day data per cache key with loading/error flags,
- selected tab index (0–3),
- focused day for the Day tab (default today),
- `refresh()` and `selectRange()`, `selectTab()`, `selectDay()` actions.

Fetching rules:
- Changing range loads the daily series + artist aggregates for the new window (needed for the summary header and Trend/Artists tabs) and clears/loads the song aggregate lazily.
- Day history is requested only when the Day tab is active (or initially if the Day tab is the initial tab), and only for the focused day.
- Switching tabs does not refetch data already cached for the current range.
- `PageView` neighboring pages are built but their widgets are presentational and do not trigger network loads unless the controller says that tab is active.
- `onPageChanged` updates `selectedTab` and triggers a lazy load for that tab; dot taps animate the `PageController`.

### 4. Screen layout and interactions

`stats_page.dart` structure:
```
AppBar: "Statistics"                      [Most Played] [Refresh]
SummaryHeader:
  Total listening time (e.g. 2h 14m) · Plays · Artists
  Delta badge (↑/↓ x% vs previous period)   range label
RangeSelector: [Today] [Week] [Month] [Year] [All]
SmoothPageIndicator (tappable)
PageView:
  [Day] [Songs] [Artists] [Trend]
```

Summary header:
- Formatted total time, total plays, and unique artists (unique artists may show “—” when the active server has no artist aggregates, i.e. Jellyfin).
- A delta badge is shown for **listening time only** (because only the daily series is fetched for both periods); no plays/artists delta. Delta is hidden for All and when there is no previous-period data.
- For Jellyfin, total time and plays come from the mapped daily series; artists metric is omitted/shown as unavailable.
- Uses `CanvasColor` card styling and existing text themes; responds to theme changes automatically.

Counts and skips:
- Server aggregates (`playbackCount`/`playCount`, `totalSeconds`) are authoritative for Summary, Songs and Artists. They include all recorded plays, including zero-second/short plays; the client does not recompute them from day rows.
- For the Day tab’s display only, “skipped” is defined as `seconds < 30`. Skipped plays remain counted in totals and remain visible in the list (muted style + “Skipped” label); zero-second rows are also shown, never silently dropped.

Day tab (day detail):
- Header with `‹` / date label / `›`, a date-picker button, and a “Today” shortcut; forward navigation disabled at today; no future dates.
- Shows day totals (listening time, plays, skipped count).
- Rows show start time `HH:mm`, song title, artist, album, duration `mm:ss`; rows with `seconds < 30` are visibly marked as skipped (muted style + label), while zero-second rows remain visible.
- Tap row opens the album (`SongsPage(albumId, artistId)`), preserving the current behaviour; long-press/overflow may also offer play.
- Empty state: “No plays on this day.”

Songs tab:
- Ranked list for the selected range, rank number + album art + title + artist + plays + listening time + share of range listening.
- Sort toggle (Plays default / Time); sorting happens locally on the fetched aggregate.
- Tap row plays that song (hydrated via Hive map → `StreamModel` → `MusicControllerProvider.addPlaylistToQueue`); a trailing album action opens the album page. If the song is missing from the local library, tapping opens its album when possible or is disabled.
- Uses `CachedNetworkImage` with existing error widget style; limit to a reasonable list length (e.g. top 100) with the existing scroll behaviour.
- Empty state: “No song plays in this range.”

Artists tab:
- Top 5 artists in a donut/pie chart plus an accurate “Others” slice (sum of remaining artists, counted once); no minimum-artist requirement. If total listening is zero, show the empty state instead of a zero-division chart.
- Ranked list under the chart: artist name, time, plays, share %, colour dot matching slice; use artist artwork from the existing image URL helper (`/api/artistArt?artistId=` for PanAudio) with a fallback.
- Tapping a slice or row opens `AlbumPage(artistId: artistName)` (existing convention).
- For Jellyfin, show “Artist playback stats are not available for this server.”

Trend tab:
- Summary row: range total, daily average, best day.
- Uses the already-loaded daily series; buckets adapt to range:
  - Today: single-day total or hourly detail message (no fake multi-day chart).
  - Week / Month: daily bars.
  - Year / All: monthly bucket bars (summed from daily points) so labels stay readable.
- Tooltips show formatted date + listening time; tapping a daily bar selects that day and switches to the Day tab (month buckets show tooltip only).
- Zero days remain in the series so gaps are visible; if every day is zero show empty state.
- Use the existing `fl_chart` bar chart with corrected indexing and adaptive bottom labels; no hardcoded demo `BarData` requirements beyond the widget.

Loading / error / refresh:
- Reusable loading placeholder (skeleton or subtle progress) and error card with message + Retry button; never blank.
- `RefreshIndicator` on each scrollable tab calls `controller.refresh()`; an app-bar refresh action does the same. During refresh keep old data visible with a thin progress indicator.

### 5. Most Played page

`MostPlayedSongs` becomes a consumer of `PlaybackStatsService` for PanAudio:
- Loads all-time song aggregates from `GET /api/playback/history`.
- Shows total plays/time, and a safe mosaic that renders up to 9 available album covers without indexing past the list length (works for <9 songs).
- List rows show rank, art, title, artist, plays, and time; tap plays the song from that list (same queue pattern as other pages); overflow/menu keeps existing album navigation.
- For non-PanAudio servers, keep the existing Hive `playCount` fallback (or equivalent) so Jellyfin Most Played still works.

### 6. Files and module boundaries (proposed)

- `lib/models/stats.dart` (or extend existing playback models): `StatsRange`, date-window helpers, `StatsSummary`, `DailyPoint`, `PlaybackCountRow`/mapped models as needed.
- `lib/services/playback_stats_source.dart` + `lib/services/playback_stats_service.dart` (or equivalent under `lib/helpers/` if preferred; keep one caching service and one source interface). Contains API date semantics, cache, id-map hydration, aggregation helpers, duration/date formatting.
- `lib/controllers/stats_controller.dart`: ChangeNotifier state for the screen.
- `lib/repos/panaudio_repo.dart`: typed playback GET methods + shared timeout/error helper; `getPlaybackHistoryAllTime`.
- `lib/widgets/stats_page.dart`: summary, range selector, indicator, PageView, controller wiring.
- `lib/widgets/playback_history_day_list.dart`, `playback_songs_monthly.dart`, `playback_by_artist_chart.dart`, `playback_days_chart.dart`: refactor into presentational tabs (or replace with focused widgets) that receive data/callbacks from the controller; no independent network fetches.
- `lib/widgets/most_played_songs.dart` (+ controller/service usage): all-time API-backed list with fallback.
- `lib/widgets/individual_song.dart` (if still used): accept a resolved song/duration model or keep only as presentational row; avoid per-row Hive open/linear scan.
- Old per-tab controllers can be retired once no longer referenced, or left temporarily delegating to the service if other code references them.

### 7. Testing and verification

- Unit tests for the service/helpers using a fake `PlaybackStatsSource`:
  - range window calculations for every `StatsRange` (including previous comparison window and All),
  - date serialization + end-exclusive/inclusive adjustment for each endpoint,
  - caching/deduplication (same range/tab doesn't refetch; refresh invalidates),
  - stale-response ignoring,
  - aggregation: summary totals/delta/unique artists, top-song sorting by plays/time, artist “Others” calculation (no duplicate index-7 artist), zero-data handling,
  - Hive id-map hydration (no per-row scans), unknown song fallback,
  - duration/date formatting edge cases (0s, <1m, hours, singular/plural).
- Existing tests must remain green (`flutter test --no-pub`).
- `flutter analyze --no-pub lib` must report no new errors (pre-existing warnings acceptable).
- Manual smoke checklist (documented in implementation): open Stats on PanAudio and verify range chips, summary delta, each tab, dot taps, day navigation/date picker, pull-to-refresh, error/retry via stopped server or bad URL, Jellyfin day/songs/trend fallback, and Most Played with <9 songs and API data.

## What is left to the builder

- Implement the service/source/controller and wire it into `StatsPage`; exact widget decomposition within the proposed files.
- Choose concrete skeleton/loading styling and empty-state copy consistent with the app’s translation/localisation style (prefer existing `localise()` keys or add strings in the language JSON files if needed; avoid hardcoded English where the rest of the page localises).
- Decide exact animation timings and layout spacing using `sizer` and theme tokens.
- Retire or adapt old controllers after confirming no other references.
- Resolve any PanAudio/Jellyfin edge cases discovered while implementing, keeping the API contract documented above.

## Decisions made in this design (for review)

- Rolling 7/30/365-day windows rather than partial calendar periods, with equal-length previous windows for comparisons.
- Delta badge is for listening time only; plays and artists show values without deltas.
- Server aggregates are authoritative for all play/time counts; “skipped” (`seconds < 30`) is a Day-tab display marker and does not change totals.
- Cache is in-memory per session (not persisted across restarts); failed refresh keeps stale data with a non-blocking error/retry indicator.
- `All` daily average uses active days (nonzero totals) and the Trend chart trims leading empty days/months.
- The Day tab’s focused day is independent of the shared range selector.
- Jellyfin summary shows time and plays from its daily series; artist aggregates are unsupported there.
- Range change prefetches daily series + artists (for the summary); songs and day detail load lazily per visible tab.
- `/api/playback/historydays` is fetched with `endExclusive - 1 day`; `/historyByDate` and `/historyartists` get `endExclusive` directly.
- All-time songs use `/api/playback/history`; all-time daily/artist views use the wide-window endpoints.
- Songs tap plays the song; day rows open the album; artist rows open the artist page; trend daily bars switch to that day.
- Jellyfin keeps day/song/trend support through a fallback source; artist stats show a clear unsupported state.
