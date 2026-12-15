import 'dart:async';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth/auth_gate.dart';
import 'auth/sendit_clerk_localizations.dart';
import 'theme/appearance_scope.dart';
import 'theme/sendit_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.publishableKey = const String.fromEnvironment('CLERK_PUBLISHABLE_KEY'),
  });

  final String publishableKey;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static const _appearanceKey = 'appearance';
  final _mode = ValueNotifier(ThemeMode.system);
  final _light = sendItTheme(Brightness.light);
  final _dark = sendItTheme(Brightness.dark);

  bool _appearanceChanged = false;
  Future<void> _pendingSave = Future<void>.value();
  ClerkAuthConfig? _authConfig;

  @override
  void initState() {
    super.initState();
    _configureAuth();
    unawaited(_restoreAppearance());
    _mode.addListener(_saveAppearance);
  }

  @override
  void didUpdateWidget(MyApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.publishableKey != oldWidget.publishableKey) _configureAuth();
  }

  void _configureAuth() {
    final key = widget.publishableKey.trim();
    final german = SendItClerkLocalizations();
    _authConfig = key.startsWith('pk_test_') || key.startsWith('pk_live_')
        ? ClerkAuthConfig(
            publishableKey: key,
            localizations: {'de': german},
            fallbackLocalization: german,
            loading: const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          )
        : null;
  }

  Future<void> _restoreAppearance() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(_appearanceKey);
      if (!mounted || _appearanceChanged) return;
      _mode.removeListener(_saveAppearance);
      _mode.value = ThemeMode.values.firstWhere(
        (mode) => mode.name == stored,
        orElse: () => ThemeMode.system,
      );
      _mode.addListener(_saveAppearance);
    } catch (error) {
      debugPrint('Appearance could not be restored: $error');
    }
  }

  void _saveAppearance() {
    _appearanceChanged = true;
    final value = _mode.value.name;
    _pendingSave = _pendingSave.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_appearanceKey, value);
      } catch (error) {
        debugPrint('Appearance could not be saved: $error');
      }
    });
  }

  @override
  void dispose() {
    _mode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = _authConfig;
    return AppearanceScope(
      mode: _mode,
      child: ValueListenableBuilder(
        valueListenable: _mode,
        builder: (context, mode, _) => MaterialApp(
          title: 'SendIt',
          debugShowCheckedModeBanner: false,
          supportedLocales: const [Locale('de'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: _light,
          darkTheme: _dark,
          themeMode: mode,
          builder: config == null
              ? null
              : (context, child) => ClerkAuth(config: config, child: child!),
          home: config != null
              ? const AuthGate()
              : const Scaffold(
                  body: SafeArea(
                    child: AuthUnavailable(
                      message: 'Die Anmeldung ist noch nicht eingerichtet.',
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
