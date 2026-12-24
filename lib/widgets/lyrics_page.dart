import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jel_music/controllers/lyrics_page_controller.dart';
import 'package:jel_music/controllers/music_controller.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/conversions.dart';
import 'package:jel_music/models/synced_lyrics.dart';
import 'package:jel_music/providers/music_controller_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:sizer/sizer.dart';

import 'auto_scroll_text.dart';

class LyricsPage extends StatefulWidget {
  const LyricsPage({super.key});

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage> {

  var controller = GetIt.instance<LyricsPageController>();
  Conversions conversions = Conversions();
  Duration? currentDuration;
  String lyricsFuture = "";
  String songTitle = "";

  List<SyncedLyrics> syncedLyrics = [];
  List<Duration> _lyricDurations = [];
  int _activeLyricIndex = -1;
  StreamSubscription<Duration>? _positionSubscription;
  bool _didInitialLoad = false;
  bool synced = false;
  @override
  void initState() {
    super.initState();
  }

  void _onPositionUpdate(Duration position) {
    currentDuration = position;
    if (!synced || _lyricDurations.isEmpty) return;
    final newIndex = _findActiveLyricIndex(position);
    if (newIndex == _activeLyricIndex || !mounted) return;
    setState(() {
      for (int i = 0; i < syncedLyrics.length; i++) {
        syncedLyrics[i].active = i == newIndex;
      }
      _activeLyricIndex = newIndex;
    });
  }

  int _findActiveLyricIndex(Duration currentDuration) {
    int low = 0;
    int high = _lyricDurations.length - 1;
    int result = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (_lyricDurations[mid] <= currentDuration) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  setSongPosition(Duration duration){
    MusicControllerProvider.of(context, listen: false).seek(duration);
  }


  IndexedAudioSource? _lastSource;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final musicController = MusicControllerProvider.of(context);
    if (_positionSubscription == null) {
      _positionSubscription =
          musicController.durationStream.listen(_onPositionUpdate);
    }
    final current = musicController.currentSource;
    if (!_didInitialLoad || !identical(current, _lastSource)) {
      _didInitialLoad = true;
      _lastSource = current;
      _getData();
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }


  _getData()async{
    try {
      final current = MusicControllerProvider.of(context, listen: false).currentSource;
      final regex = RegExp(r'^\[\d{2}:\d{2}\.\d{2}\]\s*');
      controller.track = current?.tag.title;
      songTitle = controller.track;
      controller.artist = current?.tag.album;
      if (mounted) {
        setState(() {
          synced = false;
          syncedLyrics.clear();
          _lyricDurations.clear();
          _activeLyricIndex = -1;
          lyricsFuture = "";
        });
      }

      var test = await controller.onInit();
      if (!mounted) return;
      setState(() {
        if(test.startsWith("[")){
          synced = true;
          int counter = 0;
          _lyricDurations.clear();
          _activeLyricIndex = -1;
          for(var line in test.split('\n')){
            var timestamp = line.replaceRange(10,line.length, '');
            var value = line.replaceRange(0, 10, '');
            syncedLyrics.add(SyncedLyrics(index: counter, timeStamp: timestamp, value: value, active: false));
            _lyricDurations.add(conversions.parseTimeStamp(timestamp));
            counter++;
          }
          if(currentDuration != null && _lyricDurations.isNotEmpty){
            _activeLyricIndex = _findActiveLyricIndex(currentDuration!);
            for (int i = 0; i < syncedLyrics.length; i++) {
              syncedLyrics[i].active = i == _activeLyricIndex;
            }
          }
        }
        lyricsFuture = test;
      });
    } catch (e, st) {
      await LogHandler().logError(
        summary: "Couldn't display lyrics for the current song",
        error: e,
        stackTrace: st,
        source: 'LyricsPage._getData',
        context: {'artist': controller.artist, 'track': controller.track},
      );
      if (!mounted) return;
      setState(() {
        synced = false;
        syncedLyrics.clear();
        _lyricDurations.clear();
        _activeLyricIndex = -1;
        lyricsFuture = "No Lyrics Available";
      });
    }

  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(centerTitle: true, title: AutoScrollText(
          MusicControllerProvider.of(context, listen: false)
              .currentSource
              ?.tag
              .title ??
              ''),
      ),
      body: !synced
          ? SingleChildScrollView(child: Text(lyricsFuture))
          : Consumer<MusicController>(
              builder: (context, musicController, snapshot) {
                if (musicController.currentQueue == null) {
                  return const Center(
                    child: Text('no_data_error'),
                  );
                } else {
                  return SizedBox(
                    height: 90.h,
                    child: ListView.builder(
                      itemCount: syncedLyrics.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: InkWell(
                          onTap: () => {
                            setSongPosition(
                                index < _lyricDurations.length
                                    ? _lyricDurations[index]
                                    : conversions.parseTimeStamp(
                                        syncedLyrics[index].timeStamp!))
                          },
                          child: Text(
                            syncedLyrics[index].value!,
                            style: syncedLyrics[index].active!
                                ? TextStyle(color: Colors.blue)
                                : Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    ),
                  );
                }
              },
            ),
    );
  }
}
