# WorkTimer – Garmin Connect IQ Watch-App (Forerunner 265)

## Build
Geraete-ID im SDK ist **`fr265`** (nicht `forerunner265`).

```sh
monkeyc -d fr265 -f monkey.jungle -o bin/app.prg -y ~/.garmin/developer_key.der -w -l 3
```

Simulator: `connectiq` starten, dann `monkeydo bin/app.prg fr265`.
Jede Aenderung muss mit obigem Befehl ohne Fehler **und ohne Warnungen** bauen.

## SDK
- Aktives SDK (9.3.0): `~/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.3.0-2026-10-20-95888f262`
- API-Doku (HTML): `<SDK>/doc/Toybox/` (z. B. `doc/Toybox/WatchUi/InputDelegate.html`)
- Typisierte API-Signaturen: `<SDK>/bin/api.mir` (grep nach `function <name>`) – bei Unsicherheit hier nachsehen statt zu raten
- Geraeteprofil: `~/Library/Application Support/Garmin/ConnectIQ/Devices/fr265/` (`compiler.json`, `simulator.json`)
- Aktiver SDK-Pfad steht in `~/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg`

## Projektregeln
- Strenges Typing (`-l 3`); immer `import Toybox.X;`, nie `using`.
- Keine Allokationen in `onUpdate()`: Anzeige-Strings bei Zustandsaenderung vorberechnen.
- Tasten, Zeitschwellen und Limits nur in `source/Config.mc` aendern.
- Tasten: START = F-Knopf (`F_KEY`: kurz = OK/Weiter, doppelt, halten, lang = Hauptmenue; bestaetigt ein offenes Morsezeichen), BACK (`BACK_KEY`) = `onBack()` (verwirft zuerst ein offenes Morsezeichen; Stoppuhr: bei 0 zurueck, sonst LAP), BACK >= `BACK_QUIT_MS` = App beenden. Morse UP=Punkt, DOWN=Strich (halten=Backspace); LIGHT ist fuer Apps nicht verfuegbar. Screens ohne Morse: `wantsMorse()` false -> UP/DOWN als `onUp()`/`onDown()`. Eingaben laufen ausschliesslich ueber `ButtonController`
  (onKeyPressed/onKeyReleased + `System.getTimer()`), Screens ueberschreiben dessen `on*`-Callbacks.
- Navigation nur ueber `Nav.*` (switchToView, genau ein View auf dem Stack); vorher `leave()` aufrufen.
- Texte ASCII-only (keine Umlaute) fuer sichere Darstellung in Systemfonts.
- Layout (rundes 416-px-Display, XTINY = 34 px hoch, ca. 13 px/Zeichen): Text muss in die Kreissehne auf seiner Hoehe passen und die Tastensymbole (`KeyHints`) freilassen; ueber 15 % / unter 82 % der Hoehe nur kurze Texte (< 200 px). Keine Hinweiszeilen fuer Tasten, Meldungen kurz halten; lange Namen mit `Theme.fit()` kuerzen.

## Architektur (`source/`)
| Datei | Inhalt |
|---|---|
| `MainApp.mc` | AppBase, `Nav`-Modul |
| `Config.mc` | Tastenbelegung, Schwellen, Limits |
| `ButtonController.mc` | Basis-InputDelegate (F kurz/mittel/lang, optional Doppelklick via `wantsFDouble()`/`onFDouble()`, Morse UP/DOWN/Backspace, Bestaetigen per START oder 700-ms-Pause), `Haptics` |
| `MorseDecoder.mc` | ITU-Tabelle A–Z/0–9, Zeichen-Helfer (`toDigit`: Ziffer oder A=0..J=9), Morse-Grafik |
| `StorageManager.mc` | `Program`, `Measurement`, Persistenz, Offline-Sync-Queue, `Fmt` (Formatierung) |
| `SyncManager.mc` | Offline-First-Sync per `makeWebRequest` an Google Apps Script (Batch, nur quittierte IDs entfernen) |
| `KeyHints.mc` | Tastensymbole am Displayrand (Winkel der fr265-Tasten), Positionen einmalig in `layout()` |
| `MorseTrainerView.mc` | Morse-Trainer: in MESSEN `AA`/`AAk` (k = Stufe 0..9 -> `Config.TRAINER_LEN`/`TRAINER_SET`), Kuerzel `AA` fuer Programme reserviert, speichert nichts |
| `HomeView.mc` / `ProgramListView.mc` / `CreateProgramView.mc` (auch Umbenennen) / `SelectProgramView.mc` / `StopwatchView.mc` | Screens + jeweiliger Delegate |

## Storage-Schema (v2)
- `wt_schema` = 2
- `wt_programs` = `[[name, code, maxStep], ...]`
- `wt_meas` = `[[timestampEpochSec, programCode, stepIndex, durationMs, id], ...]` (aelteste zuerst, max. 200; v1 ohne id wird noch gelesen)
- `wt_queue` = `[[id, timestampEpochSec, programCode, programName, stepIndex, durationMs], ...]` (unsynchronisiert, max. 1000)
- `wt_ops` = `[["del", id, ""] | ["ren", code, name], ...]` (offene Sheet-Aenderungen, max. 200)
- `wt_seq` = Zaehler fuer IDs `"<timestamp>_<seq>"`

## Sync / Backend
- App: `Secrets.SYNC_URL` (Apps-Script-Web-App `/exec`), `Secrets.SYNC_TOKEN` (in `source/Secrets.mc`, gitignored; Vorlage `Secrets.mc.example`), `Config.SYNC_BATCH_SIZE`; Trigger in `MainApp.onStart`, `HomeView.onShow`, nach jedem Speichern.
- Ziel: Google Sheet via `google-sheets/Code.gs` (`doGet` mit `token` + `d=id,ts,code,name,step,dur;...`, Dedup per id, LockService). **GET, nicht POST**: Apps Script leitet per 302 weiter, ein weitergeleiteter POST liefert im Simulator HTML (-400). Token als Parameter (Apps Script kann keine Header lesen).
- Apps Script antwortet immer 200 -> Queue-Eintraege nur bei Body `{"status":"ok"}` entfernen.
- Erst Queue, dann `wt_ops` (`op=del&ids=..` / `op=ren&code=..&name=..`); Ops nur bei `{"status":"ok","op":<typ>}` entfernen.
