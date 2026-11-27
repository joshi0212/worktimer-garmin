import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Graphics;

//! Zentrale Konfiguration: Tastenbelegung, Zeitschwellen und Limits.
module Config {
    // ---- Tastenbelegung (hier in einer Zeile umbelegbar) -------------------
    //! Funktionsknopf = OK (START/STOP, oben rechts): kurz / doppelt / halten / lang.
    //! Mit offenem Morsezeichen bestaetigt ein Druck nur das Zeichen.
    const F_KEY = WatchUi.KEY_ENTER;
    //! Zurueck (BACK/LAP, unten rechts); sehr lang halten = App beenden.
    const BACK_KEY = WatchUi.KEY_ESC;
    //! Morse: Punkt (UP, Mitte links) und Strich (DOWN, unten links).
    //! Die LIGHT-Taste (oben links) wird vom System nicht an Apps weitergereicht.
    const MORSE_DOT_KEY = WatchUi.KEY_UP;
    const MORSE_DASH_KEY = WatchUi.KEY_DOWN;

    // ---- F-Knopf Schwellen (ms) --------------------------------------------
    const F_MEDIUM_MS = 400;     // ab hier: "kurz gedrueckt halten"
    const F_LONG_MS = 1200;      // ab hier: sofort zurueck ins Hauptmenue
    const BACK_QUIT_MS = 2500;   // BACK so lange halten = App beenden (aus jedem Screen)

    // ---- Morse Schwellen (ms) ----------------------------------------------
    const MORSE_BACKSPACE_MS = 800;   // Strich-Taste so lange halten = Backspace
    const MORSE_CHAR_GAP_MS = 1000;   // Pause ohne Druck -> Zeichen abschliessen
    //! F kurz (OK) wirkt erst, wenn seit dem automatischen Zeichenabschluss so viel
    //! Zeit vergangen ist (ein "zu spaetes" Bestaetigen schaltet sonst gleich weiter).
    const CONFIRM_GUARD_MS = 1200;
    //! Kurzschrift fuer Ziffern: an Ziffer-Positionen steht der n-te Buchstabe fuer n
    //! (A=0, B=1, ... J=9). Echte Morse-Ziffern funktionieren weiterhin.
    const LETTER_DIGITS = "ABCDEFGHIJ";

    // ---- F-Doppelklick (nur im Hauptmenue) ----------------------------------
    //! Max. Abstand zwischen Loslassen und erneutem Druecken fuer einen Doppelklick
    const F_DOUBLE_MS = 350;

    // ---- Timer / UI --------------------------------------------------------
    const INPUT_TICK_MS = 50;          // Abtastung waehrend Tasten gehalten werden
    const STOPWATCH_REFRESH_MS = 100;  // UI-Refresh der laufenden Stoppuhr

    // ---- Morse-Trainer ------------------------------------------------------
    //! Kuerzel in MESSEN, das den Morse-Trainer oeffnet (fuer Programme reserviert)
    const TRAINER_CODE = "AA";
    //! Zeichenvorrat in Lernreihenfolge (kurze Codes zuerst); Stufe k nutzt die ersten
    //! TRAINER_SET[k] Zeichen und Woerter der Laenge TRAINER_LEN[k] ("AA" = Stufe 0, "AA9" = 9).
    const TRAINER_CHARS = "ETIANMSURWDKGOHVFLBXCPYZQJ0123456789";
    const TRAINER_SET = [4, 6, 9, 12, 15, 18, 21, 26, 31, 36] as Array<Number>;
    const TRAINER_LEN = [1, 2, 2, 3, 3, 4, 4, 5, 5, 6] as Array<Number>;

    // ---- Daten -------------------------------------------------------------
    const MAX_MEASUREMENTS = 200;  // Ringpuffer-Groesse der Historie
    const MAX_NAME_LEN = 12;       // max. Laenge Programmname
    const HOME_ROWS = 5;           // Zeilen in der Tabelle auf dem Hauptmenue
    const LIST_ROWS = 5;           // sichtbare Zeilen in der Programmliste

    // ---- Sync (Offline-First-Queue) ------------------------------------------
    // SYNC_URL / SYNC_TOKEN stehen in source/Secrets.mc (nicht im Repo, Vorlage: Secrets.mc.example)
    //! Eintraege pro Request (haelt die GET-URL kurz genug, ca. 60 Zeichen pro Eintrag)
    const SYNC_BATCH_SIZE = 10;
    //! Obergrenze der Offline-Queue (Schutz vor vollem Speicher; aelteste fallen raus)
    const MAX_QUEUE = 1000;
    //! Obergrenze offener Server-Aenderungen (Loeschen/Umbenennen)
    const MAX_OPS = 200;
}

//! Farbpalette im Stil einer altmodischen mechanischen Stoppuhr.
module Theme {
    const BG = 0x000000;          // Hintergrund ausserhalb des Zifferblatts (AMOLED)
    const IVORY = 0xF2EAD3;       // Zifferblatt
    const CREAM = 0xE8DFC6;       // Text auf dunklem Grund
    const BRASS = 0xC09A5B;       // Luenette, Titel
    const BRASS_DARK = 0x7A5C2E;  // Luenetten-Schatten, Hinweise
    const INK = 0x2A241C;         // Teilstriche / Ziffern auf dem Zifferblatt
    const INK_SOFT = 0x6E6353;    // Nebentexte auf dem Zifferblatt
    const HAND_RED = 0xB0201A;    // Sekundenzeiger
    const OK_GREEN = 0x2F6B34;    // Status LAEUFT (auf Elfenbein)
    const PAUSE_AMBER = 0xA8700F; // Status PAUSE (auf Elfenbein)
    const ERROR_RED = 0xD0453A;   // Fehlermeldungen (auf dunklem Grund)
    const GOOD_GREEN = 0x8DBF6A;  // Positivmeldungen (auf dunklem Grund)
    const MORSE = 0xD9B97A;       // Live-Morsezeichen

    //! Kuerzt `text` von hinten, bis es in `maxW` Pixel passt (nur ausserhalb von onUpdate aufrufen).
    function fit(dc as Graphics.Dc, text as String, font as Graphics.FontDefinition, maxW as Number) as String {
        var t = text;
        while (t.length() > 1 && dc.getTextWidthInPixels(t, font) > maxW) {
            t = t.substring(0, t.length() - 1) as String;
        }
        return t;
    }

    //! Schmale Messing-Luenette am Displayrand (fuer die Menue-Screens).
    function drawBezel(dc as Graphics.Dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = cx < cy ? cx : cy;
        dc.setPenWidth(6);
        dc.setColor(BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r - 3);
        dc.setPenWidth(2);
        dc.setColor(BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, r - 8);
        dc.setPenWidth(1);
    }
}
