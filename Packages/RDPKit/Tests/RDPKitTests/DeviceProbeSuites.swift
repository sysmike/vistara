import Testing

/// The suites that read what the test server logs about shared folders and
/// smart cards, run one at a time. The server's log holds every session's
/// lines, so two of these at once see each other's: a folder another suite
/// shares, or another suite's card being read (#216). Other suites still run
/// beside them.
@Suite(.serialized)
struct DeviceProbeSuites {}
