import 'package:flutter/widgets.dart';

import '../../../services/phone_finder/settings.dart';

/// Hands Phone Finder's settings to its tile on Tools and its page.
///
/// `AppUpdateScope`'s shape, for its reasons. Absent on a platform where the
/// phone cannot ring, and in a widget test that built no settings.
class PhoneFinderScope extends InheritedNotifier<PhoneFinderSettings> {
  const PhoneFinderScope({
    super.key,
    required PhoneFinderSettings super.notifier,
    required super.child,
  });

  /// The settings, with a dependency on them; null with no scope above.
  static PhoneFinderSettings? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhoneFinderScope>()?.notifier;
}
