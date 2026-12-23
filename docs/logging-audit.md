# Playback Logging Audit

Date: 2026-12-23

## 1. Logging setup before this change

The only user-facing logging screen was the Log Box page (`lib/widgets/log_box.dart`).
It read entries from the Hive `logs` box and rendered `logMessage` on a coloured
background.

Components involved:

- `lib/models/log.dart` / `lib/hive/classes/log.dart`: `LogModel` and Hive `Log`
  stored only `id`, `logType`, `logMessage` and `logDateTime`.
- `lib/handlers/logger_handler.dart`: generated an ID and wrote a `Log` row.
  It reopened the box on every write, did not await the Hive write, created
  separate handler instances in different classes, and swallowed failures in an
  empty catch.
- `lib/hive/helpers/log_hive_helper.dart`: opened `logs` and appended/cleared rows.
- `lib/controllers/log_box_controller.dart`: loaded and filtered logs for the page.
- `lib/widgets/settings_page.dart`: linked to Log Box and contained an unused
  helper that copied only messages into a hidden controller.
- Log types were inconsistent (`"Error"`/`"ERROR"`, `"Log"`/`"INFO"`), so the
  Log Box filters could miss entries.

Main weaknesses:

- No technical detail, stack trace, source location or request/song context.
- Empty, commented-out, or `print`-only catch blocks throughout playback,
  networking, download and storage code.
- No handling/logging for uncaught Flutter, platform or async errors.
- Playback entry points had no error capture around player setup, queue
  creation, seeking, skipping, playback reporting or token/URL resolution.
- No way to export logs for a bug report.

## 2. Playback and error-handling inventory

### Playback core

| File | Playback/error touchpoints | Handling |
| --- | --- | --- |
| `lib/controllers/music_controller.dart` | Audio player setup, `errorStream`, `playbackEventStream`, position/buffer/index/playing/processing-state listeners, `initAudioService`, `playFromMediaId`, `getMediaItem`, `play`, `pause`, `seek`, `seekSong`, `previousSong`, `nextSong`, `resume`, `playSong`, `_addSongToQueue`, `addToQueue`, `addPlaylistToQueue`, `clearQueue`, `shuffleQueue`, `playlistPlay`, `playPause`, `setUiElements`, `getCurrentSong`, `updateCurrentSongFavStatus`, `mostPlayed`, `_autoPlay`, `playSongsInPlaylist`, `playSongsInAlbum`, `playAllSongsFromArtist`, `loadArtists`, `loadPlaylists`, `loadAlbums`, `setDownloaded`, `cacheFile`, `downloadSong`, `getSongUrl`, playback reporting helpers, `_loadServerConfig`, `onInit` | Wrapped in structured error logging with song/queue/server context and stack traces. Stream errors and future errors are logged; `PlayerException`/`PlayerInterruptedException` now capture details. |
| `lib/widgets/newcontrols.dart` | Previous/play-pause/next, seek, queue item seek, favourite toggle, clear queue, home navigation error handler | Playback calls go through `MusicController`; empty `onError` now logs navigation failures. |
| `lib/widgets/controls.dart` | Previous/play-pause/next controls | Calls `MusicController` methods; no local catches. |
| `lib/widgets/lyrics_page.dart` | Seek from lyric line, lyrics loading for current song | `_getData` now catches, logs and shows a fallback message; seek goes through `MusicController`. |
| `lib/widgets/songs_page.dart` | Play album, shuffle, play all, download all, art upload/try-get | Catchable playlist/download paths log; `_loadPlaylists` and download loop now log failures. |
| `lib/widgets/songs_list_item.dart` | Play song from album list, download, favourite, add to playlist | Calls logging controller methods; list/playlist loading failures covered by controllers/global handler. |
| `lib/widgets/liked_songs.dart` | Play liked songs (all and per-item), autoPlayAll | Calls `MusicController.addPlaylistToQueue`; failures are logged there. |
| `lib/widgets/most_played_songs.dart` | Play/shuffle most played songs | Calls `MusicController.addPlaylistToQueue`; mapping/controller failures logged. |
| `lib/widgets/most_played_songs_artist.dart` | Play most played songs for an artist | Calls `MusicController.addPlaylistToQueue`. |
| `lib/widgets/all_songs_part.dart` | Play paginated songs, single song; paging | Mapping/calls go through logged paths; global handler covers UI callback errors. |
| `lib/widgets/album_page.dart` | Play all songs from artist | Calls `MusicController.playAllSongsFromArtist` (logged). |
| `lib/widgets/playlist_page.dart` | Play/shuffle playlist, remove song | Delete path now catches/logs; play calls logged controller. |
| `lib/widgets/downloads_page.dart` | Play downloaded song/all, sync/clear/delete downloads | Delete missing-entry warning logs; `DownloadController` logs sync/delete/clear failures. |
| `lib/widgets/start_page.dart` | Startup sync and download sync | Wrapped in error logging. |
| `lib/handlers/quick_actions_handler.dart` | Android shortcuts for liked songs/most played | Calls logged `MusicController` methods. |
| `lib/main.dart` | Global error handlers, audio service initialization, cold-start notification permission/quick actions | Added `FlutterError.onError`, `PlatformDispatcher.onError`, `runZonedGuarded`; startup non-fatal failures logged; audio service init logged. |

### Playback server reporting and API layer

| File | Touchpoints | Handling |
| --- | --- | --- |
| `lib/handlers/ihandler.dart` | Playback reporting interface | Unchanged contract. |
| `lib/handlers/jellyfin_handler.dart` | Playback reporting start, progress, stop | Start reporting catch now logs error/stack/context; other playback reporting errors propagate to `MusicController` catch and are logged there. |
| `lib/handlers/panaudio_handler.dart` | Playback reporting, playback history | Calls repository/controllers with logging boundaries. |
| `lib/handlers/subsonic_handler.dart` | Album/song parsing, playlist, playback progress/scrobble | Song parsing catch now logs details/context; scrobble errors reach `MusicController` logging. |
| `lib/repos/jellyfin_repo.dart` | Authenticate, library, playlist, playback reporting, user/art URL | Swallowed removes/song-fetch failures now log with context; rethrown errors are logged by handlers/controllers/global handlers. |
| `lib/repos/panaudio_repo.dart` | Playback start/reporting, playback history, favourites, playlists, scan, art upload | Swallowed HTTP/network errors now log status/error/stack/context; playback reporting logs both success and failure. |
| `lib/repos/subsonic_repo.dart` | Stream URL inputs, scrobble, playlists, favourites, library | Rethrown errors are caught and logged at controller/handler/playback boundaries; global handler catches uncaught UI callbacks. |
| `lib/controllers/api_controller.dart` | Jellyfin login, user lookup, similar items | Catch blocks now use structured logging; login no longer logs usernames, only status/URL context. |

### Storage, download, mapping and sync

| File | Touchpoints | Handling |
| --- | --- | --- |
| `lib/helpers/ioclient.dart` | Song download HTTP request/file write | Non-200, IO and generic errors logged with URL/path context (secrets redacted). |
| `lib/helpers/cache_helper.dart` | Artwork cache lookup | Replaced `print` with warning log. |
| `lib/helpers/mappers.dart` | Server/local song mapping, playback stats mapping | Swallowed mapping errors now log entry context and stack. |
| `lib/helpers/panaudiomappers.dart` | PanAudio playlist song mapping | Catch now logs song context. |
| `lib/hive/helpers/songs_hive_helper.dart` | Store/update/map songs | Catch blocks now log song context. |
| `lib/hive/helpers/artists_hive_helper.dart` | Store/fetch artists | Catch blocks now log artist context. |
| `lib/hive/helpers/albums_hive_helper.dart` | Store/fetch albums | Catch now logs album context. |
| `lib/hive/helpers/sync_helper.dart` | Jellyfin library sync | Top-level sync and per-item catches now log error/stack/context; sync completion logs. |
| `lib/hive/helpers/panaudio_sync_helper.dart` | PanAudio library sync | Top-level and inner catches now log error/stack. |
| `lib/hive/helpers/subsonic_sync_helper.dart` | Subsonic artist/album/song sync | Top-level and per-item catches now log error/stack/context. |
| `lib/controllers/download_controller.dart` | Download listing, sync, delete, clear | All operations wrapped with structured error logs. |
| `lib/controllers/songs_controller.dart` | Album songs loading/mapping | Errors logged with album/song context. |
| `lib/controllers/songs_list_item_controller.dart` | List item init/favourite toggle | Errors logged. |
| `lib/controllers/liked_controller.dart` | Liked songs | Errors logged. |
| `lib/controllers/most_played_songs_controller.dart` | Most played songs | Errors logged. |
| `lib/controllers/most_played_songs_artist_controller.dart` | Artist most played songs | Errors logged. |
| `lib/controllers/playlist_controller.dart` | Playlist data | Errors logged with playlist ID. |
| `lib/controllers/playlists_controller.dart` | Playlist list | Errors logged. |
| `lib/controllers/all_songs_controller.dart` | All songs | Errors logged. |
| `lib/controllers/all_albums_controller.dart` | All albums | Errors logged. |
| `lib/controllers/latest_albums_controller.dart` | Latest albums | Errors logged. |
| `lib/controllers/album_controller.dart` | Artist albums, album fetch | Errors logged. |
| `lib/controllers/artist_controller.dart` | Artists/similar artists | Errors logged. |
| `lib/controllers/PlaybackByDaysController.dart` | Playback history by day | Errors logged. |
| `lib/controllers/playback_artists_controller.dart` | Playback history by artist | Errors logged. |
| `lib/controllers/playback_songs_monthly_controller.dart` | Monthly playback history | Errors logged. |
| `lib/controllers/playback_history_day_list_controller.dart` | Day playback history | Errors logged. |
| `lib/controllers/lyrics_page_controller.dart` | Lyrics fetch during playback | Errors logged with artist/track. |
| `lib/widgets/similar_artists.dart`, `lib/widgets/similar_albums.dart` | Similar content lookup | Catch blocks log before rethrowing to UI. |
| `lib/widgets/settings_page.dart` | Cached song count, login, scan, sync, clear | Catch paths now log. |

## 3. New logging design

### Stored model

`LogModel` and Hive `Log` keep the existing fields for backwards compatibility and
add nullable Hive fields 4–7:

- `logMessage`: brief, user-facing summary shown in Log Box.
- `logDetails`: full technical error/response details.
- `logStackTrace`: captured stack trace.
- `logSource`: origin such as `MusicController.playSong`.
- `logContext`: JSON metadata such as song ID, title, server type, queue position.

Old Hive records remain readable because the new fields are nullable.

### Logging API

`LogHandler` is now a shared singleton with:

- `logError(...)`, `logWarning(...)`, `logInfo(...)`
- `addToLog(...)` (legacy compatibility, normalises type names)
- `listFromLog()` returns newest-first entries and normalises legacy
  `ERROR`/`INFO` values to `Error`/`Log`.
- Credential/token redaction (Jellyfin `api_key`, Subsonic `p`, JSON credentials,
  bearer/auth headers) before storing and before export.
- Logging failures are swallowed so logging can never crash the app.

### Log viewer and export

`LogBox` now:

- Shows the brief summary, timestamp and source for each entry.
- Expands an entry to show details, formatted JSON context and stack trace as
  selectable text.
- Keeps All / Errors / Logs filters and clear action.
- Has an Export action that writes the full log to
  `<app documents>/panaudio/exports/panaudio-logs-YYYYMMDD-HHmmss.txt` and opens
  the system share sheet (`share_plus`). If file sharing is unavailable on a
  platform, the file is still written, its path is copied to the clipboard and a
  snackbar shows the location.

## 4. Tests

- `test/helpers/log_formatter_test.dart`: redaction, export format, legacy entries,
  file writing.
- `test/handlers/logger_handler_test.dart`: structured error storage, redaction,
  legacy type normalisation, info logs.
- `test/controllers/log_box_controller_test.dart`: error/log filtering and clear.
