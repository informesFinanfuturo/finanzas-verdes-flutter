/// The result of an atomic compare-and-swap within the browser origin.
enum DraftCommit { applied, conflict, busy, cancelled }

/// Raised only after authenticating an expired encrypted envelope.
class DraftExpired implements Exception {
  const DraftExpired();
}

const maxDraftChars = 512 * 1024;
const maxDraftEnvelopeChars = 4 * 1024 * 1024;
