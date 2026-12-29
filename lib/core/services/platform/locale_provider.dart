import 'dart:ui' show Locale;

/// Callback supplying the active app locale without coupling `lib/core/` to UI controllers.
typedef LocaleProvider = Locale? Function();
