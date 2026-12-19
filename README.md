# 🌙 SleepCycleAlarm

Eine native iOS-App (iOS 26+) mit **WidgetKit** (Home- & Sperrbildschirm) und **`AlarmKit`**, die deine optimale Aufwachzeit anhand von Schlafzyklen berechnet – inklusive adaptivem Morgen-Feedback, Power-Nap-Modus und Apple-Health-ähnlicher Schlafstatistik.

---

## ✨ Features

- **Schlafzyklus-Berechnung:** Berechnet aus aktueller Uhrzeit, persönlicher Einschlafzeit (~10 Min), Zykluslänge (~90 Min) und Aufwach-Toleranzfenster die ideale Weckzeit vor deiner Wochentags-Deadline.
- **Direkte System-Wecker (`AlarmKit`):** Stellt echte iOS-Systemwecker direkt aus der App – ohne Kurzbefehle-App und ohne Fensterwechsel. Klingelt auch im Lautlos- und Fokus-Modus.
- **Live-Sync & Ausschalten:** Aktive Wecker werden prominent angezeigt und synchronisieren sich automatisch, wenn du den Wecker am Sperrbildschirm beendest.
- **Power-Nap-Modus:** 1-Tap-Buttons für **20 Min** (vor dem Tiefschlaf) oder **90 Min** (1 voller Zyklus).
- **Wochentags-Planer:** Individuelle späteste Aufwachzeiten für Montag bis Sonntag.
- **Indirektes Morgen-Feedback & Lernen:** Kurze 1-Tap-Stimmungsabfrage (überspringbar), die deine Parameter im Hintergrund automatisch feinjustiert.
- **Schlafstatistik (`Swift Charts`):** Interaktives Balkendiagramm für **7 Tage / 30 Tage / Jahr** inklusive Verlaufsverwaltung.
- **Eigene Wecktöne:** Importiere beliebige `.mp3`-, `.m4a`- oder `.wav`-Dateien aus der iPhone-Dateien-App inklusive direkter Hörprobe.
- **Home- & Sperrbildschirm-Widgets:** Zeigt den aktiven Wecker oder die nächste berechnete Weckzeit direkt auf dem Home- und Sperrbildschirm.

---

## 🛠 Installation auf deinem iPhone

1. Repository klonen und `SleepCycleAlarm.xcodeproj` in **Xcode** öffnen.
2. iPhone per USB anschließen und oben als Zielgerät auswählen.
3. Bei beiden Targets (`SleepCycleAlarm` & `SleepWidgetExtension`) unter **Signing & Capabilities → Team** deine Apple-ID auswählen *(bei einem kostenlosen Personal Team ggf. eine eigene eindeutige Bundle-ID vergeben und App Groups entfernen, falls nicht unterstützt)*.
4. **⌘R** drücken und beim ersten Start auf dem iPhone die Wecker-Berechtigung erlauben.

---

## 📁 Projektstruktur

- `App/` – SwiftUI Views, Assets (`AppIcon`), Info.plist & Entitlements
- `Widget/` – WidgetKit-Extension für Home- & Sperrbildschirm
- `Shared/` – Gemeinsame Modelle, adaptiver Schlaf-Algorithmus, `SleepStore` & `NativeAlarmManager` (`AlarmKit`)
