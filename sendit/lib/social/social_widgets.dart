import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'social_api.dart';
import 'social_controller.dart';

Color socialSecondaryLabel(BuildContext context) =>
    CupertinoColors.label.resolveFrom(context).withAlpha(180);

bool usesCupertino(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

Future<void> openSocialPage(
  BuildContext context,
  SocialController social,
  Widget page,
) async {
  final route = CupertinoPageRoute<void>(builder: (_) => page);
  final navigator = Navigator.of(context);
  final subscription = social.closed.listen(
    null,
    onDone: () {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    },
  );
  try {
    await navigator.push(route);
  } finally {
    await subscription.cancel();
  }
}

PreferredSizeWidget socialAppBar(BuildContext context, String title) {
  final label = Text(title, maxLines: 1, overflow: TextOverflow.ellipsis);
  return usesCupertino(context)
      ? CupertinoNavigationBar(transitionBetweenRoutes: false, middle: label)
      : AppBar(title: label);
}

String unreadLabel(int count) =>
    count == 1 ? '1 ungelesene Nachricht' : '$count ungelesene Nachrichten';

class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count, this.child});

  final int count;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return child ?? const SizedBox.shrink();
    return Semantics(
      label: unreadLabel(count),
      child: Badge(
        label: ExcludeSemantics(child: Text(count > 99 ? '99+' : '$count')),
        child: child,
      ),
    );
  }
}

class DriverRow extends StatelessWidget {
  const DriverRow({super.key, required this.driver, this.trailing});

  final Driver driver;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textStyle = CupertinoTheme.of(context).textTheme.textStyle;
    final names = driver.name.trim().split(RegExp(r'\s+'));
    final initials = names.first.characters.firstOrNull ?? '';
    final monogram = names.length > 1
        ? '$initials${names.last.characters.first}'
        : initials;
    final person = Row(
      children: [
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 20,
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  monogram.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            driver.name,
            style: textStyle.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final action = trailing;
          if (action == null) return person;
          final largeText = MediaQuery.textScalerOf(context).scale(15) > 21;
          if (largeText || constraints.maxWidth < 276) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                person,
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 6, start: 50),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: action,
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: person),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.58,
                ),
                child: action,
              ),
            ],
          );
        },
      ),
    );
  }
}

class FriendAction extends StatelessWidget {
  const FriendAction({
    super.key,
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      child: CupertinoButton(
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.symmetric(
          horizontal: primary ? 10 : 6,
          vertical: 8,
        ),
        borderRadius: BorderRadius.circular(12),
        color: primary ? colors.primary : null,
        foregroundColor: primary ? colors.onPrimary : colors.primary,
        onPressed: onPressed,
        child: Text(
          label,
          semanticsLabel: semanticsLabel,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class SocialStatus extends StatelessWidget {
  const SocialStatus(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: socialSecondaryLabel(context),
              fontSize: 15,
            ),
          ),
        ),
        if (onRetry != null)
          CupertinoButton(
            onPressed: onRetry,
            child: const Text('Erneut versuchen'),
          ),
      ],
    ),
  );
}
