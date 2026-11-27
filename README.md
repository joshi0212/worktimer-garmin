# WorkTimer

Stoppuhr-App für die **Garmin Forerunner 265**, mit der du Arbeitszeiten erfasst.
Jede Messung wird einem **Programm** (Arbeitsschritt, z. B. `MONTAGE` mit Kürzel `MO`) und optional einem **Abschnitt** `0`–`9` zugeordnet.
Die Bedienung läuft über **START** (OK + Halte-Funktionen), **BACK** (Zurück) und die **Morse-Tasten** UP und DOWN. Texte gibst du per **Morsecode** ein.

---

## 🚀 Schnellstart – was du jetzt tun musst

Das Projekt ist komplett angelegt und kompiliert fehlerfrei.
Offen sind noch drei Etappen. Du kannst nach jeder aufhören, jede baut auf der vorherigen auf.

| Etappe | Ergebnis | Aufwand |
|---|---|---|
| **A** | App läuft im Simulator (ohne Sync) | ~5 min |
| **B** | Sync in ein Google Sheet funktioniert (getestet im Simulator) | ~10 min |
| **C** | App läuft auf der echten Uhr und synchronisiert übers Handy | ~10 min |

### Etappe A – App im Simulator starten

```sh
cd ~/WorkTimer
monkeyc -d fr265 -f monkey.jungle -o bin/app.prg -y ~/.garmin/developer_key.der -w -l 3
connectiq &                      # Simulator öffnen, warten bis das Fenster da ist
monkeydo bin/app.prg fr265       # App in den Simulator laden
```

Oder in Zed: Task **Simulator starten**, danach **Build & Run (fr265)**.

Dann die [Test-Checkliste](#7-test-checkliste) durchgehen:
- Tasten **mit der Maus** auf dem Uhrenbild gedrückt halten (Abschnitt 4.3).
- Kurztest: START ~0,8 s halten → `+ NEU` mit START → Programm `TEST` / Kürzel `ET` / Ziffer `3` anlegen (jeweils START = weiter) → START → `ET` morsen → START → Stoppuhr mit START starten/stoppen, mit START halten oder BACK (LAP) speichern.

> Im Hauptmenü steht danach `Offen 1`. Das ist richtig so: Die Sync-Adresse ist noch der Platzhalter. Die Messung wartet in der Queue und geht nicht verloren.

**Wenn etwas komisch aussieht** (Text abgeschnitten, Ziffern überlappen): Screenshot machen (Simulator-Menü *File*, oder `Cmd+Shift+4` auf dem Mac), dann lassen sich die Abstände anpassen.

### Etappe B – Google Sheet als Sync-Ziel einrichten

Die Uhr schickt ihre Messungen an ein kleines **Google Apps Script**, das sie in dein Google Sheet schreibt. Du brauchst keinen Server und kein Docker, nur ein Google-Konto.

1. **Tabelle anlegen:** [sheets.new](https://sheets.new) öffnen und die Tabelle z. B. `WorkTimer` nennen.
2. **Script einfügen:** In der Tabelle **Erweiterungen → Apps Script** öffnen. Den Inhalt von `Code.gs` komplett durch [`google-sheets/Code.gs`](google-sheets/Code.gs) ersetzen und speichern (`Cmd+S`).
3. **Einmalig `setup` ausführen:** Oben in der Funktionsauswahl `setup` wählen → **Ausführen**.
   - Google fragt nach Berechtigungen: **Berechtigungen prüfen** → dein Konto → *„Google hat diese App nicht überprüft“* → **Erweitert** → **Zu WorkTimer wechseln (unsicher)** → **Zulassen**. Das ist normal bei eigenen Scripts.
   - Im **Ausführungsprotokoll** steht danach `SYNC_TOKEN (in Secrets.mc eintragen): 3f9a…`. **Diesen Token kopieren.**
   - In der Tabelle gibt es jetzt das Blatt `Messungen` mit Kopfzeile.
   - 
1. **Als Web-App bereitstellen:** **Bereitstellen → Neue Bereitstellung** → Zahnrad → **Web-App**
   - *Ausführen als:* **Ich**
   - *Zugriff:* **Jeder** (nötig, weil die Uhr sich nicht bei Google anmelden kann. Geschützt wird über den Token.)
   - **Bereitstellen** → die **Web-App-URL** kopieren (endet auf `/exec`).
5. **Testen** im Terminal (URL und Token einsetzen):
   ```sh
   URL="https://script.google.com/macros/s/…/exec"; TOKEN="…"
   curl -L "$URL"     # -> {"status":"ok","service":"worktimer-sync"}
   curl -L "$URL?token=$TOKEN&d=test_1,1763575512,ET,TEST,1,83400"
   # -> {"status":"ok","added":1}   (zweiter Aufruf: "added":0 -> Deduplizierung klappt)
   ```
   Im Blatt `Messungen` steht jetzt die Zeile `test_1`. Die kannst du wieder löschen.
6. **App konfigurieren:** `source/Secrets.mc.example` nach `source/Secrets.mc` kopieren (wird nicht committet) und eintragen:
   ```monkeyc
   const SYNC_URL = "https://script.google.com/macros/s/…/exec";
   const SYNC_TOKEN = "<dein Token aus Schritt 3>";
   ```
7. **Neu bauen & in den Simulator laden** (Etappe A, Befehle 1 + 3). Im Hauptmenü wird aus `Offen N` nach ein paar Sekunden `Sync OK`, und die Messungen aus Etappe A stehen im Sheet.
8. **Offline-Fall testen:** Im Simulator **Settings → Connection Type** auf „offline“ stellen bzw. die Verbindung trennen → Messung speichern → `Offen 1`. Wieder verbinden → Hauptmenü neu öffnen (START → Messen, BACK zurück) → `Sync OK`.

> **Script geändert?** Dann **Bereitstellen → Bereitstellungen verwalten → Bearbeiten (Stift) → Version: Neue Version → Bereitstellen**. So bleibt die URL gleich. Eine *neue* Bereitstellung erzeugt eine neue URL.

### Etappe C – Echte Uhr

1. **Bauen** (Etappe A, Zeile 1). Die `SYNC_URL` aus Etappe B funktioniert unverändert auch auf der Uhr, weil sie bereits HTTPS ist.
2. **Auf die Uhr kopieren:** Uhr per USB anschließen, mit [OpenMTP](https://openmtp.ganeshrvel.com) öffnen und `bin/app.prg` nach `GARMIN/APPS/` ziehen. Uhr trennen, die App erscheint als **WorkTimer**.
3. **Handy:** Die Garmin-Connect-App muss installiert und per Bluetooth mit der Uhr verbunden sein. Über sie läuft der Sync.
4. **Auf der Uhr prüfen:**
   - Vibrationen: 1× bei 0,4 s, 2× bei 1,2 s, Ticks beim Morsen
   - Lesbarkeit auf dem AMOLED-Display
   - Nach einer Messung wechselt `Offen 1` → `Sync OK`, und die Zeile erscheint im Sheet

**Danach:** Daten direkt aus dem Sheet in R oder MATLAB laden ([Abschnitt 11](#11-sync-zu-google-sheets)).

> ⚠️ Vergiss nicht: Nach jeder Änderung an `Config.mc` neu bauen **und** die neue `app.prg` wieder auf die Uhr kopieren.

---

## Inhalt

0. [Schnellstart – was du jetzt tun musst](#-schnellstart--was-du-jetzt-tun-musst)
1. [Voraussetzungen](#1-voraussetzungen)
2. [Projektstruktur](#2-projektstruktur)
3. [Bauen](#3-bauen)
4. [Im Simulator testen](#4-im-simulator-testen)
5. [Bedienung](#5-bedienung)
6. [Morse-Tabelle](#6-morse-tabelle)
7. [Test-Checkliste](#7-test-checkliste)
8. [Auf die echte Uhr laden](#8-auf-die-echte-uhr-laden)
9. [Anpassen (Tasten, Zeiten, Limits)](#9-anpassen)
10. [Datenformat & Export](#10-datenformat--export)
11. [Sync zu Google Sheets (für MATLAB/R)](#11-sync-zu-google-sheets)
12. [Fehlerbehebung](#12-fehlerbehebung)

---

## 1. Voraussetzungen

| Komponente | Version / Ort |
|---|---|
| Connect IQ SDK | 9.3.0 – `~/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.3.0-…` |
| Geräteprofil | `fr265` (im SDK-Manager unter *Devices* installiert) |
| Java | JDK 17 |
| Developer-Key | `~/.garmin/developer_key.der` |

Prüfen:

```sh
monkeyc --version                 # -> Connect IQ Compiler version: 9.3.0
ls ~/.garmin/developer_key.der    # muss existieren
```

Falls noch kein Key existiert:

```sh
mkdir -p ~/.garmin
openssl genrsa -out ~/.garmin/developer_key.pem 4096
openssl pkcs8 -topk8 -inform PEM -outform DER \
  -in ~/.garmin/developer_key.pem -out ~/.garmin/developer_key.der -nocrypt
```

Falls `monkeyc` nicht gefunden wird, ergänze den SDK-Pfad in `~/.zshrc`:

```sh
export PATH="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.3.0-2026-10-20-95888f262/bin:$PATH"
```

> **Hinweis:** Die Geräte-ID im SDK lautet `fr265`, nicht `forerunner265`.

---

## 2. Projektstruktur

```
WorkTimer/
├── manifest.xml              App-ID, Typ watch-app, minApiLevel 4.2.0, Gerät fr265
├── monkey.jungle             Build-Konfiguration
├── CLAUDE.md                 Projektregeln für Claude Code
├── .zed/tasks.json           Zed-Tasks (Simulator / Build & Run / Kompilieren)
├── google-sheets/
│   └── Code.gs               Google Apps Script: Sync-Empfänger, schreibt ins Sheet
├── resources/
│   ├── strings/strings.xml   App-Name
│   └── drawables/            Launcher-Icon (60×60 PNG) + drawables.xml
└── source/
    ├── MainApp.mc            App-Einstieg + Navigation (Nav)
    ├── Config.mc             Tastenbelegung, Zeitschwellen, Limits
    ├── ButtonController.mc   Tastenauswertung (Haltedauer, Morse) + Vibration
    ├── KeyHints.mc           Tastenbeschriftungen am Displayrand
    ├── MorseDecoder.mc       ITU-Morse-Tabelle A–Z, 0–9
    ├── StorageManager.mc     Programme, Messungen, Offline-Queue, Persistenz, Formatierung
    ├── SyncManager.mc        Sync der Queue per makeWebRequest
    ├── HomeView.mc           Hauptmenü: Tabelle der Messungen, Auswahl + Löschen
    ├── ProgramListView.mc    Programmliste: neu anlegen / umbenennen
    ├── CreateProgramView.mc  Neues Programm anlegen
    ├── SelectProgramView.mc  Programm für die Messung wählen
    └── StopwatchView.mc      Stoppuhr
```

---

## 3. Bauen

```sh
cd ~/WorkTimer
monkeyc -d fr265 -f monkey.jungle -o bin/app.prg -y ~/.garmin/developer_key.der -w -l 3
```

- `-l 3`: strengste Typprüfung
- `-w`: Warnungen anzeigen

Erwartete Ausgabe: `BUILD SUCCESSFUL`, ohne Warnungen.

**In Zed:** `Cmd+Shift+P` → `task: spawn` → **Nur Kompilieren (fr265)**.

---

## 4. Im Simulator testen

### 4.1 Simulator starten

```sh
connectiq &
```

Oder in Zed die Task **Simulator starten**. Das Simulatorfenster muss offen sein, bevor du die App lädst.

### 4.2 App bauen & laden

```sh
monkeyc -d fr265 -f monkey.jungle -o bin/app.prg -y ~/.garmin/developer_key.der -w -l 3 \
  && monkeydo bin/app.prg fr265
```

Oder in Zed die Task **Build & Run (fr265)**. Nach jeder Code-Änderung einfach erneut ausführen. Die App wird dabei im laufenden Simulator ersetzt.

### 4.3 Tasten im Simulator

| Uhr | Funktion in der App | Im Simulator |
|---|---|---|
| oben rechts (START/STOP) | **OK** (kurz / doppelt / halten / lang), bestätigt auch ein offenes Morsezeichen | anklicken bzw. gedrückt halten |
| unten rechts (BACK/LAP) | **Zurück**, sehr lang halten = App beenden | anklicken bzw. gedrückt halten |
| Mitte links (UP) | **Morse-Punkt** `.` | anklicken |
| unten links (DOWN) | **Morse-Strich** `-` (halten = Backspace) | anklicken bzw. gedrückt halten |

**Wichtig:** Die App wertet aus, **wie lange** eine Taste gehalten wird. Halte deshalb die **Maustaste** auf dem Uhrenbild so lange gedrückt, wie du die echte Taste halten würdest.
Je nach Simulatorversion funktionieren auch Tastaturkürzel (z. B. `Enter` für START, `Esc` für BACK). Die Maus ist am zuverlässigsten, weil Drücken und Loslassen sauber getrennt ankommen.

### 4.4 Vibration im Simulator

Der Simulator vibriert natürlich nicht. Ob und wann die App vibriert, siehst du nur auf der echten Uhr.
Im Simulator erkennst du die Schwellen am Verhalten: Nach 1,2 s gedrückt halten springt die App sofort zurück, auch ohne Loslassen.

### 4.5 Gespeicherte Daten ansehen / zurücksetzen

Die App speichert Programme und Messungen dauerhaft. Sie bleiben auch nach einem erneuten `monkeydo` erhalten.

- **Ansehen/Bearbeiten:** Simulator-Menü **File → Edit Persistent Storage → Edit Application.Storage Data**. Die Menübezeichnung kann je nach Version leicht abweichen.
- **Zurücksetzen:** Im selben Menü die Daten löschen, oder **File → Delete All Apps** und die App neu laden.

### 4.6 Logs & Abstürze

Laufzeitfehler (z. B. `Unhandled Exception`) erscheinen im Terminal, in dem `monkeydo` läuft. Die Zeilennummern stammen aus `bin/app.prg.debug.xml`.

---

## 5. Bedienung

### 5.1 Tasten-Timing

**START (OK-Knopf, im Code `F_KEY`)**

| Dauer | Aktion | Vibration |
|---|---|---|
| < 0,4 s (kurz) | **OK**: Weiter / Speichern / Messen / Stoppuhr starten / Start-Pause / Öffnen. Mit offenem Morsezeichen: nur dieses Zeichen bestätigen | – |
| 2× kurz (Doppelklick, nur Hauptmenü ohne Auswahl) | Zuletzt gemessenes Programm direkt starten (Auswahl übersprungen) | – |
| 0,4 – 1,2 s (halten) | Sonderaktion: Programmliste (Hauptmenü), Messung speichern (Stoppuhr), Feld leeren (Name/Neu) | 1× kurz bei 0,4 s |
| ≥ 1,2 s (sehr lang) | Sofort zurück ins Hauptmenü (Stoppuhr: ungespeicherte Zeit wird verworfen) | 2× deutlich bei 1,2 s |

**BACK**

| Dauer | Aktion | Vibration |
|---|---|---|
| kurz | **Zurück** (offenes Morsezeichen wird zuerst verworfen). Hauptmenü: Auswahl aufheben. Stoppuhr: bei 0:00 zurück zu „Messen“, sonst Runde speichern (LAP) | – |
| ≥ 2,5 s (sehr lang) | **App beenden** – aus jedem Screen (`BACK_QUIT_MS`) | 2× deutlich bei 2,5 s |

**Morse-Tasten**

| Taste | Bedeutung | Vibration |
|---|---|---|
| UP drücken | Punkt `.` | sehr kurz |
| DOWN drücken | Strich `-` | etwas länger |
| DOWN ≥ 0,8 s halten | Backspace: verwirft zuerst die offene Morsefolge, sonst das letzte Zeichen | Doppel-Tick |
| START drücken oder 1 s Pause | Zeichen wird abgeschlossen und übernommen | – (ungültige Folge: Fehler-Vibration) |
| BACK | offenes Zeichen verwerfen | Doppel-Tick |

Die LIGHT-Taste (oben links) reicht das System nicht an Apps weiter, deshalb bestätigt START.
Damit ein zu spätes START nach dem automatischen Abschluss nicht gleich weiterschaltet, wirkt START kurz erst 1,2 s nach diesem Abschluss (`CONFIRM_GUARD_MS`).

Während du tippst, erscheint die aktuelle Folge als Punkte/Striche, und das Feld zeigt schon den Buchstaben, den die Folge ergeben würde (in Morsefarbe, `?` = ungültig). Am Rand stehen kleine Symbole neben den Tasten (`•` `–` `OK` `<`, in Listen Pfeile).

### 5.2 Ablauf

```
            START                  START (Code gültig)
 HOME  ───────────────▶  MESSEN  ─────────────────────▶  STOPPUHR
  │  ▲ ◀── BACK ─────────   ▲ ◀── BACK (bei 0:00) ──────────  │
  │  └──────────────── START sehr lang (aus jedem Screen) ───┘
  │ START halten
  ▼
 PROGRAMME ── "+ NEU" ──▶ NEU (Programm anlegen) ── gespeichert ──▶ HOME
     │  ▲
     │  └──── gespeichert / BACK ──────┐
     └── Programm ──▶ NAME (umbenennen)
 BACK in NEU: einen Schritt zurück (aus Schritt 1 zur Programmliste)
 BACK sehr lang (2,5 s), überall: App beenden
```

**Hauptmenü:** Tabelle der letzten Messungen (`Uhrzeit | Spalte | Dauer`).
**UP/DOWN** wählen eine Messung aus und blättern durch die ganze Historie (Titel zeigt `3 / 17`). Mit Auswahl: **START** → „Wirklich?“ → **START** nochmal löscht die Messung (auf der Uhr und, sobald synchronisiert, im Sheet). **BACK** hebt die Auswahl auf. Unten steht dann `OK: Loeschen` bzw. `OK: Wirklich?`.
Ein **Doppelklick auf START** (zweiter Druck innerhalb von 0,35 s) überspringt „Messen“ und öffnet direkt die Stoppuhr mit dem Programm der neuesten Messung, ab Abschnitt 0. Der Hinweis unten zeigt das Kürzel, z. B. `2x OK: ET`. Weil das Menü kurz auf einen zweiten Klick wartet, öffnet ein einfacher Klick „Messen“ um 0,35 s verzögert. In der Stoppuhr gibt es keine Verzögerung.

**Ziffern per Buchstabe:** Überall, wo eine Ziffer erwartet wird (3. Zeichen bei „Messen“, Unterkategorien bei „Neu“), darf statt der langen Morse-Ziffer einer der ersten 10 Buchstaben gemorst werden: `A`=0, `B`=1, `C`=2, `D`=3, `E`=4, `F`=5, `G`=6, `H`=7, `I`=8, `J`=9. Beispiel: `ETB` = `ET1`. Echte Morse-Ziffern funktionieren weiterhin. Die Zuordnung steht in `Config.LETTER_DIGITS`.

**Programme (START halten im Hauptmenü):** UP/DOWN wählen, START öffnet, BACK zurück. `+ NEU` legt ein Programm an, ein vorhandenes Programm wird umbenannt.

**Umbenennen:** Der alte Name ist vorbelegt. DOWN halten löscht Zeichen einzeln, **START halten leert das Feld**. START kurz speichert, BACK bricht ab. Der neue Name gilt sofort in der ganzen Historie auf der Uhr, in noch nicht gesendeten Messungen und – per Auftrag an das Script – auch in allen bereits im Sheet stehenden Zeilen mit diesem Kürzel. Das Kürzel selbst bleibt gleich.

**Neues Programm (Programme → `+ NEU`):**

1. **Name** morsen, z. B. `MONTAGE` → START
2. **Kürzel**: genau 2 Buchstaben, z. B. `MO`. Bereits vergebene Kürzel werden abgelehnt. → START
3. **Unterkategorien**: eine Ziffer `0`–`9`, z. B. `3` = Abschnitte `0..3`. Leer lassen = `0`. → START → Programm gespeichert

**Messen (START im Hauptmenü):**

- `MO` morsen → Start bei Abschnitt 0
- `MO2` morsen → Start bei Abschnitt 2 (nur erlaubt, wenn 2 ≤ maxStep)
- Unten werden die vorhandenen Kürzel angezeigt (`MO AB …`), solange noch nichts eingegeben ist.
- START startet die Stoppuhr, BACK geht zurück.

**Stoppuhr:**

| Aktion | Wirkung |
|---|---|
| START | `BEREIT`/`PAUSE` → `LAEUFT`, bzw. `LAEUFT` → `PAUSE` |
| START halten | Messung speichern, Uhr auf 0, weiter zum nächsten Abschnitt |
| BACK (LAP) | wie START halten; steht die Uhr auf 0: zurück zu „Messen“ |
| START sehr lang | Zurück ins Hauptmenü, die ungespeicherte Zeit wird verworfen |

**Abschnitts-Zyklus:** Nach dem letzten Abschnitt (`maxStep`) geht es zurück zum Start-Abschnitt.
Beispiel: Programm `MO` mit maxStep 3, gestartet mit `MO1` → `MO1 → MO2 → MO3 → MO1 → …`

---

## 6. Morse-Tabelle

| | | | | | |
|---|---|---|---|---|---|
| A `.-` | B `-...` | C `-.-.` | D `-..` | E `.` | F `..-.` |
| G `--.` | H `....` | I `..` | J `.---` | K `-.-` | L `.-..` |
| M `--` | N `-.` | O `---` | P `.--.` | Q `--.-` | R `.-.` |
| S `...` | T `-` | U `..-` | V `...-` | W `.--` | X `-..-` |
| Y `-.--` | Z `--..` | | | | |
| 0 `-----` | 1 `.----` | 2 `..---` | 3 `...--` | 4 `....-` | |
| 5 `.....` | 6 `-....` | 7 `--...` | 8 `---..` | 9 `----.` | |

**Tipp zum Testen:** Kürzel aus „einfachen“ Buchstaben gehen schnell, z. B. `ET` (`.` + `-`), `TE`, `AN` (`.-` + `-.`).

---

## 7. Test-Checkliste

Diese Schritte nacheinander im Simulator durchspielen:

**A. Start & leerer Zustand**
- [ ] App startet ohne Fehler, Hauptmenü zeigt „Noch keine Messungen“.
- [ ] BACK kurz im Hauptmenü beendet die App **nicht**; UP halten öffnet kein Systemmenü.

**B. Programm anlegen**
- [ ] F ca. 0,8 s halten → „PROGRAMME“ → `+ NEU` mit START → Screen „NEU 1/3“.
- [ ] Name `TEST` morsen: `-` · `.` · `...` · `-`, jeweils mit ~1 s Pause dazwischen. Text erscheint.
- [ ] DOWN ≥ 0,8 s halten → letztes Zeichen wird gelöscht. START bestätigt ein Zeichen sofort.
- [ ] START bei leerem Namen → rote Meldung „Name fehlt“.
- [ ] START → „2/3 KUERZEL“, Kürzel `ET` (`.` dann `-`) → START. BACK geht einen Schritt zurück.
- [ ] Ziffer `3` (`...--`) → Anzeige „0..3“ → START → zurück im Hauptmenü.
- [ ] Ein zweites Programm mit Kürzel `ET` anlegen → „ET vergeben“.
- [ ] Ein weiteres Programm `TE` ohne Ziffer (leer bestätigen) anlegen → maxStep 0.

**C. Ungültige Eingaben**
- [ ] Im Screen „Messen“ `......` (6 Punkte) tippen → Folge wird verworfen.
- [ ] `XX` eingeben (nicht angelegt) → „XX unbekannt“, START startet nicht.
- [ ] `ET5` eingeben → „5 > 3“.
- [ ] Ziffer an Position 1 → „Erst 2 Buchst.“.
- [ ] `ETK` → „Nur 0-9 / A-J“.

**D. Messen**
- [ ] `ET1` → START → Stoppuhr zeigt `ET1`, Status `BEREIT`.
- [ ] START → `LAEUFT`, Zeit läuft in Zehntelsekunden.
- [ ] START → `PAUSE`, Zeit steht. START → läuft weiter ab dem gleichen Wert.
- [ ] BACK bei `BEREIT` (0:00) → zurück zu „Messen“.
- [ ] START halten (oder BACK) → gespeichert, Zeiger zurück auf 60, Fenster `00:00.0`, Label wechselt zu `ET2`, Statuszeile zeigt „OK ET1 00:0x.x“.
- [ ] Sekundenzeiger läuft flüssig, der kleine 30-Minuten-Zeiger rückt pro Minute weiter.
- [ ] Wiederholen: `ET2 → ET3 → ET1` (Zyklus zurück zum Start-Abschnitt).
- [ ] START halten bei `BEREIT` (0 s) → nichts gespeichert.
- [ ] Mit `TE` messen → Label bleibt `TE` (keine Abschnittsnummer).
- [ ] `ETB` (`.` `-` `-...`) → Anzeige `ET1`, wie `ET1`.
- [ ] Hauptmenü: Hinweis `2x OK: <Kürzel der letzten Messung>`. START doppelt → Stoppuhr direkt mit diesem Programm, Abschnitt 0.
- [ ] Ohne Messungen: START doppelt → Fehler-Vibration, bleibt im Hauptmenü.

**E2. Löschen & Umbenennen**
- [ ] Hauptmenü: DOWN → erste Zeile markiert, Titel `1 / N`. Weiter mit DOWN/UP blättern, auch über 5 Zeilen hinaus.
- [ ] START → Zeile rot, „OK: Wirklich?“. START → Messung weg. BACK hebt die Auswahl auf.
- [ ] Nach Sync: Zeile ist auch im Sheet gelöscht (`Offen` geht zurück auf `Sync OK`).
- [ ] Programme → `ET` → START halten (leeren) → `TEST2` morsen → START → Liste zeigt `ET TEST2`, Stoppuhr zeigt den neuen Namen.
- [ ] Im Sheet steht in allen `ET`-Zeilen `program_name = TEST2`.
- [ ] Beim Tippen zeigt das Feld die Buchstaben-Vorschau (z. B. `.-` → `A`), START übernimmt sofort.

**E. Rücksprung & Persistenz**
- [ ] In jedem Screen START ≥ 1,2 s halten → Rücksprung ins Hauptmenü **ohne** Loslassen.
- [ ] Hauptmenü zeigt die Messungen, die neueste oben.
- [ ] App neu laden (`monkeydo …`) → Programme und Messungen sind noch da.
- [ ] In jedem Screen BACK ≥ 2,5 s halten → App wird beendet (ohne Loslassen).

---

## 8. Auf die echte Uhr laden

1. Bauen wie in Abschnitt 3.
2. Uhr per USB anschließen. Die Forerunner 265 nutzt MTP, auf macOS brauchst du dafür z. B. **OpenMTP** oder **Android File Transfer**.
3. `bin/app.prg` nach `GARMIN/APPS/` auf der Uhr kopieren.
4. Uhr trennen. Die App erscheint in der App-Liste als **WorkTimer**.

Auf der Uhr prüfen: Vibration bei 0,4 s und 1,2 s, Punkt/Strich-Ticks und die Lesbarkeit auf dem AMOLED-Display.

---

## 9. Anpassen

Alle Einstellungen liegen in `source/Config.mc`:

```monkeyc
const F_KEY = WatchUi.KEY_ENTER;             // START: OK + Halte-Funktionen
const BACK_KEY = WatchUi.KEY_ESC;            // BACK: Zurueck, sehr lang = Beenden
const MORSE_DOT_KEY = WatchUi.KEY_UP;        // Punkt
const MORSE_DASH_KEY = WatchUi.KEY_DOWN;     // Strich / halten = Backspace

const F_MEDIUM_MS = 400;
const F_LONG_MS = 1200;
const BACK_QUIT_MS = 2500;
const MORSE_BACKSPACE_MS = 800;
const MORSE_CHAR_GAP_MS = 1000;
const CONFIRM_GUARD_MS = 1200;
const MAX_MEASUREMENTS = 200;
const MAX_NAME_LEN = 12;
```

Wenn das Morsen zu hektisch ist, `MORSE_CHAR_GAP_MS` erhöhen (z. B. 1300) – mit START kannst du jederzeit sofort bestätigen.

---

## 10. Datenformat & Export

Gespeichert wird auf der Uhr in `Application.Storage` (Schema v2):

| Key | Inhalt |
|---|---|
| `wt_schema` | `2` |
| `wt_programs` | `[[name, code, maxStep], …]` |
| `wt_meas` | `[[timestamp, programCode, stepIndex, durationMs, id], …]`: Anzeige-Historie, max. **200** |
| `wt_queue` | `[[id, timestamp, programCode, programName, stepIndex, durationMs], …]`: noch nicht synchronisiert, max. 1000 |
| `wt_ops` | `[["del", id, ""] \| ["ren", code, name], …]`: offene Änderungen fürs Sheet (Löschen/Umbenennen), max. 200 |
| `wt_seq` | Zähler für eindeutige IDs |

`timestamp` ist Unix-Epoch in Sekunden, `durationMs` die Dauer in Millisekunden.
Die dauerhafte, vollständige Ablage ist das Google Sheet (Abschnitt 11).

---

## 11. Sync zu Google Sheets

**So funktioniert es:**
- Jede gespeicherte Messung bekommt eine eindeutige ID (`<timestamp>_<zähler>`) und landet zusätzlich in einer **Offline-Queue** auf der Uhr.
- Ist das Handy verbunden, schickt die App die Queue in Batches zu je 10 Einträgen per HTTPS-**GET** an die Apps-Script-URL (`Secrets.SYNC_URL`), kompakt als Parameter `d=id,ts,code,name,step,dur;…`. Der Token steht im Parameter `token`, weil Apps Script keine Header lesen kann. GET statt POST, weil Apps Script mit einer Weiterleitung (302) antwortet und ein weitergeleiteter POST im Simulator auf einer HTML-Fehlerseite landet (Fehlercode `-400`).
- Das Script prüft den Token, überspringt bereits vorhandene IDs und hängt neue Zeilen an das Blatt `Messungen` an.
- Apps Script antwortet immer mit HTTP 200. Die Uhr löscht Einträge deshalb nur, wenn die Antwort `{"status":"ok"}` enthält. Bei falschem Token oder einem Scriptfehler bleiben sie in der Queue.

**Ein Sync wird versucht:**
- beim Start der App,
- beim Öffnen des Hauptmenüs,
- nach jeder gespeicherten Messung.

Das Hauptmenü zeigt `Sync OK` oder `Offen N` (N = neue Messungen + offene Lösch-/Umbenennungs-Aufträge).

**Löschen & Umbenennen:** Ist die Queue leer, schickt die Uhr offene Aufträge: `?op=del&ids=a;b` bzw. `?op=ren&code=XY&name=NEU`. Das Script antwortet `{"status":"ok","op":"del","changed":N}`. Die Uhr entfernt Aufträge nur, wenn `op` zurückkommt. Ein noch nicht aktualisiertes Script antwortet ohne `op` – dann bleibt `Offen N` stehen, bis du das Script neu bereitstellst (**Bereitstellungen verwalten → Bearbeiten → Neue Version**). Eine Messung, die noch gar nicht gesendet war, wird nur lokal gelöscht.

**Einrichten:** siehe [Schnellstart, Etappe B](#etappe-b--google-sheet-als-sync-ziel-einrichten).

**Spalten im Blatt `Messungen`** (Tidy Data, eine Zeile pro Messung):

`id, timestamp_iso, timestamp_unix, program_code, program_name, step_index, duration_ms`

**Daten in R / MATLAB laden**
- **CSV-Download:** Im Sheet **Datei → Herunterladen → CSV**.
  ```r
  d <- read.csv("WorkTimer - Messungen.csv")
  d$timestamp <- as.POSIXct(d$timestamp_iso, tz = "UTC", format = "%Y-%m-%dT%H:%M:%SZ")
  ```
  ```matlab
  T = readtable("WorkTimer - Messungen.csv");
  T.timestamp = datetime(T.timestamp_unix, "ConvertFrom", "posixtime", "TimeZone", "UTC");
  ```
- **Direkt in R ohne Download** mit dem Paket `googlesheets4` (meldet sich mit deinem Google-Konto an, das Sheet bleibt privat):
  ```r
  library(googlesheets4)
  d <- read_sheet("<Sheet-URL>", sheet = "Messungen")
  ```

**Sicherheit**
- Die Web-App ist für „Jeder“ erreichbar, akzeptiert aber nur Requests mit dem richtigen Token.
- Der Token steckt im kompilierten `.prg` und lässt sich daraus auslesen. Für den Eigenbedarf reicht das.
- Neuen Token erzeugen: `setup` erneut ausführen, dann den neuen Wert in `Config.mc` eintragen und neu bauen.

---

## 12. Fehlerbehebung

| Problem | Lösung |
|---|---|
| `Invalid device id 'forerunner265'` | Geräte-ID `fr265` verwenden |
| `monkeyc: command not found` | SDK-`bin` in den `PATH` aufnehmen (Abschnitt 1) |
| `monkeydo` hängt / „Unable to connect“ | Simulator zuerst starten (`connectiq`) |
| Simulator erkennt Halten nicht | Maustaste auf dem Uhrenbild gedrückt halten statt Tastatur |
| Alte Testdaten stören | Storage im Simulator löschen (Abschnitt 4.5) |
| Typfehler beim Build | API-Signatur nachsehen: `grep "function <name>" "<SDK>/bin/api.mir"` |
| App lässt sich nicht verlassen | BACK ≥ 2,5 s halten |
| `Offen N` sinkt nach Löschen/Umbenennen nicht | Script neu bereitstellen (neue Version von `google-sheets/Code.gs`) |
| Bleibt bei `Offen N` | Handy verbunden? `SYNC_URL` endet auf `/exec`? Web-App-Zugriff auf **Jeder**? Stimmt `SYNC_TOKEN` mit dem `setup`-Token überein? |
| `curl` liefert `"error":"unauthorized"` | Token falsch, oder `setup` wurde nach dem Kopieren erneut ausgeführt (neuer Token) |
| `SYNC code=-400` im `monkeydo`-Terminal | Antwort war kein JSON: Script nicht mit **neuer Version** bereitgestellt (alter Stand kennt den GET-Sync nicht) oder falsche URL |
| `curl -L -X POST` liefert HTML „Seite nicht gefunden“ | `-X POST` erzwingt POST auch nach der Weiterleitung. `-X POST` weglassen (nur `-d`) oder den GET-Test aus Etappe B nutzen |
| Script-Änderung wirkt nicht | Bereitstellung mit **neuer Version** aktualisieren (siehe Etappe B, Hinweis) |
