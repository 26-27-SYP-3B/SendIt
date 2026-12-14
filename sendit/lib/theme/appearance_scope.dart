import 'package:flutter/material.dart';

class AppearanceScope extends InheritedNotifier<ValueNotifier<ThemeMode>> {
  const AppearanceScope({
    super.key,
    required ValueNotifier<ThemeMode> mode,
    required super.child,
  }) : super(notifier: mode);

  static ValueNotifier<ThemeMode>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
