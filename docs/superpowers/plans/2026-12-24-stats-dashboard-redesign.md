# Stats Dashboard Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the four independently-polling stats tabs with one cached, period-aware dashboard (summary + range selector + Day/Songs/Artists/Trend tabs + fixed Most Played) over the existing PanAudio GET endpoints, while keeping Jellyfin fallback working.

**Architecture:** Add a `PlaybackStatsSource` abstraction (PanAudio and Jellyfin implementations) plus a `PlaybackStatsService` that owns cached range/day queries, hydration via one Hive song catalog, and aggregation helpers. A page-scoped `StatsController extends ChangeNotifier` drives presentational tab widgets; `StatsPage` renders the shared summary/range header and lazy-loads each tab’s data.

**Tech Stack:** Flutter/Dart, `http`, `get_storage`, `hive`, `get_it`, `fl_chart`, `sizer`, `cached_network_image`, `intl`, `provider`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-24-stats-dashboard-redesign-design.md`

## Global Constraints

- Only GET endpoints for playback stats; never add/modify write endpoints. Verified endpoints: `/api/playback/playbackday`, `/api/playback/history`, `/api/playback/historyByDate`, `/api/playback/historyartists`, `/api/playback/historydays`.
- PanAudio date semantics: `/api/playback/historyByDate` and `/api/playback/historyartists` treat `endDate` as **exclusive**; `/api/playback/historydays` treats `endDate` as **inclusive**. Serialize dates as `yyyy-MM-dd`.
- Ranges are half-open local `[start, endExclusive)` windows: Today = today; Week = last 7 days; Month = last 30 days; Year = last 365 days; All = `2000-01-01` → tomorrow.
- Delta badge is listening-time only; server aggregates are authoritative for plays/seconds; Day tab marks `seconds < 30` as Skipped without removing from counts.
- In-memory session cache only (no persistent/offline DB); refresh failure keeps existing data with a non-blocking retry indicator.
- Day tab focused day is independent of the shared range selector.
- Do not add third-party packages. Run `flutter test --no-pub` and `flutter analyze --no-pub lib` after tasks; pre-existing warnings are acceptable, no new analyzer errors.
- Do not commit untracked `android/build/` or `panaudio-analysis-report.html`.

## Review Focus

1. **Date boundaries/timezones/DST** — a play at 23:59 today must be included in Today, not duplicated/missed at the exclusive `endDate` boundaries.
2. **Rapid range/tab/day switching** — a slow response for an older selection must not overwrite the newer selection’s summary/tab data.
3. **Sparse/odd data** — zero activity, fewer than 7 artists and fewer than 9 songs, zero-second plays, previous period = 0, unknown song IDs missing from Hive must not crash or show division-by-zero/empty pages.
4. **Non-PanAudio servers** — Jellyfin keeps day/songs/trend support with no artist request and a friendly unsupported state; unknown/Subsonic server selection does not crash stats.
5. **Network failure/cache** — initial failure shows Retry; failed refresh preserves stale data; cached tabs are not refetched on switch; force refresh invalidates.

---

### Task 1: Stats models, date windows, formatting

**Files:**
- Create: `lib/models/stats.dart`
- Create: `lib/helpers/stats_formatting.dart`
- Test: `test/helpers/stats_formatting_test.dart`
- Test: `test/models/stats_test.dart`

**Interfaces:**
- Consumes: existing `ModelSongs` (`lib/models/songs.dart`).
- Produces:
  - `enum StatsRange { today, week, month, year, all }`
  - `class DateWindow { final DateTime start; final DateTime endExclusive; int get dayCount; }`
  - `DateWindow statsRangeWindow(StatsRange range, {DateTime? now})`
  - `DateWindow? statsPreviousWindow(StatsRange range, {DateTime? now})`
  - `class StatsDailyPoint { final DateTime day; final int totalSeconds; final int? playCount; }`
  - `class PlaybackSongTotal { final String songId; final int plays; final int totalSeconds; }`
  - `class PlaybackArtistTotal { final String? artistId; final String? artistName; final int plays; final int totalSeconds; }`
  - `class PlaybackDayEvent { final String songId; final DateTime playbackStart; final int seconds; }`
  - `class StatsSongRow { final String songId; final String title; final String artist; final String? album; final String? albumId; final String? artistId; final String? artUri; final int plays; final int totalSeconds; final ModelSongs? song; bool get inLibrary; }`
  - `class StatsArtistRow { final String? artistId; final String artistName; final int plays; final int totalSeconds; final String? artUri; }`
  - `class StatsDayEvent { final String songId; final DateTime playbackStart; final int seconds; final ModelSongs? song; bool get skipped; }` (`skipped` = `seconds < 30`)
  - `class StatsSummary { final int totalSeconds; final int? plays; final int? uniqueArtists; final double? deltaPercent; final String rangeLabel; bool get showDelta; }`
  - `class StatsDailyBundle { final List<StatsDailyPoint> current; final int previousTotalSeconds; final int? dailyPlayCount; final bool hasPrevious; }`
  - `String formatStatsDuration(int totalSeconds)` → `0s`, `45s`, `1m`, `1h`, `1h 30m`
  - `String formatClockDuration(int seconds)` → `mm:ss` (`65` → `01:05`, `3661` → `61:05`)
  - `String formatStatsRangeLabel(StatsRange range, DateWindow window)` → `Today` label `'Dec 24, 2026'`; multi-day `'Dec 18 – Dec 24, 2026'` / `'Dec 25, 2025 – Dec 24, 2026'`; all `'All time'`
  - `String formatStatsPercent(double value)` → rounded integer `%` (`12.6` → `'13%'`)

- [ ] **Step 1: Write failing tests** in `test/models/stats_test.dart`:
  - `statsRangeWindow` with `now = DateTime(2026, 12, 24, 15, 30)`:
    - today `.start == DateTime(2026,12,24)` and `.endExclusive == DateTime(2026,12,25)`
    - week `.start == DateTime(2026,12,18)` (7-day `dayCount`)
    - month `.start == DateTime(2026,11,25)` (30-day `dayCount`)
    - year `.start == DateTime(2025,12,25)` (365-day `dayCount`)
    - all `.start == DateTime(2000,1,1)`
  - `statsPreviousWindow` for today = `[Dec 23, Dec 24)`, week = `[Dec 11, Dec 18)`, month = `[Oct 26, Nov 25)`, year = `[Dec 25, 2025, Dec 25, 2024?)` (assert equal-length immediately preceding `[start - length, start)`), and `null` for `all`.
  - `StatsDayEvent.skipped` true for seconds 0 and 29, false for 30.
  - In `test/helpers/stats_formatting_test.dart`: exact outputs for duration/clock/percent cases above and exact range labels using `Intl.defaultLocale = 'en_US'`.

- [ ] **Step 2: Run tests to verify they fail** — `flutter test --no-pub test/models/stats_test.dart test/helpers/stats_formatting_test.dart` → fails because files/classes don't exist.

- [ ] **Step 3: Implement models and formatting**
  - Normalize `now` to local midnight (`DateTime(now.year, now.month, now.day)`) inside date helpers; use `Duration(days: 1)` for `endExclusive`.
  - Implement `StatsDailyBundle`, rows, summary classes as plain immutable data classes in `lib/models/stats.dart`.
  - Implement formatting helpers with `intl` `DateFormat`; `formatStatsDuration` rules from Interfaces block.

- [ ] **Step 4: Run tests** — same command → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/models/stats.dart lib/helpers/stats_formatting.dart test/models/stats_test.dart test/helpers/stats_formatting_test.dart
git commit -m "feat: add stats models, range windows and formatting helpers"
```

---

### Task 2: Playback API access, sources and Jellyfin play counts

**Files:**
- Modify: `lib/repos/panaudio_repo.dart` (playback GET methods + new all-time method)
- Modify: `lib/models/playback_days.dart`, `lib/helpers/mappers.dart` (optional `PlayCount`)
- Create: `lib/services/playback_stats_source.dart`
- Test: `test/services/playback_stats_source_test.dart`

**Interfaces:**
- Consumes: `lib/models/stats.dart`, existing `IHandler`, `Mappers`, `PanaudioRepo`, `DateTime.formatDateJellyfinQuery()` (`yyyy-MM-dd`).
- Produces:
  - `abstract interface class PlaybackStatsApi { Future<dynamic> getPlaybackDays(DateTime start, DateTime end); Future<dynamic> getPlaybackArtists(DateTime start, DateTime end); Future<dynamic> getPlaybackSongsMonthly(DateTime start, DateTime end); Future<dynamic> getPlaybackForDay(DateTime day); Future<dynamic> getPlaybackAllTime(); }`
  - `PanaudioRepo implements PlaybackStatsApi`; playback GETs use a shared `_getPlaybackJson(String path, {Map<String, String>? query, required String source, required String summary})` with 15s timeout, URI query encoding, non-200 throws, logs via `LogHandler`. New `getPlaybackAllTime()` calls `GET /api/playback/history`.
  - `abstract class PlaybackStatsSource { bool get supportsArtists; Future<List<StatsDailyPoint>> fetchDaily(DateTime start, DateTime endExclusive); Future<List<PlaybackArtistTotal>> fetchArtists(DateTime start, DateTime endExclusive); Future<List<PlaybackSongTotal>> fetchSongs(DateTime start, DateTime endExclusive); Future<List<PlaybackDayEvent>> fetchDay(DateTime day); Future<List<PlaybackSongTotal>> fetchAllTimeSongs(); }`
  - `PanAudioStatsSource(PlaybackStatsApi api, {String Function(String? artistId)? artistArtUriBuilder})`:
    - daily calls `api.getPlaybackDays(start, endExclusive - 1 day)` (server inclusive)
    - artists/songs call API with `endExclusive` directly (server exclusive)
    - day calls `api.getPlaybackForDay(day)`
    - all-time songs calls `api.getPlaybackAllTime()`
    - maps null/partial JSON rows defensively (skip rows without ids, default counts to 0); maps artist art via injected builder.
  - `JellyfinStatsSource(IHandler handler, {Mappers? mapper, String Function(String? artistId)? artistArtUriBuilder})`:
    - `supportsArtists => false`
    - daily maps `handler.getPlaybackByDays(...)` via Jellyfin mapper retaining optional `PlayCount`
    - songs maps `handler.getPlaybackSongsMonthly(...)`, day maps `handler.getPlaybackForDay(...)`, all-time songs uses wide `fetchSongs(DateTime(2000,1,1), now+1d)`
    - `fetchArtists` throws `UnsupportedError('Artist playback stats are not available for Jellyfin')` (controller checks `supportsArtists` and never calls it).
  - `PlaybackDays` gains optional `int? PlayCount`; `convertRawToPlaybackDaysJellyfin` populates it from the `PlayCount`/`[1]` column if present (otherwise 0/null).

- [ ] **Step 1: Write failing tests** in `test/services/playback_stats_source_test.dart` with a `FakePlaybackStatsApi` recording calls and returning canned lists:
  - `PanAudioStatsSource.fetchDaily(DateTime(2026,12,18), DateTime(2026,12,25))` records `getPlaybackDays` end argument `DateTime(2026,12,24)` (inclusive adjustment) and maps `day`/`totalSeconds`; result has `playCount == null`.
  - `PanAudioStatsSource.fetchArtists(start, endExclusive)` and `fetchSongs(start, endExclusive)` pass `endExclusive` unchanged.
  - `fetchDay` parses ISO `playbackStart`, keeps `seconds: 0` rows, and `fetchAllTimeSongs` calls `getPlaybackAllTime`.
  - `JellyfinStatsSource.supportsArtists == false`, `fetchArtists` throws `UnsupportedError`; Jellyfin source maps a fake handler's raw daily response retaining play counts and maps fake song rows using existing Jellyfin shapes.
  - Optional: repo helper test using a fake `http.Client` is not required if repo stays thin; at minimum verify `PanaudioRepo` implements `PlaybackStatsApi` and compile-time signature.

- [ ] **Step 2: Run tests** → FAIL (missing classes/methods).

- [ ] **Step 3: Implement repo playback helper/method, model/mapper `PlayCount`, and both source classes.** Do not change non-playback repo methods. Ensure `PanaudioRepo` still works with its existing constructor and `GetIt` logger; add `getPlaybackAllTime()` and keep existing playback method signatures used elsewhere.

- [ ] **Step 4: Run tests + analyzer** — `flutter test --no-pub test/services/playback_stats_source_test.dart` PASS; `flutter analyze --no-pub lib/repos lib/services lib/models lib/helpers` no errors.

- [ ] **Step 5: Commit**
```bash
git add lib/repos/panaudio_repo.dart lib/models/playback_days.dart lib/helpers/mappers.dart lib/services/playback_stats_source.dart test/services/playback_stats_source_test.dart
git commit -m "feat: add PanAudio and Jellyfin playback stats sources"
```

---

### Task 3: Cached PlaybackStatsService and aggregation helpers

**Files:**
- Create: `lib/services/playback_stats_service.dart`
- Create: `lib/helpers/stats_aggregations.dart`
- Modify: `lib/helpers/mappers.dart` (add `getArtistImageUrl(String? artistId)` helper if not present)
- Test: `test/services/playback_stats_service_test.dart`
- Test: `test/helpers/stats_aggregations_test.dart`

**Interfaces:**
- Consumes: Task 1 models/formatting, Task 2 `PlaybackStatsSource`.
- Produces in `lib/services/playback_stats_service.dart`:
  - `class StatsUnsupportedException implements Exception {}`
  - `Future<Map<String, ModelSongs>> defaultSongCatalogLoader()` — opens the Hive songs box and maps `Songs` → `ModelSongs` via `Mappers.convertHiveSongToModelSong`, keyed by song id.
  - `class PlaybackStatsService`:
    - Constructor `PlaybackStatsService({required PlaybackStatsSource source, Future<Map<String, ModelSongs>> Function()? songCatalogLoader, Duration cacheTtl = const Duration(minutes: 5), DateTime Function()? clock})`; when `songCatalogLoader` is omitted it uses `defaultSongCatalogLoader`.
    - `loadArtists` first checks `supportsArtists`; when false it throws `StatsUnsupportedException` without calling the source.
    - `bool get supportsArtists => source.supportsArtists`
    - `Future<StatsDailyBundle> loadDaily(StatsRange range, {bool forceRefresh = false})`
    - `Future<List<StatsArtistRow>> loadArtists(StatsRange range, {bool forceRefresh = false})` (throws `StatsUnsupportedException` when unsupported)
    - `Future<List<StatsSongRow>> loadSongs(StatsRange range, {bool forceRefresh = false})` (uses `fetchAllTimeSongs()` for `StatsRange.all`, else `fetchSongs(start, endExclusive)`)
    - `Future<List<StatsDayEvent>> loadDay(DateTime day, {bool forceRefresh = false})`
    - `Future<List<StatsSongRow>> loadAllTimeSongs({bool forceRefresh = false})`
    - `void invalidateRange(StatsRange range)`
    - `void invalidateDay(DateTime day)`
  - Cache key includes server source identity + range + anchor day (`clock()` normalized date) for range data, and date for day data. In-flight identical requests share one Future. TTL expiry refetches. `forceRefresh`/invalidate removes key(s) and catalog cache.
  - Daily loading calls source once for `[previousStart ?? start, endExclusive)` (for non-all), slices `current` to `[start, endExclusive)`, computes `previousTotalSeconds` from prior slice and `dailyPlayCount` by summing non-null `playCount` in current points; for `all`, previous = 0/`hasPrevious=false`.
  - Hydration: load catalog once per cache entry/TTL; map `PlaybackSongTotal` → `StatsSongRow` using catalog by id; unknown ids become `title: 'Unknown song'`, `artist: ''`, `song: null`, preserving counts. Hydrate day events similarly.
  - Artist rows add `artUri` from source-provided builder or `Mappers.getArtistImageUrl`.
- Produces in `lib/helpers/stats_aggregations.dart`:
  - `class ArtistSlice { final String label; final int totalSeconds; final double percent; final bool isOther; final StatsArtistRow? artist; }`
  - `List<ArtistSlice> buildArtistSlices(List<StatsArtistRow> artists, {int topCount = 5})` — top N by `totalSeconds` (stable order), one `'Others'` slice summing remaining once (no double-count of the boundary artist), no Others if <= topCount, empty list if artists empty or total <= 0.
  - `class TrendBucket { final DateTime start; final DateTime? day; final String label; final int totalSeconds; final bool isDaily; }`
  - `List<TrendBucket> buildTrendBuckets(List<StatsDailyPoint> points, StatsRange range)`:
    - Today/Week/Month: daily buckets, zero days included, covers exact range.
    - Year/All: monthly buckets; All trims leading empty days/months to first active month; Year covers months touched by window (or builder may trim leading empty for Year too if documented in test; keep All trimming required).
  - `double? computeDeltaPercent(int current, int previous)` — `null` when previous <= 0, otherwise `((current - previous) / previous) * 100`.
  - `double averagePerDay(int totalSeconds, List<StatsDailyPoint> points, StatsRange range)` — non-all divides by `range` window days; all divides by active day count; returns 0 for no active data.
  - `List<StatsSongRow> sortSongRows(List<StatsSongRow> rows, {required bool byTime})` — stable sort by `totalSeconds` or `plays` descending.

- [ ] **Step 1: Write failing tests**
  - Service tests with `FakePlaybackStatsSource` + fake catalog loader:
    - `loadDaily(week)` calls source once with previous-start → endExclusive, returns 7 current points and correct previous total; `loadDaily(all)` does not use previous.
    - `loadSongs` for `all` calls `fetchAllTimeSongs`; bounded range calls `fetchSongs` with window bounds; unknown song id becomes placeholder row with counts preserved.
    - `loadDay` hydrates known song and preserves `seconds: 0`; `forceRefresh` triggers a second source call; repeated cached calls do not.
    - Concurrent identical `loadSongs` calls share one source call (use a `Completer` in fake source and count invocations).
    - `supportsArtists == false` → `loadArtists` throws `StatsUnsupportedException`.
    - TTL expiry: use injectable clock / short TTL to assert refetch after expiry.
  - Aggregation tests:
    - 8 artists → 5 top + 1 Others; Others seconds = sum of remaining 3 exactly once; <7 artists returns all artists (no empty state/no Others); zero artists/total → empty.
    - Trend Week includes zero days (7 buckets), Month 30, Year/All monthly buckets, All trims leading zero months.
    - `computeDeltaPercent`: previous 0 → null; 100 vs 200 → -50; 150 vs 100 → 50.
    - `averagePerDay`: all uses active day count; week uses 7.
    - `sortSongRows` sorts by time vs plays.

- [ ] **Step 2: Run tests** → FAIL.

- [ ] **Step 3: Implement service and aggregation helpers.** Use a generic private `_CacheEntry<T>` with expiry and a `Map<String, Future<dynamic>> _inFlight` to dedupe; guard errors so failed futures are removed from cache/in-flight. For `all`, call source daily with window from `statsRangeWindow` and no previous.

- [ ] **Step 4: Run tests + analyzer** — PASS/no errors.

- [ ] **Step 5: Commit**
```bash
git add lib/services/playback_stats_service.dart lib/helpers/stats_aggregations.dart lib/helpers/mappers.dart test/services/playback_stats_service_test.dart test/helpers/stats_aggregations_test.dart
git commit -m "feat: add cached playback stats service and aggregation helpers"
```

---

### Task 4: StatsController state, lazy loading, refresh and stale-response handling

**Files:**
- Create: `lib/controllers/stats_controller.dart`
- Test: `test/controllers/stats_controller_test.dart`

**Interfaces:**
- Consumes: Task 1 models/formatting, Task 3 `PlaybackStatsService`.
- Produces:
  - `class StatsController extends ChangeNotifier`
    - Constructor `StatsController(this.service, {DateTime Function()? clock})`
    - Getters: `StatsRange get range`, `int get selectedTab`, `DateTime get focusedDay`, `StatsSummary? get summary`, `StatsDailyBundle? get dailyBundle`, `List<StatsArtistRow>? get artists`, `List<StatsSongRow>? get songs`, `List<StatsDayEvent>? get dayEvents`, `bool get loadingRange`, `bool get refreshing`, `bool get loadingDay`, `bool get loadingSongs`, `bool get loadingArtists`, `String? get rangeError`, `String? get dayError`, `String? get songsError`, `String? get artistsError`, `bool get artistsUnsupported`, `bool get hasRefreshError`, `bool get canGoNextDay`
    - `Future<void> init()` (loads daily + artists or unsupported state; loads day events because initial tab is 0)
    - `Future<void> selectRange(StatsRange next)` (updates range, clears range error, fetches daily + artists; if selectedTab == 1 also loads songs for new range; does not reload day events)
    - `Future<void> selectTab(int index)` (sets tab; lazily loads songs for tab 1 or day events for tab 0; tab 2 uses existing artists/unsupported; tab 3 uses daily bundle)
    - `Future<void> selectDay(DateTime day)` (clamp day <= today, update focusedDay, load day events)
    - `Future<void> refresh()` (force-refresh current range daily/artists + active tab data; keep prior data on failure and set `hasRefreshError`; clear on success)
    - `Future<void> retryCurrent()` (retry failed active-range or active-tab load)
    - `void dispose()`
  - Internal generation tokens `_rangeToken` and `_dayToken`: after each await, if token changed or controller disposed, ignore result. Summary built from daily + artists + formatting; `plays` falls back to `dailyBundle?.dailyPlayCount` (Jellyfin) and `uniqueArtists` is null when artists unsupported/unavailable; delta uses previous total; `rangeLabel` via `formatStatsRangeLabel`.

- [ ] **Step 1: Write failing tests** using a `FakePlaybackStatsSource` + real `PlaybackStatsService` (inject short/no TTL/clock):
  - `init` loads daily, artists (when supported) and day events; summary total/plays/artists/delta/rangeLabel correct; for unsupported artists: `artistsUnsupported == true`, `artists == null`, no artist source call, `summary.uniqueArtists == null`.
  - `selectRange(month)` updates summary/label; switching tabs `selectTab(1)` calls songs loader once; `selectTab(2)`/`selectTab(3)`/back to `selectTab(1)` does not refetch; `selectRange` while on Songs tab loads songs for new range.
  - `selectDay` clamps future dates to today and only reloads day; changing range does not change `focusedDay` or reload day events.
  - Stale response: use `Completer`s in fake source; call `selectRange(week)` then `selectRange(month)`; resolve week after month; summary stays month data.
  - Refresh failure: populate initial success, make fake throw, `refresh()` retains old summary and sets `hasRefreshError == true`; initial failure (no prior data) sets `rangeError != null` and `summary == null`; `retryCurrent()` after restoring fake clears error.
  - Plays fallback: daily points with `playCount` and unsupported artists → `summary.plays` equals summed daily plays.

- [ ] **Step 2: Run tests** → FAIL.

- [ ] **Step 3: Implement `StatsController`** with `ChangeNotifier.notifyListeners()` after state transitions; guard `_disposed` in async completions; catch errors and log via `LogHandler` only where service does not already log (controller may avoid double logging).

- [ ] **Step 4: Run tests + analyzer** — PASS/no errors.

- [ ] **Step 5: Commit**
```bash
git add lib/controllers/stats_controller.dart test/controllers/stats_controller_test.dart
git commit -m "feat: add stats controller with lazy loading and refresh handling"
```

---

### Task 5: Shared stats UI widgets (summary header, range selector, state views)

**Files:**
- Create: `lib/widgets/stats_summary_header.dart`
- Create: `lib/widgets/stats_range_selector.dart`
- Create: `lib/widgets/stats_state_views.dart`
- Test: `test/widgets/stats_shared_widgets_test.dart`

**Interfaces:**
- Consumes: Task 1 formatting/`StatsSummary`, `StatsRange`.
- Produces:
  - `class StatsSummaryHeader extends StatelessWidget { const StatsSummaryHeader({super.key, required this.summary, required this.loading}); }` — when `summary == null && loading` shows skeleton/“Loading stats…”; when summary present shows total time (`formatStatsDuration`), plays (`summary.plays ?? '—'`), artists (`summary.uniqueArtists ?? '—'`), range label, and delta badge only when `summary.showDelta` with `↑`/`↓` + `formatStatsPercent(delta.abs())`; uses Card/canvasColor + theme text styles.
  - `class StatsRangeSelector extends StatelessWidget { const StatsRangeSelector({super.key, required this.selected, required this.onChanged}); }` — horizontal scrollable ChoiceChip row for Today/Week/Month/Year/All; `onSelected: (v) => onChanged(range)`.
  - `class StatsLoadingView extends StatelessWidget { const StatsLoadingView({super.key, this.message}); }`
  - `class StatsErrorView extends StatelessWidget { const StatsErrorView({super.key, required this.message, required this.onRetry}); }` — message + Retry button.
  - `class StatsEmptyView extends StatelessWidget { const StatsEmptyView({super.key, required this.message}); }`

- [ ] **Step 1: Write failing widget tests** pumping `MaterialApp(home: Scaffold(body: ...))`:
  - Summary header renders `'2h 14m'`, `'27'`, `'12'`, `'Dec 18 – Dec 24, 2026'`, `'↑12%'`; with `plays: null` renders `'—'`; with `deltaPercent: -8.2` renders `'↓8%'`; with `deltaPercent: null` no arrow text.
  - Range selector tapping `'Month'` calls `onChanged(StatsRange.month)`; selected chip semantics/value reflected.
  - Error view tap Retry calls callback; empty view shows message.

- [ ] **Step 2: Run tests** → FAIL.

- [ ] **Step 3: Implement the three widget files** using `sizer` dimensions consistent with surrounding stats widgets and theme colors.

- [ ] **Step 4: Run tests** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/stats_summary_header.dart lib/widgets/stats_range_selector.dart lib/widgets/stats_state_views.dart test/widgets/stats_shared_widgets_test.dart
git commit -m "feat: add shared stats summary, range selector and state views"
```

---

### Task 6: Refactor Day tab to a presentational widget

**Files:**
- Rewrite: `lib/widgets/playback_history_day_list.dart`
- Modify/remove usage of `lib/widgets/individual_song.dart` only if needed (keep `SongsPage` navigation)
- Test: `test/widgets/playback_history_day_list_test.dart`

**Interfaces:**
- Consumes: Task 1 `StatsDayEvent`, formatting helpers; `CachedNetworkImage`; `SongsPage`.
- Produces:
  - `class PlaybackHistoryDayList extends StatelessWidget` with constructor:
    `const PlaybackHistoryDayList({super.key, required this.focusedDay, required this.events, required this.loading, required this.error, required this.canGoNext, required this.onPreviousDay, required this.onNextDay, required this.onToday, required this.onPickDay, required this.onRetry, required this.onTapEvent});`
    types: `DateTime focusedDay`, `List<StatsDayEvent> events`, `bool loading`, `String? error`, `bool canGoNext`, `VoidCallback onPreviousDay/onNextDay/onToday/onRetry`, `ValueChanged<DateTime> onPickDay`, `ValueChanged<StatsDayEvent> onTapEvent`.
  - UI: header with back arrow, formatted date, forward arrow (disabled when `!canGoNext`), date picker button (`showDatePicker` firstDate 2000 lastDate today), Today text button; day summary (total time from events, plays count, skipped count = events.where(skipped).length); loading/error/empty views; `RefreshIndicator`-compatible `ListView.builder` of event rows showing `HH:mm`, title/artist/album, `formatClockDuration(seconds)`, and “Skipped” label when `event.skipped`; row tap calls `onTapEvent` (StatsPage wires to open `SongsPage` when song/album exists).

- [ ] **Step 1: Write failing widget test** pumping `PlaybackHistoryDayList` with events: one 0s, one 15s, one 200s:
  - finds `'Skipped'` twice (or skipped count 2 and labels), durations `'00:00'`, `'00:15'`, `'03:20'`;
  - taps previous/next arrows and Today button, verifies callbacks; when `canGoNext: false` next IconButton disabled;
  - renders error view + Retry callback when `error != null`; empty view when no events.

- [ ] **Step 2: Run test** → FAIL.

- [ ] **Step 3: Implement the widget.** Set `AlwaysScrollableScrollPhysics()` on list so RefreshIndicator works when wrapped by StatsPage; use `ListView` with header items rather than nested scroll views.

- [ ] **Step 4: Run test** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/playback_history_day_list.dart test/widgets/playback_history_day_list_test.dart
git commit -m "feat: refactor day history tab into presentational widget"
```

---

### Task 7: Refactor Songs tab with sorting and play/album actions

**Files:**
- Rewrite: `lib/widgets/playback_songs_monthly.dart`
- Test: `test/widgets/playback_songs_monthly_test.dart`

**Interfaces:**
- Consumes: Task 1 `StatsSongRow`, formatting, Task 3 `sortSongRows`; `CachedNetworkImage`; Task 5 state views.
- Produces:
  - `class PlaybackSongsMonthly extends StatefulWidget`:
    `const PlaybackSongsMonthly({super.key, required this.songs, required this.totalSeconds, required this.loading, required this.error, required this.onRetry, required this.onPlay, required this.onOpenAlbum});`
    fields: `List<StatsSongRow> songs`, `int totalSeconds`, `bool loading`, `String? error`, `VoidCallback onRetry`, `void Function(StatsSongRow song, int index) onPlay`, `ValueChanged<StatsSongRow> onOpenAlbum`.
  - Local state `bool _sortByTime = false`; header toggle chips `'Plays'` / `'Time'`; list sorted via `sortSongRows(widget.songs, byTime: _sortByTime)`; rows show rank, album art, title, artist, plays, formatted time, share percent (`totalSeconds <= 0 ? 0 : row.totalSeconds/totalSeconds*100`); tap row calls `onPlay(row, index)`; trailing album icon button calls `onOpenAlbum(row)` (enabled if `row.album != null`); loading/error/empty states; `AlwaysScrollableScrollPhysics` for refresh.

- [ ] **Step 1: Write failing widget test**:
  - Given songs A (10 plays, 100s) and B (2 plays, 500s): default order A then B; tap `'Time'` → B then A; tap row A invokes `onPlay` with A/index; tap album icon invokes `onOpenAlbum`.
  - Loading/error/empty state renders appropriate view and Retry callback.

- [ ] **Step 2: Run test** → FAIL.

- [ ] **Step 3: Implement the widget** (use `StatsLoadingView`/`StatsErrorView`/`StatsEmptyView` and formatting helpers; keep list lazy with `ListView.builder`).

- [ ] **Step 4: Run test** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/playback_songs_monthly.dart test/widgets/playback_songs_monthly_test.dart
git commit -m "feat: refactor top songs tab with local sorting and actions"
```

---

### Task 8: Refactor Artists tab with correct Others slice and unsupported state

**Files:**
- Rewrite: `lib/widgets/playback_by_artist_chart.dart`
- Test: `test/widgets/playback_by_artist_chart_test.dart`

**Interfaces:**
- Consumes: Task 1 `StatsArtistRow`, formatting, Task 3 `buildArtistSlices`, Task 5 state views, `fl_chart` `PieChart`, `CachedNetworkImage`.
- Produces:
  - `class PlaybackByArtistChart extends StatelessWidget`:
    `const PlaybackByArtistChart({super.key, required this.artists, required this.loading, required this.error, required this.unsupported, required this.onRetry, required this.onTapArtist});`
    fields: `List<StatsArtistRow> artists`, `bool loading`, `String? error`, `bool unsupported`, `VoidCallback onRetry`, `ValueChanged<StatsArtistRow> onTapArtist`.
  - If `unsupported`: friendly message `'Artist playback stats are not available for this server.'` after header.
  - If loading/error/empty total: state views (empty `'No artist listening data for this range.'`).
  - Otherwise: donut/pie sized via `sizer` using `buildArtistSlices(artists, topCount: 5)` colors, no min-artist check; ranked list of all `artists` sorted by total seconds (reuse `sortSongRows`-style local sort or list already sorted) with color dot (top slices) / fallback, art image (if `artUri` non-empty, `CachedNetworkImage` with fallback icon), name, time, plays, share%; tapping row calls `onTapArtist(row)`. Pie touch/legend selection is optional visual highlight; row tap is required.

- [ ] **Step 1: Write failing widget test**:
  - With 3 artists: renders all 3 names (no “no data”/empty state), no `'Others'` text, tapping a row calls `onTapArtist`.
  - With 8 artists: `'Others'` appears exactly once; list contains all 8 artists.
  - `unsupported: true` shows friendly unsupported text and no pie chart.
  - Error shows Retry.

- [ ] **Step 2: Run test** → FAIL.

- [ ] **Step 3: Implement the widget** using `buildArtistSlices` for chart data only (avoid duplicate Others logic); ensure pie colors stable and no division by zero.

- [ ] **Step 4: Run test** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/playback_by_artist_chart.dart test/widgets/playback_by_artist_chart_test.dart
git commit -m "feat: refactor artist stats tab with fixed slices and unsupported state"
```

---

### Task 9: Refactor Trend tab with adaptive buckets and tappable days

**Files:**
- Rewrite: `lib/widgets/playback_days_chart.dart`
- Test: `test/widgets/playback_days_chart_test.dart`

**Interfaces:**
- Consumes: Task 1 `StatsDailyPoint`, `StatsRange`, formatting, Task 3 `buildTrendBuckets`, `averagePerDay`, Task 5 state views, `fl_chart` `BarChart`.
- Produces:
  - `class PlaybackDaysChart extends StatelessWidget`:
    `const PlaybackDaysChart({super.key, required this.points, required this.range, required this.loading, required this.error, required this.onRetry, required this.onTapDay});`
    fields: `List<StatsDailyPoint> points`, `StatsRange range`, `bool loading`, `String? error`, `VoidCallback onRetry`, `ValueChanged<DateTime> onTapDay`.
  - Summary row: range total (`formatStatsDuration(sum)`), daily average (`averagePerDay`), best day (date + time; blank when no activity).
  - Chart: buckets via `buildTrendBuckets(points, range)`. For Today (single bucket) render a clear single-day total card/bar or message instead of a misleading multi-day axis; Week/Month daily bars; Year/All monthly bars; include zero buckets in current range; All trims leading empty months. Adaptive bottom labels (weekday for Week, day number for Month, month short for Year/All); tooltip shows formatted date + duration; tapping a daily bar calls `onTapDay(bucket.day!)` (monthly buckets no day; tooltip only). If all zeros show empty state `'No listening activity in this range.'`; loading/error views.
  - Wrap content in scrollable with `AlwaysScrollableScrollPhysics` for RefreshIndicator.

- [ ] **Step 1: Write failing widget tests**:
  - Empty/all-zero points shows empty state.
  - Week data with mix of zero/active days shows total time, average, best day, and chart container; loading/error states work.
  - `onTapDay` wiring can be covered by exposing a keyed bar or testing `PlaybackDaysChart` with a single day and tapping its bar if feasible; otherwise add a test for a pure helper mapping bucket→day and rely on the existing pure aggregation test for buckets (document the widget test covers layout/state).

- [ ] **Step 2: Run test** → FAIL.

- [ ] **Step 3: Implement the widget** with `BarChartData(barGroups: ...)`, `maxY` safe when zero (guard empty state before chart), `SideTitles` formatting, `BarTouchData` tooltip/touch callback; remove unused AnimationController if not needed.

- [ ] **Step 4: Run test** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/playback_days_chart.dart test/widgets/playback_days_chart_test.dart
git commit -m "feat: refactor trend chart with adaptive buckets and day drill-down"
```

---

### Task 10: Rework StatsPage shell, wiring and dependency registration

**Files:**
- Rewrite: `lib/widgets/stats_page.dart`
- Modify: `lib/main.dart` (register `PlaybackStatsService` with source factory + catalog loader + artist art builder)
- Test: `test/widgets/stats_page_test.dart`

**Interfaces:**
- Consumes: Tasks 1–9 (`StatsController`, `PlaybackStatsService`, `PanAudioStatsSource`, `JellyfinStatsSource`, summary/range/state widgets, 4 tab widgets).
- Produces:
  - `StatsPage({super.key, this.controller})` optional `StatsController? controller` for tests; state creates controller from `GetIt.instance<PlaybackStatsService>()` when null (and owns/disposes it), otherwise uses injected controller without disposing.
  - In `main.dart` after registering handlers/repos: resolve serverType (`PanAudio` → `PanAudioStatsSource(GetIt.I<PanaudioRepo>(), artistArtUriBuilder: mappers.getArtistImageUrl)`; otherwise `JellyfinStatsSource(GetIt.I<IHandler>(instanceName: serverType), artistArtUriBuilder: mappers.getArtistImageUrl)`), register `PlaybackStatsService(source: source, clock: DateTime.now)` via `GetIt.I.registerSingleton<PlaybackStatsService>(...)` (its default catalog loader comes from `playback_stats_service.dart`). Add `getArtistImageUrl(String? artistId)` helper in `Mappers` for PanAudio (`/api/artistArt?artistId=`) and Jellyfin (`/Items/<id>/Images/Primary?...`) and pass it to sources.
  - StatsPage UI:
    - AppBar title `'statistics'.localise()`, actions: existing Most Played button (keep `Navigator.push` to `MostPlayedSongs`), refresh IconButton (`controller.refresh()`).
    - Body `AnimatedBuilder(animation: controller, ...)`:
      - `StatsSummaryHeader(summary: controller.summary, loading: controller.loadingRange)`
      - `StatsRangeSelector(selected: controller.range, onChanged: controller.selectRange)`
      - if `controller.hasRefreshError` show a compact stale/refresh-failed banner with `Retry` (`controller.retryCurrent`).
      - `SmoothPageIndicator` with `controller` `PageController`, `onDotClicked: (i) => _pageController.animateToPage(i, ...)` (works), count 4.
      - `Expanded(PageView.builder(controller: _pageController, onPageChanged: controller.selectTab, itemCount: 4, itemBuilder: ...))` returning:
        - index 0: `PlaybackHistoryDayList(focusedDay: controller.focusedDay, events: controller.dayEvents ?? const [], loading: controller.loadingDay, error: controller.dayError, canGoNext: controller.canGoNextDay, onPreviousDay: () => controller.selectDay(focusedDay - 1d), onNextDay: ... , onToday: () => controller.selectDay(today), onPickDay: controller.selectDay, onRetry: controller.retryCurrent, onTapEvent: open album if event.song?.albumId/artist available via `Navigator.push(SongsPage(...))`)` — wrap callback mapping to `SongsPage` using `event.song?.album`/`artist` (existing SongsPage expects album/artist names; use `ModelSongs.album`/`artist` or day event direct fields; add `StatsDayEvent` album/artist getters from `song`).
        - index 1: `PlaybackSongsMonthly(songs: controller.songs ?? const [], totalSeconds: controller.dailyBundle?.current.fold(0, (s,p)=>s+p.totalSeconds) ?? 0, loading: controller.loadingSongs, error: controller.songsError, onRetry: controller.retryCurrent, onPlay: _playSong, onOpenAlbum: _openAlbum)`; `_playSong` builds `StreamModel` via `Mappers.returnStreamModel(row.song!)` and calls `MusicControllerProvider.of(context, listen:false).addPlaylistToQueue` with list of available songs up to current index (matching existing top songs behaviour; if `row.song == null` no-op); `_openAlbum` navigates to `SongsPage(albumId: row.albumId? existing uses album title/artist names)`. **Important:** existing `SongsPage` takes `albumId`/`artistId` but uses them as album/artist names in `SongsController.onInit` (`returnSongsFromAlbum(artist, album)` compares names); follow existing callers' convention (`albumId: row.album ?? ''`, `artistId: row.artist`).
        - index 2: `PlaybackByArtistChart(artists: controller.artists ?? const [], loading: controller.loadingArtists, error: controller.artistsError, unsupported: controller.artistsUnsupported, onRetry: controller.retryCurrent, onTapArtist: (a) => Navigator.push(AlbumPage(artistId: a.artistName)))`
        - index 3: `PlaybackDaysChart(points: controller.dailyBundle?.current ?? const [], range: controller.range, loading: controller.loadingRange, error: controller.rangeError, onRetry: controller.retryCurrent, onTapDay: (d) { controller.selectDay(d); _pageController.jumpToPage(0); })`
      - wrap tab widgets with `RefreshIndicator(onRefresh: controller.refresh, child: ...)` where scrollable; each tab widget itself has `AlwaysScrollableScrollPhysics`; avoid nested PageView scroll conflict.
    - `initState`: create `PageController`, controller.init() (post-frame or direct after controller created; no context needed), dispose.
  - Start page/quick action entry points remain unchanged.

- [ ] **Step 1: Write failing widget test** `test/widgets/stats_page_test.dart` using a real `StatsController` + fake source (or fake service? `StatsController` takes service; fake source + service) and pump `Sizer`/`MaterialApp`/`StatsPage(controller: controller)`:
  - Pump and settle: summary/range selector/tab content appear for default Week; find `'Day'`/`'Songs'`/`'Artists'`/`'Trend'` labels (add simple semantics/labels in tabs for tests/accessibility).
  - Tap `'Month'` chip: controller range updates and summary range label changes; fake source records the correct month window query.
  - Tap page indicator dot for Songs or call page swipe; controller selectedTab updates and songs are loaded lazily (source call count increases once; switching back does not refetch).
  - Error: fake source throws on initial load → Retry button shown; tap Retry → data loads.
  - Ensure fake source not called for artists on Jellyfin source unsupported path (can be covered by controller test; optional widget test with fake unsupported source shows unsupported message on Artists tab).

- [ ] **Step 2: Run test** → FAIL.

- [ ] **Step 3: Implement `StatsPage` and `main.dart` registration/catalog/artist URL.** Replace old per-tab controllers usage; keep imports minimal. Ensure `StatsPage.initialPage/titleHeight` existing constructor params? Existing `StatsPage` has optional `initialPage`, `titleHeight`, `titleHeightCollapsed`; only `const StatsPage()` is used externally (`start_page_buttons.dart`). New constructor can keep `const StatsPage({super.key, this.controller})`; no callers pass old params (verify with grep before edit).

- [ ] **Step 4: Run tests + analyzer** — PASS/no errors.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/stats_page.dart lib/main.dart test/widgets/stats_page_test.dart
git commit -m "feat: rebuild stats page with cached range dashboard"
```

---

### Task 11: Rework Most Played page (all-time API + safe mosaic)

**Files:**
- Modify: `lib/widgets/most_played_songs.dart`
- Add: `lib/widgets/most_played_content.dart` (presentational list/mosaic for testability)
- Modify: `lib/controllers/most_played_songs_controller.dart` or keep as fallback loader
- Test: `test/widgets/most_played_content_test.dart`

**Interfaces:**
- Consumes: Task 1 `StatsSongRow`, Task 3 `PlaybackStatsService.loadAllTimeSongs`, Task 5 state views, existing `Mappers`/`MusicControllerProvider`.
- Produces:
  - `class MostPlayedContent extends StatelessWidget` with:
    `const MostPlayedContent({super.key, required this.songs, required this.loading, required this.error, required this.onRetry, required this.onPlay, required this.onOpenAlbum});`
    fields `List<ModelSongs>`? Better use `StatsSongRow` to keep counts/time; define `List<StatsSongRow> songs`, `VoidCallback onRetry`, `void Function(StatsSongRow row, int index) onPlay`, `ValueChanged<StatsSongRow> onOpenAlbum`; mosaic renders `songs.take(9)` items and does not index `songsList[0..8]`; list shows rank/title/artist/play count/time from row. Empty/loading/error views; safe for 0–3 songs.
  - `List<StatsSongRow> mostPlayedRowsFromModelSongs(List<ModelSongs> songs)` — pure adapter used by non-PanAudio fallback; maps `ModelSongs` → `StatsSongRow` with `plays: song.playCount ?? 0`, `totalSeconds: 0`, `song: song`.
  - `MostPlayedSongs` page: if serverType == `'PanAudio'`, load `GetIt.instance<PlaybackStatsService>().loadAllTimeSongs()`; else fallback loads existing `MostPlayedSongsController.onInit()` (Hive local) and adapts via `mostPlayedRowsFromModelSongs`. State holds loading/error/songs; `onPlay` maps available rows to `StreamModel` via `Mappers.returnStreamModel` and calls `addPlaylistToQueue` (matching current page); `onOpenAlbum` navigates to `SongsPage` like other pages (optional trailing action). Keep `Controls()` bottom nav and existing Scaffold/layout style; remove old `controller.songs` indexing.
  - `MostPlayedSongsController` can remain as non-PanAudio fallback (or replace with a small loader); no changes to quick action handler.

- [ ] **Step 1: Write failing tests**:
  - Widget test `most_played_content_test.dart`: with 3 songs renders 3 rows and mosaic container without RangeError; with 0 shows empty state; error shows Retry; tap row calls `onPlay(row, index)`; trailing album action calls `onOpenAlbum`; with 9+ songs mosaic shows 9 items (test by count/keys).
  - Unit test for `mostPlayedRowsFromModelSongs`: maps fields/playCount and tolerates null fields/empty list.

- [ ] **Step 2: Run tests** → FAIL.

- [ ] **Step 3: Implement `MostPlayedContent` + adapter and refactor `MostPlayedSongs`.** Preserve existing page imports/entry; use `Theme` and `Sizer` conventions. Ensure `StatsSongRow.song` for PanAudio is usable; if unknown song (no ModelSongs) skip/disable play.

- [ ] **Step 4: Run tests** → PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/most_played_songs.dart lib/widgets/most_played_content.dart lib/controllers/most_played_songs_controller.dart test/widgets/most_played_content_test.dart
git commit -m "feat: use PanAudio all-time history for most played page"
```

---

### Task 12: Retire old controllers and final verification

**Files:**
- Modify: `lib/main.dart` (remove old stats controller registrations)
- Delete if unreferenced: `lib/controllers/PlaybackByDaysController.dart`, `lib/controllers/playback_artists_controller.dart`, `lib/controllers/playback_history_day_list_controller.dart`, `lib/controllers/playback_songs_monthly_controller.dart`, `lib/widgets/individual_song.dart` (verify no references first; keep if used elsewhere)
- Modify: any lingering imports/usages found by grep.

- [ ] **Step 1: Verify references** with grep for each old controller/widget; remove registrations from `main.dart` and delete only files whose only references were old stats widgets. Keep `PlaybackDays`/`PlaybackArtists`/`PlaybackHistory` models if still used by mappers/other code.
- [ ] **Step 2: Run full tests** — `flutter test --no-pub` → all tests pass (existing + new).
- [ ] **Step 3: Run analyzer** — `flutter analyze --no-pub lib` → no errors (warnings pre-existing acceptable).
- [ ] **Step 4: Manual smoke checklist (report results):** Stats on PanAudio: range chips change summary/label; summary delta; Day tab navigation/date picker/today/disabled future, skipped labels; Songs sort play/album; Artists donut/list/Others and no `<7` empty bug; Trend buckets/tap day; dots tap and swipe; pull-to-refresh/refresh; stop server/bad URL → error+Retry and stale retention after success; Most Played with <9 songs; Jellyfin day/songs/trend + unsupported artists.
- [ ] **Step 5: Commit cleanup**
```bash
git add -A lib/main.dart lib/controllers lib/widgets
git commit -m "refactor: retire legacy stats controllers"
```
