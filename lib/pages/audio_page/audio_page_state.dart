class AudioPageState {
  final bool isPlaying;
  final Duration position;
  final Duration duration;

  AudioPageState({
    required this.isPlaying,
    required this.position,
    required this.duration,
  });

  AudioPageState copyWith({
    bool? isPlaying,
    Duration? position,
    Duration? duration,
  }) {
    return AudioPageState(
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      duration: duration ?? this.duration,
    );
  }
}
