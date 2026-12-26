/// Serializes persistence writes for a single preference key and guards
/// against stale asynchronous failures.
///
/// Every submission gets a monotonic version. Writes run one at a time in
/// submission order, so the database receives snapshots in user-intent order.
/// When a write fails:
/// - if a newer selection was submitted after it, the failure is stale and is
///   swallowed (the newer selection stays);
/// - if the failed write is still the latest submission, [onRevert] is called
///   with the last successfully persisted value and the error is rethrown.
class PreferenceWriteQueue<T> {
  PreferenceWriteQueue({required T initialValue})
    : _confirmedValue = initialValue;

  T _confirmedValue;
  int _version = 0;
  bool _hasCompletedWrite = false;
  Future<void> _tail = Future<void>.value();

  /// Last value whose persistence call completed successfully.
  T get confirmedValue => _confirmedValue;

  /// Latest submitted version (0 while only startup/bootstrap values exist).
  int get latestVersion => _version;

  /// Seeds the last-confirmed value from startup data while no write has
  /// completed yet. A newer confirmed write is never replaced.
  void seedConfirmed(T value) {
    if (!_hasCompletedWrite) {
      _confirmedValue = value;
    }
  }

  /// Submits [value] as the newest selection for this key.
  ///
  /// [persist] runs after every earlier submission for this key settles.
  /// [onRevert] receives the last confirmed value only when the failing write
  /// is still the latest submission.
  Future<void> submit({
    required T value,
    required Future<void> Function(T value) persist,
    required void Function(T value) onRevert,
  }) {
    final version = ++_version;
    final task = _tail.then((_) async {
      try {
        await persist(value);
        _confirmedValue = value;
        _hasCompletedWrite = true;
      } catch (_) {
        if (version == _version) {
          onRevert(_confirmedValue);
          rethrow;
        }
        // A newer selection superseded this write; ignore the stale failure.
      }
    });
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }
}
