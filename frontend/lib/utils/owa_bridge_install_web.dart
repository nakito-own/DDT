import 'package:web/web.dart' as web;

/// Downloads the unpublished Chrome extension zip served from `web/owa-bridge.zip`.
Future<void> downloadOwaBridgeExtension() async {
  final href = Uri.parse(web.document.baseURI).resolve('owa-bridge.zip').toString();
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = href
    ..download = 'ctatyc-owa-bridge.zip';
  web.document.body!.appendChild(anchor);
  anchor.click();
  anchor.remove();
}
