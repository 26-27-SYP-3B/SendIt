import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'social_controller.dart';

bool usesCupertino(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

Future<void> openSocialPage(
  BuildContext context,
  SocialController social,
  Widget page,
) async {
  final Route<void> route = usesCupertino(context)
      ? CupertinoPageRoute<void>(builder: (_) => page)
      : MaterialPageRoute<void>(builder: (_) => page);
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
          child: Text(message, textAlign: TextAlign.center),
        ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Erneut versuchen')),
      ],
    ),
  );
}
