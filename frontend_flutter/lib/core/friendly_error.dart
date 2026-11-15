import 'api_service.dart';

/// Text that is safe to show a person. Server messages are shown as sent;
/// anything else (no connection, bad response) gets a plain sentence so no
/// exception text or web address reaches the screen.
String friendlyError(Object e) {
  if (e is ApiException) return e.message;
  return "Couldn't reach the server. Check your connection and try again.";
}
