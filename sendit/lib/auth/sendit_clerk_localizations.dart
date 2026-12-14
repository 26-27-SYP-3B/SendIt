import 'package:clerk_flutter/generated/clerk_sdk_localizations_en.dart';

class SendItClerkLocalizations extends ClerkSdkLocalizationsEn {
  SendItClerkLocalizations() : super('de');

  @override
  String get signIn => 'Anmelden';
  @override
  String get signUp => 'Registrieren';
  @override
  String get signOut => 'Abmelden';
  @override
  String signInTo(String name) => signIn;
  @override
  String signUpTo(String name) => signUp;
  @override
  String get dontHaveAnAccount => 'Noch kein Konto?';
  @override
  String get alreadyHaveAnAccount => 'Schon ein Konto?';
  @override
  String get welcomeBackPleaseSignInToContinue =>
      'Schön, dass du wieder da bist.';
  @override
  String get welcomePleaseFillInTheDetailsToGetStarted =>
      'Erstelle dein SendIt-Konto.';
  @override
  String get emailAddress => 'E-Mail-Adresse';
  @override
  String get emailAddressConcise => 'E-Mail';
  @override
  String get phoneNumber => 'Telefonnummer';
  @override
  String get phoneNumberConcise => 'Telefon';
  @override
  String get firstName => 'Vorname';
  @override
  String get lastName => 'Nachname';
  @override
  String get username => 'Benutzername';
  @override
  String get password => 'Passwort';
  @override
  String get enterYourPassword => 'Gib dein Passwort ein';
  @override
  String get forgottenPassword => 'Passwort vergessen?';
  @override
  String get passwordMustBeSupplied => 'Gib ein Passwort ein.';
  @override
  String get passwordConfirmation => 'Passwort bestätigen';
  @override
  String get passwordMatchError => 'Die Passwörter stimmen nicht überein.';
  @override
  String get newPassword => 'Neues Passwort';
  @override
  String get newPasswordConfirmation => 'Neues Passwort bestätigen';
  @override
  String get pleaseAddRequiredInformation =>
      'Fülle die markierten Pflichtfelder aus.';
  @override
  String get pleaseEnterYourIdentifier => 'Gib deine Anmeldedaten ein.';
  @override
  String get requiredField => '(erforderlich)';
  @override
  String get optional => '(optional)';
  @override
  String get or => 'oder';
  @override
  String get and => 'und';
  @override
  String get cont => 'Weiter';
  @override
  String get back => 'Zurück';
  @override
  String get cancel => 'Abbrechen';
  @override
  String get resend => 'Code erneut senden';
  @override
  String get twoStepVerification => 'Zwei-Schritt-Verifizierung';
  @override
  String get verifyThisDevice => 'Dieses Gerät bestätigen';
  @override
  String get verifyYourEmailAddress => 'E-Mail-Adresse bestätigen';
  @override
  String get verifyYourPhoneNumber => 'Telefonnummer bestätigen';
  @override
  String get usePasskeyInstead => 'Mit Passkey anmelden';
  @override
  String get enterTheCodeSentToYou =>
      'Gib den Code ein, den wir dir gesendet haben.';
  @override
  String get enterTheCodeSentToYouByEmail =>
      'Gib den Code aus deiner E-Mail ein.';
  @override
  String get enterTheCodeSentToYouByTextMessage =>
      'Gib den Code aus deiner SMS ein.';
  @override
  String enterTheCodeSentTo(String identifier) =>
      'Gib den Code ein, den wir an $identifier gesendet haben.';
  @override
  String get enterOneOfYourBackupCodes => 'Gib einen deiner Ersatzcodes ein.';
  @override
  String get enterTheCodeFromYourAuthenticatorApp =>
      'Gib den Code aus deiner Authenticator-App ein.';
  @override
  String clickOnTheLinkThatsBeenSentTo(String identifier) =>
      'Öffne den Link, den wir an $identifier gesendet haben.';
  @override
  String get clickOnTheLinkThatsBeenSentToYou =>
      'Öffne den Link, den wir dir gesendet haben.';
  @override
  String get developmentMode => 'Entwicklungsmodus';
  @override
  String get loading => 'Wird geladen…';
  @override
  String get termsOfService => 'Nutzungsbedingungen';
  @override
  String get privacyPolicy => 'Datenschutzerklärung';
  @override
  String get acceptTerms =>
      'Ich akzeptiere die Nutzungsbedingungen und die Datenschutzerklärung.';

  @override
  String serverErrorResponse(String arg) =>
      'Das hat gerade nicht geklappt. Prüfe deine Eingaben und versuche es erneut.';
  @override
  String externalError(String arg) =>
      'Die Verbindung ist gerade nicht möglich. Versuche es erneut.';
}
