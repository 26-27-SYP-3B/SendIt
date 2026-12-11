# SendIt – Designkonzept „Asphalt & Zündorange“

Einheitliches Farbschema und UI-Stil für die SendIt-App. Gilt für alle Screens.
Neue Widgets halten sich an diese Vorgaben. Fragen oder Änderungswünsche bitte im Team besprechen und dann hier eintragen.

---

## 1. Idee

SendIt vernetzt Motorradfahrer. Das Design greift die Welt der Straße auf:

- **Asphalt** als ruhige, dunkle Grundfarbe für Text und den Dunkelmodus
- **Zündorange** als einzige Signalfarbe, also für alles, was der Nutzer tun soll
- **Fahrbahnblau** nur auf der Karte, für Route und eigenen Standort
- **Barlow** als Schrift. Sie ist an Verkehrsschilder angelehnt und auch während der Fahrt gut lesbar.

Ziele: modern, übersichtlich, benutzerfreundlich, mit großen Tippflächen und klaren Kontrasten.
Hell ist der Standard. Der Dunkelmodus ist für die Fahrt am Abend da und folgt der Systemeinstellung.

---

## 2. Farbpalette

| Name | Flutter `ColorScheme` | Hell | Dunkel | Verwendung |
|---|---|---|---|---|
| Zündorange | `primary` | `#C44D14` | `#FF8A50` | Haupt-Buttons, aktive Tabs, Ziel-Marker |
| Text auf Orange | `onPrimary` | `#FFFFFF` | `#2A1206` | Text/Icons auf Haupt-Buttons |
| Orange hell | `primaryContainer` | `#FFDCCD` | `#5C2A10` | Tonal-Buttons, Hintergrund des aktiven Tabs |
| Text auf Orange hell | `onPrimaryContainer` | `#5A1D00` | `#FFDCCD` | Text/Icons darauf |
| Asphalt | `secondary` | `#3A3E45` | `#C3C6CC` | Sekundäre Elemente, Chips |
| Text auf Asphalt | `onSecondary` | `#FFFFFF` | `#1B1D21` | |
| Fahrbahnblau | `tertiary` | `#2F6FDE` | `#6F9CFF` | **Nur Karte:** Route, eigener Standort |
| Text auf Blau | `onTertiary` | `#FFFFFF` | `#0B1B3D` | |
| Hintergrund | `surface` | `#F7F5F2` | `#16181B` | Screen-Hintergrund |
| Karte / Feld | `surfaceContainerLowest` | `#FFFFFF` | `#1F2226` | Karten, Eingabefelder, NavigationBar |
| Fläche erhöht | `surfaceContainerHigh` | `#EFECE7` | `#272A2F` | Statistik-Kacheln, Sheets |
| Text | `onSurface` | `#1B1D21` | `#ECEAE6` | Standardtext, Icons |
| Text grau | `onSurfaceVariant` | `#5B6068` | `#A3A7AE` | Labels, Hilfetexte, Platzhalter |
| Kontur | `outline` | `#CFCBC4` | `#41454C` | Rahmen von Karten, Feldern, Trennlinien |
| Fehlerrot | `error` | `#B3261E` | `#FFB4AB` | Abmelden, Löschen, Fehlermeldungen |
| Text auf Rot | `onError` | `#FFFFFF` | `#690005` | |
| Grün | `success` (ThemeExtension) | `#2E7D4F` | `#7FD6A0` | „Gespeichert“, „Ziel erreicht“ |

### Farbregeln

- **Orange ist für Aktionen reserviert.** Pro Screen gibt es nur eine Hauptaktion in Orange.
- **Blau nur auf der Karte**, damit Route und Aktion nie verwechselt werden. Orange und Blau unterscheiden sich auch bei Rot-Grün-Schwäche deutlich.
- **Destruktive Aktionen** (Abmelden, Löschen) immer in `error`, nie in Orange.
- **Keine Hex-Werte in Widgets.** Farben kommen immer aus `Theme.of(context).colorScheme`.
- Kontrast: Text erfüllt mindestens 4,5 : 1 (WCAG AA) in beiden Modi. Weiß auf `#C44D14` hat etwa 4,8 : 1.
  Das hellere Markenorange `#F26A21` daher **nicht** als Button-Hintergrund mit weißem Text verwenden. Es darf nur im Logo oder als Fläche ohne Text vorkommen.

---

## 3. Schrift

| Rolle | Flutter `TextTheme` | Schrift | Größe | Zeilenhöhe |
|---|---|---|---|---|
| Große Zahl (Statistik, Distanz) | `displaySmall` | Barlow Condensed 700 | 36 px | 1.1 |
| Screen-Titel (AppBar) | `headlineSmall` | Barlow Condensed 700 | 24 px | 1.15 |
| Karten-Titel | `titleMedium` | Barlow Condensed 700 | 19 px | 1.2 |
| Fließtext | `bodyLarge` | Barlow 400 | 16 px | 1.5 |
| Kleiner Text | `bodyMedium` | Barlow 400 | 14 px | 1.45 |
| Button | `labelLarge` | Barlow 600 | 15 px | 1.2 |
| Label über Feldern | `labelMedium` | Barlow 500 | 12 px | 1.3 |

- Beide Schriften sind kostenlos (Google Fonts, Open Font License).
- Einbinden über das Paket `google_fonts` oder als Dateien in `assets/fonts/` (empfohlen, damit die App offline gleich aussieht).
- Text in Satzschreibweise, keine GROSSBUCHSTABEN auf Buttons.
- Kleinste Schriftgröße: 12 px.

---

## 4. Icons

- **Material Symbols Rounded**, 24 px, Strichstärke 400
- Unausgewählt als **Kontur** (`Icons.home_outlined`), ausgewählt **gefüllt** (`Icons.home`)
- Icons stehen immer zusammen mit Text oder haben einen `tooltip` / `semanticLabel`
- Verwendete Icons:

| Bedeutung | Icon |
|---|---|
| Start | `home` |
| Karte | `map` |
| Ausfahrten | `two_wheeler` |
| Route erstellen | `alt_route` |
| Eigener Standort | `my_location` |
| Profil bearbeiten | `edit` |
| Einstellungen | `settings` |
| Konto | `person` |
| Privatsphäre | `shield_person` |
| Benachrichtigungen | `notifications` |
| Abmelden | `logout` |
| Keine Verbindung | `wifi_off` |

---

## 5. Abstände und Radien

Alle Abstände liegen im 4-px-Raster.

| Token | Wert | Verwendung |
|---|---|---|
| `xs` | 4 px | Icon zu Text |
| `s` | 8 px | Elemente innerhalb einer Gruppe |
| `m` | 12 px | Abstand zwischen Karten |
| `l` | 16 px | Seitenrand, Innenabstand von Karten |
| `xl` | 24 px | Abstand zwischen Abschnitten |
| `xxl` | 32 px | großer Abstand oben/unten |

| Radius | Wert | Verwendung |
|---|---|---|
| klein | 8 px | Chips |
| normal | 12 px | Buttons, Eingabefelder |
| groß | 16 px | Karten, FAB |
| Sheet | 24 px | Bottom-Sheets (nur oben) |

- Inhalte sind maximal **480 px** breit (zentriert auf Tablet/Web).
- Tippflächen mindestens **48 × 48 px**.
- Schatten nur für schwebende Elemente (FAB, Bottom-Sheet, Suchleiste auf der Karte). Karten haben einen Rahmen, keinen Schatten.

---

## 6. Komponenten

### Buttons

| Typ | Flutter-Widget | Wann |
|---|---|---|
| Haupt-Button | `FilledButton` | **eine** Hauptaktion pro Screen (Anmelden, Speichern, Route übernehmen) |
| Tonal-Button | `FilledButton.tonal` | zweite wichtige Aktion (Profil bearbeiten) |
| Rahmen-Button | `OutlinedButton` | neutrale Aktionen (Abbrechen, Einstellungen, Mit Passkey anmelden) |
| Text-Button | `TextButton` | Links im Text (Registrieren, Erneut versuchen) |
| Gefahr-Button | `FilledButton` mit `error`/`onError` | Abmelden, Löschen |
| FAB | `FloatingActionButton` | nur auf der Karte (eigener Standort) |

- Höhe 48 px, Radius 12 px, horizontales Padding 20 px, Schrift `labelLarge`
- Icon links vom Text, 20 px
- Bei Ladezustand: Button deaktivieren, Text ändern („Abmelden…“), Breite bleibt gleich
- Zwei Buttons nebeneinander: links `OutlinedButton` (Abbrechen), rechts `FilledButton` (Speichern), beide gleich breit

### Karten

- `Card` mit `surfaceContainerLowest`, Rahmen 1 px `outline`, Radius 16 px, `elevation: 0`
- Innenabstand 16 px, Titel in `titleMedium`
- Feld-Darstellung: Label (`labelMedium`, grau) über Wert (`bodyLarge`)
- Leere Werte: „Noch nicht angegeben“ in grau und kursiv

### Eingabefelder

- `TextField` mit `OutlineInputBorder`, Radius 12 px, gefüllt mit `surfaceContainerLowest`
- Fokus: Rahmen 2 px `primary`, Label in `primary`
- Fehler: Rahmen und Hilfetext in `error`, Text sagt, was zu tun ist
- Zeichenzähler rechts unter dem Feld (z. B. „53 / 300“)

### Navigation

- `NavigationBar` unten, maximal 4 Tabs: **Start · Karte · Ausfahrten** (+ später Profil/Community)
- Aktiver Tab: gefülltes Icon, Indikator in `primaryContainer`
- Unterseiten (Einstellungen, Profil bearbeiten) öffnen sich mit `AppBar` und Zurück-Pfeil. Formulare haben ein ✕ zum Schließen.

### Karte

- Route: Linie 6 px `tertiary` mit 2 px weißem Rand
- Startpunkt: Kreis `tertiary` mit weißem Rand
- Ziel-Marker: Pin in `primary`
- Eigener Standort: blauer Punkt mit weißem Rand
- Suchleiste oben als schwebende Pille (Radius 24 px)
- Routeninfo unten als Bottom-Sheet: Distanz und Dauer groß (`displaySmall`), darunter die Hauptaktion

### Meldungen

- Kurze Bestätigungen: `SnackBar` („Profil gespeichert“)
- Keine Verbindung: Banner in `errorContainer` mit Icon `wifi_off` und Button „Erneut versuchen“
- Fehler blockieren nie den ganzen Screen, wenn der Rest weiter funktioniert

---

## 7. Texte (UX-Copy)

- Deutsch, **du-Form**, freundlich und kurz
- Buttons sind Verben: „Speichern“, „Abmelden“, „Route übernehmen“, nicht „OK“
- Fehlermeldungen sagen, was passiert ist und was man tun kann:
  „Keine Verbindung. Erneut versuchen?“
- Zahlen mit Einheit und Tausenderpunkt: „1.240 km“, „ca. 1 h 05 min“

---

