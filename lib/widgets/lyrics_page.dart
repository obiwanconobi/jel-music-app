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
  bool synced = false;
  @override
  void initState() {
    super.initState();
    _getData();
  }

  _updateLyrics(Duration currentDuration) {
    for (var lyric in syncedLyrics) {
      lyric.active = false;
    }

    // Find the correct lyric to activate
    for (int i = 0; i < syncedLyrics.length; i++) {
      // Convert timestamp strings to Duration objects
      Duration currentLyricTime = conversions.parseTimeStamp(
          syncedLyrics[i].timeStamp!);

      // If this is the last lyric
      if (i == syncedLyrics.length - 1) {
        if (currentDuration >= currentLyricTime) {
          syncedLyrics[i].active = true;
        }
        break;
      }

      // Get next lyric timestamp
      Duration nextLyricTime = conversions.parseTimeStamp(
          syncedLyrics[i + 1].timeStamp!);

      // Check if current duration is between current and next timestamp
      if (currentDuration >= currentLyricTime &&
          currentDuration < nextLyricTime) {
        syncedLyrics[i].active = true;
        break;
      }
    }

    // Trigger a rebuild if needed

  }

  setSongPosition(Duration duration){
    MusicControllerProvider.of(context, listen: false).seek(duration);
  }


  IndexedAudioSource? _lastSource;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = MusicControllerProvider.of(context).currentSource;
    if (!identical(current, _lastSource)) {
      _lastSource = current;
      _getData();
    }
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
          lyricsFuture = "";
        });
      }

      var test = await controller.onInit();
      if (!mounted) return;
      setState(() {
        if(test.startsWith("[")){
          synced = true;
          int counter = 0;
          for(var line in test.split('\n')){
            var timestamp = line.replaceRange(10,line.length, '');
            var value = line.replaceRange(0, 10, '');
            syncedLyrics.add(SyncedLyrics(index: counter, timeStamp: timestamp, value: value, active: false));
            counter++;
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
      body: SingleChildScrollView(child: !synced ?
    Text(lyricsFuture) :
    Consumer<MusicController>(
        builder: (context, musicController, snapshot) {
          if (musicController.currentQueue == null) {
            return const Center(
              child: Text('no_data_error'),
            );
          } else {
            return StreamBuilder<Duration>(
                stream: musicController.durationStream,
                builder: (context, snapshot) {
                  if (snapshot.hasData) {
                    currentDuration = snapshot.data;
                    _updateLyrics(currentDuration!);
                  }
                  return SizedBox(
                      height: 90.h,
                      child: ListView.builder(
                        itemCount: syncedLyrics.length,
                        itemBuilder: (context, index) =>
                            Padding(
                              padding: const EdgeInsets.only(
                                  bottom: 12.0),
                              child: InkWell(
                                onTap: () => {
                                  setSongPosition(
                                      conversions.parseTimeStamp(
                                          syncedLyrics[index].timeStamp!))
                                },
                                child: Text(
                                  syncedLyrics[index].value!,
                                  style: syncedLyrics[index].active!
                                      ? TextStyle(color: Colors.blue)
                                      : Theme
                                      .of(context)
                                      .textTheme
                                      .bodyMedium,
                                ),
                              ),
                            ),
                      ));
                }
            );
          }
        }
    )
      )
    );
  }
}
