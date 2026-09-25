import 'package:noramusic/routing/route_ids.dart';

/// A parsed link only. Authorization and server selection belong to the later
/// share resolver; parsing never performs a request or changes cloud settings.
class ShareDeepLink {
  const ShareDeepLink({required this.serverBase, required this.shareId});

  final Uri serverBase;
  final String shareId;

  static ShareDeepLink? parse(Uri uri, {Uri? expectedServerBase}) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final segments = uri.pathSegments;
    if (segments.length < 2 || segments[segments.length - 2] != 'share') {
      return null;
    }
    final shareId = segments.last;
    if (!RouteIds.validServerId(shareId)) return null;
    final base = uri.replace(
      pathSegments: segments.sublist(0, segments.length - 2),
      query: null,
      fragment: null,
    );
    if (expectedServerBase != null &&
        (base.scheme != expectedServerBase.scheme ||
            base.host != expectedServerBase.host ||
            base.port != expectedServerBase.port ||
            base.pathSegments
                    .where((segment) => segment.isNotEmpty)
                    .join('/') !=
                expectedServerBase.pathSegments
                    .where((segment) => segment.isNotEmpty)
                    .join('/'))) {
      return null;
    }
    return ShareDeepLink(serverBase: base, shareId: shareId);
  }
}
