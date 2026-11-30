class Goal {
  const Goal._(this.minutes);

  final int minutes;

  static Goal? parse(String raw) {
    if (!RegExp(r'^\d+$').hasMatch(raw)) return null;
    final minutes = int.tryParse(raw);
    if (minutes == null || minutes < 1 || minutes > 180) return null;
    return Goal._(minutes);
  }
}
