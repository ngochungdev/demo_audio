import 'package:audioplayers/audioplayers.dart';

abstract class AudioPageEvent {}

class TogglePlayPauseEvent extends AudioPageEvent {}

class SeekEvent extends AudioPageEvent {
  final Duration position;
  SeekEvent(this.position);
}

class PositionChangedEvent extends AudioPageEvent {
  final Duration position;
  PositionChangedEvent(this.position);
}

class DurationChangedEvent extends AudioPageEvent {
  final Duration duration;
  DurationChangedEvent(this.duration);
}

class PlayerStateChangedEvent extends AudioPageEvent {
  final PlayerState state;
  PlayerStateChangedEvent(this.state);
}
