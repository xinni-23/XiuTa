/// Orders history for a timeline that already shows the initial Pending step.
List<T> reportProgressUpdates<T>(
  Iterable<T> history,
  String? Function(T) statusOf,
) {
  final updates = <T>[];
  final completions = <T>[];
  for (final entry in history) {
    switch (statusOf(entry)) {
      case null:
      case 'pending':
        break;
      case 'completed':
        completions.add(entry);
      default:
        updates.add(entry);
    }
  }
  return updates..addAll(completions);
}
