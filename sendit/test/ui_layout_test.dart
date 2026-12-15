import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sendit/profile/driver_profile.dart';
import 'package:sendit/profile/edit_profile_page.dart';
import 'package:sendit/theme/sendit_theme.dart';

void main() {
  testWidgets('Compact iPhone layout keeps profile actions reachable at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DriverProfile? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: sendItTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(2),
            viewInsets: const EdgeInsets.only(bottom: 216),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await Navigator.of(context).push<DriverProfile>(
                  MaterialPageRoute(
                    builder: (_) => EditProfilePage(
                      initial: const DriverProfile(name: 'Max Muster'),
                      onSave: (_) async => true,
                    ),
                  ),
                );
              },
              child: const Text('Profil öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Profil öffnen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profile-name')), 'Alex');
    final save = find.widgetWithText(FilledButton, 'Speichern');
    await tester.scrollUntilVisible(
      save,
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved?.name, 'Alex');
    expect(tester.takeException(), isNull);
  });
}
