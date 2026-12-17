import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a web address in the machine's browser.
///
/// A provider so a test can watch what was opened instead of the test machine
/// starting a browser.
final externalLinkOpenerProvider = Provider<Future<bool> Function(Uri)>((ref) {
  return (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
});

/// Parses [url] and opens it, returning false when it is not an address a
/// browser could open.
Future<bool> openExternalLink(WidgetRef ref, String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme) return false;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return false;
  return ref.read(externalLinkOpenerProvider)(uri);
}
