import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

abstract final class SendItSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const maxWidth = 480.0;
}

// Scale the dashboard within the safe area. Large system text can still
// grow beyond these sizes and the page remains scrollable.
double dashboardScale(BuildContext context) {
  final window = View.of(context);
  // SafeArea has already consumed the insets in the local MediaQuery.
  final insets = EdgeInsets.fromViewPadding(
    window.padding,
    window.devicePixelRatio,
  );
  final height = MediaQuery.sizeOf(context).height - insets.vertical;
  return ((height - 690) / 170).clamp(0.0, 1.0);
}

ThemeData sendItTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final primary = dark ? const Color(0xFFFF8A50) : const Color(0xFFC44D14);
  final scheme =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: dark ? const Color(0xFF2A1206) : Colors.white,
        primaryContainer: dark
            ? const Color(0xFF5C2A10)
            : const Color(0xFFFFDCCD),
        onPrimaryContainer: dark
            ? const Color(0xFFFFDCCD)
            : const Color(0xFF5A1D00),
        secondaryContainer: dark
            ? const Color(0xFF5C2A10)
            : const Color(0xFFFFDCCD),
        onSecondaryContainer: dark
            ? const Color(0xFFFFDCCD)
            : const Color(0xFF5A1D00),
        secondary: dark ? const Color(0xFFC3C6CC) : const Color(0xFF3A3E45),
        onSecondary: dark ? const Color(0xFF1B1D21) : Colors.white,
        tertiary: dark ? const Color(0xFF6F9CFF) : const Color(0xFF2F6FDE),
        surface: dark ? const Color(0xFF16181B) : const Color(0xFFF7F5F2),
        surfaceContainerLowest: dark ? const Color(0xFF1F2226) : Colors.white,
        surfaceContainerHigh: dark
            ? const Color(0xFF272A2F)
            : const Color(0xFFEFECE7),
        onSurface: dark ? const Color(0xFFECEAE6) : const Color(0xFF1B1D21),
        onSurfaceVariant: dark
            ? const Color(0xFFA3A7AE)
            : const Color(0xFF5B6068),
        outline: dark ? const Color(0xFF41454C) : const Color(0xFFCFCBC4),
        error: dark ? const Color(0xFFFFB4AB) : const Color(0xFFB3261E),
        onError: dark ? const Color(0xFF690005) : Colors.white,
      );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Barlow');
  final text = base.textTheme
      .copyWith(
        displaySmall: _heading(36, 1.1),
        headlineSmall: _heading(24, 1.15),
        titleMedium: _heading(19, 1.2),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.5,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          height: 1.45,
        ),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
        labelMedium: base.textTheme.labelMedium?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      )
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const target = Size(56, 56);
  const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      scrolledUnderElevation: 0,
      titleTextStyle: text.headlineSmall,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: target,
        shape: shape,
        padding: padding,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: target,
        shape: shape,
        padding: padding,
        textStyle: text.labelLarge,
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: target,
        shape: shape,
        textStyle: text.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => text.bodyMedium!.copyWith(
          color: states.contains(WidgetState.error)
              ? scheme.error
              : states.contains(WidgetState.focused)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: SendItSpace.l,
        vertical: SendItSpace.m,
      ),
      border: border(scheme.outline),
      enabledBorder: border(scheme.outline),
      focusedBorder: border(scheme.primary, 2),
      errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error, 2),
      errorMaxLines: 5,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 28,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium!.copyWith(
          fontSize: 14,
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              : scheme.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 2,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    dividerColor: scheme.outline,
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    extensions: [
      ClerkThemeExtension(
        colors: ClerkThemeColors(
          background: scheme.surfaceContainerLowest,
          altBackground: scheme.surfaceContainerHigh,
          borderSide: scheme.outline,
          text: scheme.onSurface,
          icon: scheme.onSurfaceVariant,
          lightweightText: scheme.onSurfaceVariant,
          error: scheme.error,
          accent: scheme.primary,
        ),
        stylesBuilder: (colors) => _SendItClerkStyles(colors, text),
      ),
    ],
  );
}

TextStyle _heading(double size, double height) => TextStyle(
  fontFamily: 'Barlow Condensed',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: height,
);

class _SendItClerkStyles extends ClerkThemeStyles {
  _SendItClerkStyles(this.colors, this.typography) : super(colors: colors);

  final ClerkThemeColors colors;
  final TextTheme typography;

  @override
  TextStyle get heading =>
      typography.headlineSmall!.copyWith(color: colors.text);
  @override
  TextStyle get subheading =>
      typography.bodyMedium!.copyWith(color: colors.lightweightText);
  @override
  TextStyle get inputText => typography.bodyLarge!.copyWith(color: colors.text);
  @override
  TextStyle get error => typography.bodyMedium!.copyWith(color: colors.error);
  @override
  TextStyle get button => typography.labelLarge!.copyWith(color: colors.text);
}

ButtonStyle destructiveButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: scheme.error,
    foregroundColor: scheme.onError,
  );
}

class SendItPage extends StatelessWidget {
  const SendItPage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = dashboardScale(context);
    final text = theme.textTheme;
    final labels = text.labelLarge!.copyWith(fontSize: 17 + 3 * scale);
    final action = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(56, 56 + 10 * scale)),
      textStyle: WidgetStatePropertyAll(labels),
      iconSize: WidgetStatePropertyAll(20 + 6 * scale),
    );
    final body = text.bodyLarge!.copyWith(fontSize: 17 + 3 * scale);
    final detail = text.bodyMedium!.copyWith(fontSize: 15 + 3 * scale);
    final heading = text.headlineSmall!.copyWith(fontSize: 26 + 5 * scale);
    return Theme(
      data: theme.copyWith(
        textTheme: text.copyWith(
          displaySmall: text.displaySmall!.copyWith(fontSize: 36 + 6 * scale),
          headlineSmall: heading,
          titleMedium: text.titleMedium!.copyWith(fontSize: 21 + 4 * scale),
          titleSmall: text.titleMedium!.copyWith(fontSize: 19 + 4 * scale),
          bodyLarge: body,
          bodyMedium: detail,
          labelLarge: labels,
          labelMedium: text.labelMedium!.copyWith(fontSize: 13 + 3 * scale),
        ),
        appBarTheme: theme.appBarTheme.copyWith(
          toolbarHeight: 60 + 12 * scale,
          titleTextStyle: heading,
          iconTheme: IconThemeData(
            size: 26 + 4 * scale,
            color: theme.colorScheme.onSurface,
          ),
        ),
        listTileTheme: theme.listTileTheme.copyWith(
          minTileHeight: 80 + 20 * scale,
          titleTextStyle: body,
          subtitleTextStyle: detail.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: action.merge(theme.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: action.merge(theme.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: action.merge(theme.textButtonTheme.style),
        ),
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          contentPadding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16 + 6 * scale,
          ),
          floatingLabelStyle: WidgetStateTextStyle.resolveWith(
            (states) => body.copyWith(
              color: states.contains(WidgetState.error)
                  ? theme.colorScheme.error
                  : states.contains(WidgetState.focused)
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
