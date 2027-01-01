/// How fast pieces move when kiv plays them: replays, demonstrations and the
/// trainers' replies (Settings, "Move speed").
enum MoveSpeed {
  slow('Slow', 2),
  normal('Normal', 1),
  fast('Fast', 0.5);

  const MoveSpeed(this.label, this.factor);
  final String label;

  /// What every pause and slide is multiplied by.
  final double factor;

  /// The player's choice, kept here so that boards and timers can read it
  /// without being handed the settings.
  static MoveSpeed current = normal;
}

/// [normal] stretched or shortened to the chosen [MoveSpeed].
Duration paced(Duration normal) => Duration(
  microseconds: (normal.inMicroseconds * MoveSpeed.current.factor).round(),
);
