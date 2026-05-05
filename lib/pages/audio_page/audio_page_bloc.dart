import 'package:audioplayers/audioplayers.dart' hide AudioEvent;
import 'package:flutter_bloc/flutter_bloc.dart';

import 'audio_page_event.dart';
import 'audio_page_state.dart';

class AudioPageBloc extends Bloc<AudioPageEvent, AudioPageState> {
  final AudioPlayer _audioPlayer = AudioPlayer();

  final String _audioUrl =
      'https://storage.googleapis.com/ikara-storage/tmp/beat.mp3';

  AudioPageBloc()
    : super(
        AudioPageState(
          isPlaying: false,
          position: Duration.zero,
          duration: Duration.zero,
        ),
      ) {
    // Preload the audio to fetch the duration early
    _audioPlayer.setSource(UrlSource(_audioUrl));

    on<TogglePlayPauseEvent>((event, emit) async {
      if (state.isPlaying) {
        await _audioPlayer.pause();
      } else {
        if (_audioPlayer.state == PlayerState.completed ||
            (state.duration > Duration.zero &&
                state.position >= state.duration)) {
          // Song ended: use play() to replay from the beginning
          await _audioPlayer.play(
            UrlSource(_audioUrl),
            position: Duration.zero,
          );
        } else if (state.position == Duration.zero &&
            state.duration == Duration.zero) {
          // Song never loaded (first play)
          await _audioPlayer.play(UrlSource(_audioUrl));
        } else {
          // Paused in the middle of the song
          await _audioPlayer.resume();
        }
      }
    });

    on<SeekEvent>((event, emit) async {
      await _audioPlayer.seek(event.position);
    });

    on<PositionChangedEvent>((event, emit) {
      emit(state.copyWith(position: event.position));
    });

    on<DurationChangedEvent>((event, emit) {
      emit(state.copyWith(duration: event.duration));
    });

    on<PlayerStateChangedEvent>((event, emit) {
      emit(state.copyWith(isPlaying: event.state == PlayerState.playing));
    });

    _audioPlayer.onPositionChanged.listen((position) {
      add(PositionChangedEvent(position));
    });

    _audioPlayer.onDurationChanged.listen((duration) {
      add(DurationChangedEvent(duration));
    });

    _audioPlayer.onPlayerStateChanged.listen((playerState) {
      add(PlayerStateChangedEvent(playerState));
    });
  }

  @override
  Future<void> close() {
    _audioPlayer.dispose();
    return super.close();
  }
}
