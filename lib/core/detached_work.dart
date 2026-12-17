import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs [work] on a background isolate and returns its result.
typedef DetachedRunner = Future<T> Function<T>(Future<T> Function() work);

/// A plain call on the calling isolate, for tests that need every read to
/// finish inside the fake clock.
Future<T> runOnCallingIsolate<T>(Future<T> Function() work) => work();

/// Every scan, audit and disk read the settings entries do runs here.
///
/// The three disk-backed pages (LLM Apps, Skills, MCP servers) each read whole
/// directory trees: `ClientProfilesService.auditAll` alone took ~800 ms
/// blocking a Windows frame, and a scanning library spends that long per
/// hundred skills. On the UI isolate that is a visible freeze *before* the page
/// paints — the route transition stutters and the spinner never even appears.
/// Offloading the read leaves the frame loop free and lets the page show its
/// loading state while the disk works.
///
/// The work closures capture the service instance only (the same one the page
/// already holds, which is plain data plus constants) and hand back plain
/// models, so nothing else has to be sent across.
///
/// Tests override this with [runOnCallingIsolate] where a widget expects its
/// data synchronously in the same pumped frame.
final detachedRunnerProvider = Provider<DetachedRunner>(
  (ref) =>
      <T>(Future<T> Function() work) => Isolate.run(work),
);
