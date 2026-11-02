/// Streaming generation speed, measured before output transformations.
const decodeSpeedHelp =
    'Estimates streaming generation speed before transformations. '
    'Excludes waiting for output and is unaffected by captured-body truncation.';

String formatDecodeSpeed(double? rate, {bool includeUnit = true}) {
  if (rate == null || !rate.isFinite || rate < 0) return 'N/A';
  final value = rate.toStringAsFixed(1);
  return includeUnit ? '$value tok/s' : value;
}

String decodeUnavailableMessage(String? reason) => switch (reason) {
  'capture_disabled' => 'Enable payload capture to measure new requests.',
  'request_failed' => 'The request did not complete successfully.',
  'not_streamed' => 'Speed is available for streamed responses only.',
  'malformed_event' => 'The response contained an unreadable stream event.',
  'invalid_output_usage' =>
    'The response reported an invalid output token count.',
  'unobserved_output_tokens' =>
    'Some output tokens were not visible in the stream.',
  'unsupported_output' => 'This response type cannot be measured.',
  'unsupported_format' =>
    'Speed measurement is not available for this response format.',
  // Fires both when no usage block exists AND when every output token was
  // hidden reasoning, so it must not claim usage was missing.
  'missing_output_usage' =>
    'The response produced no visible output to measure.',
  'missing_terminal_marker' => 'The stream did not report completion.',
  'insufficient_timing_events' => 'Not enough output events to measure speed.',
  _ => 'No speed measurement available.',
};
