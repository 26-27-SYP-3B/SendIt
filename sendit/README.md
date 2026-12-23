# SendIt

Flutter-App mit Anmeldung, Registrierung und Benutzerprofil über Clerk.
Das Projekt enthält derzeit die iOS-Plattform.

## Clerk einrichten

1. Im [Clerk Dashboard](https://dashboard.clerk.com/) eine Anwendung erstellen.
2. Unter **Native applications** die **Native API** aktivieren.
3. Die gewünschten Anmeldemethoden aktivieren. Für den Einstieg eignen sich
   E-Mail und Passwort mit E-Mail-Verifizierung per Code. Social Login und
   Passkeys benötigen zusätzliche Konfiguration beim jeweiligen Anbieter und
   in der nativen App.
4. `clerk.example.json` nach `clerk.local.json` kopieren und unter
   `CLERK_PUBLISHABLE_KEY` den **Publishable Key** aus **API keys** eintragen.
   Nur `pk_test_…` bzw. `pk_live_…` verwenden. Secret Keys gehören ins Backend.

`clerk.local.json` wird von Git ausgeschlossen. Der Publishable Key ist eine
öffentliche Client-Konfiguration; ein Dart-Define verschlüsselt ihn nicht.

## Starten

```bash
flutter pub get
flutter run --dart-define-from-file=clerk.local.json
```

In VS Code den iOS-Simulator oder das angeschlossene iPhone auswählen und die
Startkonfiguration **SendIt** ausführen. Sie lädt dieselbe Konfigurationsdatei.
Nach einer Änderung des Keys die App vollständig neu starten.

Alternativ kann der Key direkt übergeben werden:

```bash
flutter run --dart-define=CLERK_PUBLISHABLE_KEY=pk_test_DEIN_KEY
```

Ohne Publishable Key zeigt die App einen Hinweis an. Mit gültiger Konfiguration
erscheint die Clerk-Anmeldung; über **Sign up** kann ein Konto erstellt werden.
Nach erfolgreicher Anmeldung oder Registrierung erscheint die Startansicht.
Über den Benutzerbutton lassen sich das Profil öffnen und die Sitzung beenden.
Die Sitzung wird vom Clerk-SDK über App-Neustarts hinweg gespeichert.
Die vorgefertigten Clerk-Formulare sind derzeit auf Englisch.

## Continuous Integration

Pull Requests nach `Dev` und `main` starten den Workflow **SendIt CI**.
Im Lauf unter **Artifacts → flutter-coverage** liegt der LCOV-Bericht.
Der Sicherheitscheck **Dependency Vulnerabilities** scannt die in
`pubspec.lock` festgeschriebenen Flutter-Pakete mit OSV.
Der Check **Backend Tests** installiert die festgeschriebenen
Server-Abhängigkeiten mit Node.js 24 und führt `npm test` aus.
Die beiden iOS-Jobs werden bei Änderungen am Flutter-Projekt ausgeführt.
Bei reinen Backend-, CI/CD- oder Dokumentationsänderungen werden sie
übersprungen, sodass dafür kein iOS-Runner benötigt wird.
Falls GitHub keine Xcode-27-Runner zuteilt, kann ein Repository-Admin die
Actions-Variable `SENDIT_IOS_RUNNER` vorübergehend auf `macos-26` setzen.
Ohne diese Variable verwenden beide Jobs `xcode-27`.

Der iOS-Integrationstest verwendet die echte Kartenansicht und den
lokalen Punktspeicher. Kartenkacheln und Serverantwort kommen aus Testdaten,
sodass der Test ohne Clerk-Konfiguration oder öffentliche Kartenserver läuft.
Mit einem gestarteten iPhone-Simulator lässt er sich aus `sendit/` ausführen.
`flutter devices` zeigt die ID für `SIMULATOR_ID` an.

```bash
flutter test -d SIMULATOR_ID integration_test/map_route_test.dart
```

Für die Merge-Regel auf `Dev` und `main` sind diese GitHub-Actions-Checks
erforderlich:

- **iOS Simulator Build**
- **Flutter Tests**
- **Dart Analysis**
- **Dart Format**
- **iOS Map Integration**

## Fahrerprofil

In der Startansicht zeigt die Karte **Mein Profil** Name, Wohnort und
Kurzbeschreibung. Über **Profil bearbeiten** lassen sich die Angaben ändern.
**Speichern** übernimmt sie und zeigt sie sofort an; **Abbrechen** verwirft die
Änderungen. Die Kurzbeschreibung ist auf 300 Zeichen begrenzt, ein Zähler zeigt
den Stand an.

Die Angaben werden ohne eigenes Backend in den `unsafeMetadata` des
Clerk-Benutzers unter `driverProfile` gespeichert. Diese Daten darf der Client
schreiben; sie sind daher nicht vertrauenswürdig und dürfen später nicht für
Berechtigungen verwendet werden. Andere Einträge in `unsafeMetadata` bleiben
beim Speichern erhalten. Vor dem ersten Speichern wird der Name aus dem
Clerk-Konto vorgeschlagen.

Bei OAuth übernimmt `OAuthCompletion` den Übergang zwischen Anmeldung und
Registrierung, sobald Clerk die Anbieter-Verifizierung als `transferable`
meldet. Das gleicht den fehlenden Transfer im Rotating-Token-Rücksprung des
SDKs 0.0.18-beta aus. Zusätzliche Pflichtangaben werden weiterhin im
Clerk-Formular abgefragt. Fehlgeschlagene Übergänge lassen sich erneut versuchen.

`clerk_flutter` ist als lokale Kopie unter `packages/clerk_flutter` eingebunden.
Sie übernimmt den nativen OAuth-Rücksprung auch dann, wenn iOS WebKit ihn als
URL-Änderung oder Ladefehler meldet. Nach erkanntem Rücksprung werden weitere
WebView-Ereignisse ignoriert, damit kein irreführender Authentifizierungsfehler
angezeigt wird. Andere Ladefehler der Hauptseite bleiben sichtbar. Die Änderungen
sind in `packages/clerk_flutter/SENDIT_PATCHES.md` dokumentiert.

### iOS-Build im OneDrive-Ordner

Falls Xcode mit `resource fork, Finder information, or similar detritus not
allowed` abbricht, verhindern Finder-Metadaten im Cloud-Ordner die Signierung
der generierten Frameworks. In diesem Fall das Projekt in einem lokalen
Verzeichnis außerhalb von OneDrive bauen. Ein erneutes `flutter clean` allein
hilft nicht, wenn OneDrive die Metadaten wieder hinzufügt.

Alternativ kann nur der generierte Ordner `build/` über einen symbolischen
Link auf einen lokalen Ordner außerhalb von OneDrive zeigen. Der Quellcode
bleibt dabei im Projektverzeichnis. Diese lokale Verknüpfung wird nicht
eingecheckt und muss nach `flutter clean` gegebenenfalls neu angelegt werden.

Zum Ausführen wird ein angeschlossenes iPhone oder eine installierte
iOS-Simulator-Laufzeit in Xcode benötigt.

## Freundschaftsanfragen

Unter **Mein Profil → Freunde hinzufügen** lassen sich Fahrer nach ihrem
Profil- oder Clerk-Anzeigenamen suchen. Ohne Suchbegriff zeigt die Ansicht
offene Anfragen und eine Auswahl weiterer Fahrer. Fahrer erscheinen, sobald
sie sich mit eingerichteter Dienst-URL in der App angemeldet haben. Anfragen
lassen sich direkt in der jeweiligen Zeile senden, annehmen und ablehnen.
Angenommene Freunde erscheinen im Profil beider Konten und lassen sich dort
auch entfernen.

Der gemeinsame Dienst speichert Freundschaften in SQLite und prüft die
Clerk-Sitzung bei jedem Zugriff.

1. In `sendit/server` mit Node.js 24 oder neuer `npm ci` ausführen.
2. `CLERK_ISSUER` auf die HTTPS-Adresse der Clerk Frontend API aus dem
   Clerk Dashboard setzen. Mit `SENDIT_DB_PATH` lässt sich ein dauerhafter
   Datenbankpfad festlegen. Ohne Angabe verwendet der Dienst `sendit.sqlite`.
3. Den Dienst mit `npm start` starten. Standardmäßig lauscht er auf
   `127.0.0.1:3000`. Bei Bedarf lassen sich `HOST` und `PORT` setzen.
4. Die vom iPhone erreichbare HTTPS-Adresse des Dienstes in
   `clerk.local.json` unter `SENDIT_API_URL` eintragen. Beide Konten
   verwenden dieselbe Clerk-Anwendung und Dienst-URL. Falls ein Reverse Proxy
   eingesetzt wird, muss er `/events` ohne Pufferung weiterleiten.
5. Die App mit der aktualisierten Konfiguration neu starten.

Bei einem Update App und Dienst gemeinsam aktualisieren. Der Dienst
übernimmt bestehende Freundschaften und offene Anfragen beim Start.
Die Servertests laufen mit `npm test` in `sendit/server`.

### Deployment auf LeoCloud

Das gemeinsame Backend läuft unter `https://if240204.cloud.htl-leonding.ac.at`.
Die Kubernetes-Ressourcen stehen in `server/k8s/leocloud.yaml`.
Für die Ersteinrichtung gelten die [LeoCloud-Anleitung](https://cloud.htl-leonding.ac.at/llms.txt)
und die im Repository gespeicherten LeoCloud- und GHCR-Skills.

#### Continuous Deployment

Der Workflow **SendIt Backend CD** startet nach einem Push auf `Dev`, wenn
Dateien unter `sendit/server/` oder der CD-Workflow geändert wurden. Er führt
die Servertests mit Node.js 24 aus, veröffentlicht anschließend ein neues
`linux/amd64`-Image unter `ghcr.io/26-27-syp-3b/sendit-backend` und rollt
den veröffentlichten Image-Digest auf LeoCloud aus. Der Workflow ist auch
unter **Actions → SendIt Backend CD → Run workflow** für `Dev` aufrufbar.

Das Deployment verwendet `server/k8s/deploy-backend.sh`. Das Skript
aktualisiert das Image im bestehenden Deployment und prüft den Rollout,
die Image-ID der Pods, den PVC sowie HTTP 401 von `/overview` ohne Sitzung.
Der Job meldet einen Fehler, wenn eine dieser Prüfungen fehlschlägt.

Einmalige Konfiguration durch einen Repository-Admin mit Zugriff auf
den LeoCloud-Namespace `student-if240204`:

1. Das GitHub-Environment `leocloud` erstellen und die Deployment-Branches
   auf `Dev` beschränken.
2. Mit dem angemeldeten LeoCloud-Konto
   `kubectl apply -f server/k8s/cd-rbac.yaml` ausführen. Das Dienstkonto
   `sendit-cd` darf das Deployment `sendit-backend` aktualisieren und Pods
   sowie den PVC `sendit-data` prüfen.
3. Einen Kubeconfig mit dem Token und der CA aus dem Kubernetes-Secret
   `sendit-cd-token`, dem Kontext `leocloud` und dem Namespace
   `student-if240204` im GitHub-Environment als Secret
   `LEOCLOUD_KUBECONFIG` hinterlegen. Die API-Adresse lautet
   `https://api-server.cloud.htl-leonding.ac.at:6443`. Das dauerhafte Token
   kann durch Löschen seines Kubernetes-Secrets widerrufen werden.
4. Das Team-Paket ist gemäß Organisationsvorgabe privat. Ein GitHub-Token
   (classic) mit `read:packages` in einem Konto erstellen, das Zugriff auf
   das Paket hat. Anschließend aus `sendit/`
   `bash server/k8s/configure-pull-secret.sh <github-benutzername>` ausführen
   und das Token in die verdeckte Eingabe einfügen. Das Skript hinterlegt
   den Pull-Zugang im Kubernetes-Secret `sendit-ghcr-pull`. Der CD-Workflow
   bindet dieses Secret beim Image-Update ein. Zur Token-Erneuerung dasselbe
   Skript mit einem neuen Lese-Token ausführen. GitHub Actions veröffentlicht
   das Image mit seinem eigenen `GITHUB_TOKEN` und prüft den Registry-Digest.

#### Image manuell veröffentlichen

Nach dem Login bei GHCR in `sendit/server` die Tests ausführen und ein neues
Image für die amd64-Knoten bauen. Jeder Build erhält einen eigenen UTC-Tag.

```bash
npm ci
npm test
tag=$(date -u +%Y%m%d-%H%M%S)
image="ghcr.io/theodorrekrut/sendit-backend:$tag"
docker buildx build --platform linux/amd64 --provenance=false --sbom=false -t "$image" --push .
digest=$(docker buildx imagetools inspect "$image" --format '{{.Manifest.Digest}}')
echo "$image@$digest"
```

Das GHCR-Paket muss vom Cluster abrufbar sein. Der Build-Kontext enthält
ausschließlich die Backend-Module und npm-Manifeste. Die Veröffentlichung
des Pakets und ein gegebenenfalls benötigtes Pull-Secret sind im GHCR- und
LeoCloud-Skill beschrieben.

#### Konfigurieren und ausrollen

Die Clerk Frontend API aus derselben Clerk-Anwendung wie der Publishable Key
der App als `CLERK_ISSUER` setzen (HTTPS-Origin ohne Pfad). Diese öffentliche
Laufzeitkonfiguration liegt in einer ConfigMap des Clusters. Der Dienst
verifiziert die Sitzung über Clerk-JWKS und benötigt keinen Clerk Secret Key.

Nach `leocloud auth login` den Kontext und Namespace gegenprüfen:

```bash
kubectl config current-context
kubectl config view --minify -o jsonpath='{..namespace}'
```

Der Kontext muss `leocloud` und der Namespace `student-if240204` sein. Bei
Nutzung eines anderen LeoCloud-Kontos muss der Host im Ingress dem Ergebnis
von `leocloud get template nginx` entsprechen.

Aus `sendit/server` mit der tatsächlichen Clerk-Adresse aus dem Dashboard:

```bash
CLERK_ISSUER=https://your-instance.clerk.accounts.dev
kubectl create configmap sendit-backend-config \
  --from-literal=CLERK_ISSUER="$CLERK_ISSUER" --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f k8s/leocloud.yaml
kubectl rollout status deployment/sendit-backend
kubectl get pods -l app=sendit-backend
kubectl get pvc sendit-data
kubectl get pods -l app=sendit-backend -o jsonpath='{.items[0].status.containerStatuses[0].imageID}'
curl -s -o /dev/null -w '%{http_code}\n' https://if240204.cloud.htl-leonding.ac.at/overview
```

Der Pod muss `Running`, der PVC `Bound` und die API ohne gültige Sitzung
mit HTTP 401 erreichbar sein. Die Image-ID muss auf den Digest des in GHCR
veröffentlichten Images zeigen. LeoCloud übernimmt TLS. `/events` verwendet
NDJSON und wird ohne Proxy-Pufferung weitergeleitet.

Für manuelle Updates das Image mit einem neuen Tag veröffentlichen und
`bash k8s/deploy-backend.sh "$image@$digest"` ausführen. Das Image in
`k8s/leocloud.yaml` bezeichnet den Stand der Erstinstallation.
`Recreate` beendet die alte Instanz, bevor die neue startet. Dabei entsteht
eine kurze Unterbrechung. Der PVC `sendit-data` bleibt bestehen und enthält
die SQLite-Datei unter `/data/sendit.sqlite`. Den Claim bei einem Update
oder Neustart erhalten. Nach einer Änderung der Clerk-ConfigMap ist ein
`kubectl rollout restart deployment/sendit-backend` nötig.

#### App und Geräte prüfen

In `clerk.local.json` auf jedem Gerät `SENDIT_API_URL` auf
`https://if240204.cloud.htl-leonding.ac.at` setzen und die App vollständig
neu bauen oder mit `flutter run --dart-define-from-file=clerk.local.json`
starten. iOS und Android verwenden dieselbe URL und Clerk-Anwendung.

1. Mit zwei unterschiedlichen Konten anmelden, eine Freundschaft anfragen
   und bestätigen.
2. Einen Chat auf beiden Geräten öffnen und Nachrichten in beide Richtungen
   senden. Neue Nachrichten müssen unmittelbar über `/events` erscheinen.
3. Eine Ausfahrt erstellen und auf dem zweiten Gerät mitfahren.
4. `kubectl rollout restart deployment/sendit-backend` ausführen, den Rollout
   abwarten und Freundschaft, Nachrichten und Ausfahrt erneut abrufen. Den
   gleichen Test nach einem Update des Images durchführen.

## In-App-Chat

Für den Test auf zwei iPhones oder Simulatoren zwei Clerk-Konten anmelden.
Im Profil nach dem zweiten Fahrer suchen, eine Anfrage senden, ablehnen
und erneut senden. Nach dem Annehmen muss die Freundschaft auf beiden
Geräten im Profil erscheinen. Einen Chat öffnen, eine Nachricht senden und
auf dem zweiten Gerät die Ungelesen-Markierung prüfen. Beim Öffnen des Chats
muss die Markierung verschwinden. Anschließend eine Nachricht im offenen Chat
empfangen und die Freundschaft entfernen.

## Ausfahrten

Ausfahrten nutzen denselben Dienst und dieselbe SQLite-Datei wie
Freundschaftsanfragen und Chat. Bei **Nur Freunde** sind ausschließlich
bestätigte Freundschaften für die Sichtbarkeit maßgeblich. Eine
Gruppenausfahrt ist für die aktuellen Mitglieder der gewählten Gruppe sichtbar.

Im Tab **Ausfahrten** bleiben GPS-Aufzeichnung und Verlauf verfügbar.
Über **Ausfahrt erstellen** lassen sich Treffpunkt, Abfahrtszeit, Sichtbarkeit
und optional eine Route festlegen. Berechnete Routen lassen sich in der
**Karte** als kontogebundene Vorlage speichern. Bevorstehende Ausfahrten
erscheinen in der Übersicht und auf der Karte. Über **Mitfahren** melden
sich andere berechtigte Fahrer an.

Unter **Freunde und Gruppen** lassen sich Gruppen erstellen und Einladungen
für Freundschaften oder Gruppenmitgliedschaften ausstellen. Die Codes sind
24 Stunden gültig und einmal einlösbar. Für Freundschaftscodes müssen beide
Fahrer bereits ein Profil im gemeinsamen Dienst haben.

## Prüfen

### Fahrtenaufzeichnung und Abmelden

Laufende Fahrten werden nach GPS-Punkten, zusätzlich alle fünf Sekunden und
beim Wechsel in den Hintergrund lokal zwischengespeichert. Jede Benutzer-ID
hat eine eigene Datei im App-Datenverzeichnis. Eine vollständig geschriebene
temporäre Datei ersetzt den letzten Zwischenstand, sodass ein abgebrochener
Schreibvorgang die vorherige Sicherung nicht überschreibt.

Nach einem Neustart wird der letzte erfolgreich geschriebene Zwischenstand
pausiert wiederhergestellt. Auf der Karte kann die Fahrt fortgesetzt,
gespeichert oder nach Bestätigung verworfen werden. Die Unterbrechung zählt
weder zur Fahrtdauer noch zur Strecke. Bei einem abrupten Abbruch können noch
nicht fertig geschriebene Änderungen fehlen. Schreib- und Lesefehler werden
angezeigt; ein vorhandener, nicht lesbarer Zwischenstand wird erst nach
ausdrücklichem Verwerfen überschrieben.

Bei laufender oder pausierter Fahrt bieten die Einstellungen und das
Clerk-Benutzermenü vor dem Abmelden **Speichern**, **Verwerfen** und
**Abbrechen** an. Dasselbe gilt beim Kontowechsel. Erst nach erfolgreichem
Speichern wird die Sitzung beendet; bei einem Schreibfehler bleibt die Fahrt
pausiert und kann erneut gespeichert werden. Ohne GPS-Punkte ist nur das
bewusste Verwerfen oder Abbrechen möglich.

Die Widget-Tests prüfen die echten Einstellungs- und Clerk-Buttons mit einem
lokalen Auth-Testdouble. Folgende Geräteprüfungen bleiben zusätzlich nötig:

1. Über Clerk anmelden, eine Fahrt starten und GPS-Punkte erfassen.
2. Auf Android und iPhone den Bildschirm sperren, weitergehen, entsperren und
   prüfen, dass zusätzliche Punkte und die Fahrtdauer aufgezeichnet wurden.
3. Sowohl laufend als auch pausiert über Einstellungen und Clerk abmelden:
   Abbrechen erhält die Fahrt; Speichern erhält sie nach erneutem Login in der
   Historie; Verwerfen legt keinen neuen Historieneintrag an.
4. Bei mehreren Konten wechseln und prüfen, dass die Fahrt ausschließlich in
   der Historie des ursprünglichen Benutzers liegt.
5. Während einer laufenden und einer pausierten Fahrt den App-Prozess beenden,
   neu starten und mit demselben Konto anmelden. Die Fahrt muss pausiert mit
   dem letzten Zwischenstand erscheinen. Fortsetzen, Speichern und Verwerfen
   testen; nach Speichern/Verwerfen darf sie nicht erneut wiederhergestellt
   werden.

### Automatisierte Tests

```bash
flutter analyze
flutter test
```

Für einen vollständigen Test im Simulator:

1. Über **Sign up** mit einer erreichbaren E-Mail-Adresse registrieren und den
   Verifizierungscode eingeben.
2. Prüfen, dass die Startansicht und das Benutzerprofil erscheinen.
3. App neu starten und prüfen, dass die Sitzung erhalten bleibt.
4. Über den Benutzerbutton abmelden und anschließend erneut anmelden.
5. OAuth mit einem neuen Anbieter-Konto testen: Nach dem Rücksprung müssen
   die Startansicht oder noch ausstehende Pflichtangaben erscheinen.
6. Mit demselben OAuth-Konto erneut anmelden und den Sitzungserhalt nach
   einem App-Neustart prüfen.
7. Profil bearbeiten, speichern und prüfen, dass die Angaben sofort und nach
   einem App-Neustart erscheinen. Erneut bearbeiten, abbrechen und prüfen,
   dass die alten Angaben bleiben.

Das [Clerk Flutter SDK](https://pub.dev/packages/clerk_flutter) ist aktuell eine
communitygepflegte Beta. Die Einrichtung ist im
[Flutter Quickstart](https://docs.page/clerk-community/clerk-sdk-flutter/getting-started/quickstart)
beschrieben.
