import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:http/http.dart' as http;
import 'package:my_app/extensions/duration_extension.dart';
import 'package:my_app/pages/audio_page/audio_page_bloc.dart';
import 'package:my_app/pages/audio_page/audio_page_event.dart';
import 'package:my_app/pages/audio_page/audio_page_state.dart';
import 'package:xml/xml.dart' as xml;

class AudioPage extends StatefulWidget {
  const AudioPage({super.key});

  @override
  State<AudioPage> createState() => _AudioPageState();
}

class _AudioPageState extends State<AudioPage> {
  late final LyricController _lyricController;
  bool _isLoadingLyric = false;
  DateTime _lastProgressTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    _lyricController = LyricController()
      ..setOnTapLineCallback((position) {
        context.read<AudioPageBloc>().add(SeekEvent(position));
      });

    _fetchLyricFromUrl(
      'https://storage.googleapis.com/ikara-storage/ikara/lyrics.xml',
    );
  }

  // Load lyric from a url (supports both LRC and XML)
  Future<void> _fetchLyricFromUrl(String lyricUrl) async {
    setState(() {
      _isLoadingLyric = true;
    });
    try {
      final response = await http.get(Uri.parse(lyricUrl));
      if (response.statusCode == 200) {
        // Use utf8.decode to correctly display Vietnamese
        String lrcContent = utf8.decode(response.bodyBytes);
        // If the file is XML, convert it to QRC format to highlight word by word
        if (lyricUrl.endsWith('.xml') ||
            lrcContent.trimLeft().startsWith('<')) {
          lrcContent = _xmlToQrc(lrcContent);
        }
        _lyricController.loadLyric(lrcContent);
      } else {
        debugPrint('Failed to load lyrics: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error loading lyrics: $e');
    } finally {
      setState(() {
        _isLoadingLyric = false;
      });
    }
  }

  String _xmlToQrc(String xmlString) {
    try {
      final document = xml.XmlDocument.parse(xmlString);
      final params = document.findAllElements('param').toList();
      final StringBuffer qrcBuffer = StringBuffer();

      for (int i = 0; i < params.length; i++) {
        final param = params[i];
        final words = param.findElements('i').toList();
        if (words.isEmpty) continue;

        // Get the start time of each word
        List<double> startTimes = words
            .map((w) => double.tryParse(w.getAttribute('va') ?? '0') ?? 0.0)
            .toList();

        // Fix clumped timestamps (when diff < 0.1s)
        int j = 0;
        while (j < startTimes.length) {
          int k = j;
          while (k + 1 < startTimes.length &&
              (startTimes[k + 1] - startTimes[k]) < 0.1) {
            k++;
          }
          if (k > j) {
            int numWords = k - j + 1;
            double endBoundary;
            if (k + 1 < startTimes.length) {
              endBoundary = startTimes[k + 1];
            } else {
              if (i < params.length - 1) {
                var nextLineWords = params[i + 1].findElements('i').toList();
                if (nextLineWords.isNotEmpty) {
                  endBoundary =
                      double.tryParse(
                        nextLineWords.first.getAttribute('va') ?? '0',
                      ) ??
                      (startTimes[j] + numWords * 0.5);
                } else {
                  endBoundary = startTimes[j] + numWords * 0.5;
                }
              } else {
                endBoundary = startTimes[j] + numWords * 0.5;
              }
            }

            double availableTime = endBoundary - startTimes[j];
            // Max 1.0s per word to avoid super slow highlights if gap is large
            if (availableTime > numWords * 1.0) {
              availableTime = numWords * 1.0;
            }
            if (availableTime <= 0) availableTime = numWords * 0.3;

            double timePerWord = availableTime / numWords;
            for (int m = 1; m <= k - j; m++) {
              startTimes[j + m] = startTimes[j] + m * timePerWord;
            }
          }
          j = k + 1;
        }

        // Calculate the duration of each word
        List<double> durations = [];
        for (int m = 0; m < words.length; m++) {
          double diff;
          if (m < words.length - 1) {
            diff = startTimes[m + 1] - startTimes[m];
          } else {
            // Last word of the line
            if (i < params.length - 1) {
              var nextLineWords = params[i + 1].findElements('i').toList();
              if (nextLineWords.isNotEmpty) {
                double nextLineStart =
                    double.tryParse(
                      nextLineWords.first.getAttribute('va') ?? '0',
                    ) ??
                    0.0;
                diff = nextLineStart - startTimes[m];
              } else {
                diff = 0.5; // Default 0.5s
              }
            } else {
              diff = 1.0; // Last word of the song
            }
          }
          durations.add(diff > 1.5 ? 1.5 : diff); // Max 1.5s limit
        }

        double lineStartTime = startTimes.first;
        double lineDuration = durations.fold(0.0, (sum, d) => sum + d);

        int lineStartMs = (lineStartTime * 1000).toInt();
        int lineDurationMs = (lineDuration * 1000).toInt();

        // Format QRC: [lineStartMs,lineDurationMs]
        qrcBuffer.write('[$lineStartMs,$lineDurationMs]');

        for (int m = 0; m < words.length; m++) {
          String text = words[m].innerText;
          int wordStartMs = (startTimes[m] * 1000).toInt();
          int wordDurMs = (durations[m] * 1000).toInt();
          // Text(wordStartMs,wordDurMs)
          qrcBuffer.write('$text($wordStartMs,$wordDurMs)');
        }
        qrcBuffer.writeln();
      }
      return qrcBuffer.toString();
    } catch (e) {
      debugPrint('Error parsing XML to QRC: $e');
      return '';
    }
  }

  @override
  void dispose() {
    _lyricController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.lightBlue,
      body: BlocListener<AudioPageBloc, AudioPageState>(
        listenWhen: (previous, current) =>
            previous.position != current.position,
        listener: (context, state) {
          final now = DateTime.now();
          // Prevent calling setProgress too frequently (under 200ms) to avoid resetting the LyricView animation
          if (now.difference(_lastProgressTime).inMilliseconds >= 150 ||
              !state.isPlaying) {
            _lyricController.setProgress(state.position);
            _lastProgressTime = now;
          }
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20.0),
                child: _isLoadingLyric
                    ? const Center(child: CircularProgressIndicator())
                    : LyricView(
                        controller: _lyricController,
                        style: LyricStyles.default1.copyWith(
                          activeHighlightColor: Colors.black,
                          textStyle: const TextStyle(
                            fontSize: 22,
                            color: Colors.white70,
                          ),
                          activeStyle: const TextStyle(
                            fontSize: 30,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: BlocBuilder<AudioPageBloc, AudioPageState>(
                buildWhen: (p, c) =>
                    p.position != c.position || p.duration != c.duration,
                builder: (context, state) {
                  return Column(
                    children: [
                      Slider(
                        value: state.position.inSeconds.toDouble(),
                        max: state.duration.inSeconds > 0
                            ? state.duration.inSeconds.toDouble()
                            : 1.0,
                        onChanged: (value) {
                          context.read<AudioPageBloc>().add(
                            SeekEvent(Duration(seconds: value.toInt())),
                          );
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(state.position.toFormattedString()),
                          Text(state.duration.toFormattedString()),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            BlocBuilder<AudioPageBloc, AudioPageState>(
              buildWhen: (p, c) => p.isPlaying != c.isPlaying,
              builder: (context, state) {
                return IconButton(
                  iconSize: 64,
                  icon: Icon(
                    state.isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                  ),
                  onPressed: () {
                    context.read<AudioPageBloc>().add(TogglePlayPauseEvent());
                  },
                );
              },
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
