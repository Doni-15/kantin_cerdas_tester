class KcSessionClearResult {
  const KcSessionClearResult({
    required this.clearedPersistedStorage,
    this.pendingCleanupRecorded = false,
    this.errorMessage,
  });

  final bool clearedPersistedStorage;
  final bool pendingCleanupRecorded;
  final String? errorMessage;
}
