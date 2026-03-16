// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

Future<void> openExternalUrl(String url) async {
  html.window.location.href = url;
}

String getCurrentUrl() => html.window.location.href;

void replaceUrl(String url) {
  html.window.history.replaceState(null, '', url);
}

String getOrigin() => html.window.location.origin;
