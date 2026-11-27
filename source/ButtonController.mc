import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.System;
import Toybox.Timer;
import Toybox.Attention;

//! Vibrationsmuster.
module Haptics {
    function play(profile as Array<Attention.VibeProfile>) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate(profile);
        }
    }

    function tick(ms as Number) as Void {
        play([new Attention.VibeProfile(100, ms)] as Array<Attention.VibeProfile>);
    }

    function doubleTick(ms as Number) as Void {
        play([
            new Attention.VibeProfile(100, ms),
            new Attention.VibeProfile(0, ms),
            new Attention.VibeProfile(100, ms)
        ] as Array<Attention.VibeProfile>);
    }

    function morseDot() as Void { tick(25); }
    function morseDash() as Void { tick(70); }
    function morseBackspace() as Void { doubleTick(60); }
    function holdMedium() as Void { tick(60); }
    function holdLong() as Void { doubleTick(140); }
    function success() as Void { tick(250); }

    function error() as Void {
        play([
            new Attention.VibeProfile(100, 40),
            new Attention.VibeProfile(0, 40),
            new Attention.VibeProfile(100, 40),
            new Attention.VibeProfile(0, 40),
            new Attention.VibeProfile(100, 40)
        ] as Array<Attention.VibeProfile>);
    }
}

//! Zentrale Tastenauswertung (siehe Config):
//!   F = START   kurz = OK / Weiter / Start, doppelt, halten (mittel), lang (Hauptmenue).
//!               Mit offenem Morsezeichen bestaetigt ein Druck nur dieses Zeichen.
//!   BACK        kurz = onBack() (offenes Morsezeichen wird zuerst verworfen),
//!               sehr lang (Config.BACK_QUIT_MS) = App beenden
//!   UP          Morse-Punkt   (oder onUp(), wenn wantsMorse() false)
//!   DOWN        Morse-Strich, halten = Backspace (oder onDown())
//!
//! Misst Haltedauern ueber onKeyPressed/onKeyReleased + System.getTimer(),
//! gibt haptisches Feedback und blockiert die Standardaktionen der Tasten.
//! Screens erben hiervon und ueberschreiben die on*-Callbacks.
class ButtonController extends WatchUi.InputDelegate {

    private var _timer as Timer.Timer;
    private var _timerRunning as Boolean = false;
    private var _active as Boolean = true;

    // F-Knopf (START)
    private var _fDown as Boolean = false;
    private var _fDownAt as Number = 0;
    private var _fStage as Number = 0;  // 0 = kurz, 1 = mittel erreicht, 2 = lang ausgeloest
    private var _fConsumed as Boolean = false;  // Druck hat nur ein Morsezeichen bestaetigt
    // Doppelklick: erster kurzer Klick wartet F_DOUBLE_MS auf einen zweiten
    private var _fPending as Boolean = false;
    private var _fReleasedAt as Number = 0;

    // BACK
    private var _bDown as Boolean = false;
    private var _bDownAt as Number = 0;

    // Morse: UP = Punkt (beim Druecken), DOWN = Strich (beim Loslassen) / halten = Backspace
    private var _mDown as Boolean = false;  // DOWN gehalten
    private var _mDownAt as Number = 0;
    private var _mBackspaceSignaled as Boolean = false;
    private var _morseBuf as String = "";
    private var _lastMorseInput as Number = 0;
    private var _lastAutoCommit as Number = 0;

    function initialize() {
        InputDelegate.initialize();
        _timer = new Timer.Timer();
        _lastAutoCommit = System.getTimer() - Config.CONFIRM_GUARD_MS;
    }

    // ------------------------------------------------------------ Callbacks (ueberschreiben)

    //! START kurz: OK / Weiter / Start.
    function onFShort() as Void {}
    //! Zwei kurze Klicks innerhalb Config.F_DOUBLE_MS. Nur aktiv, wenn
    //! wantsFDouble() true liefert; dann kommt onFShort() um F_DOUBLE_MS verzoegert.
    function onFDouble() as Void {}
    function wantsFDouble() as Boolean {
        return false;
    }
    function onFMedium() as Void {}
    //! Standard: zurueck ins Hauptmenue.
    function onFLong() as Void {
        leave();
        Nav.goHome();
    }
    //! BACK kurz.
    function onBack() as Void {}
    //! false = UP/DOWN sind Navigationstasten (onUp/onDown) statt Morse.
    function wantsMorse() as Boolean {
        return true;
    }
    function onUp() as Void {}
    function onDown() as Void {}
    function onMorseChar(c as String) as Void {}
    function onMorseBackspace() as Void {}
    function onMorseInvalid() as Void {}
    function onMorseBufferChanged(buf as String) as Void {}

    // ------------------------------------------------------------ Hilfen fuer Unterklassen

    function getMorseBuffer() as String {
        return _morseBuf;
    }

    //! Vor jedem Screenwechsel aufrufen: stoppt Timer, ignoriert danach alle Events.
    function leave() as Void {
        _active = false;
        _fDown = false;
        _fPending = false;
        _bDown = false;
        _mDown = false;
        _morseBuf = "";
        stopTimer();
    }

    // ------------------------------------------------------------ Tasten-Events

    function onKeyPressed(keyEvent as WatchUi.KeyEvent) as Boolean {
        var key = keyEvent.getKey();
        if (!isOwnKey(key)) {
            return false;
        }
        if (!_active) {
            return true;
        }
        var now = System.getTimer();

        if (key == Config.F_KEY) {
            if (_fDown) {
                return true;
            }
            _fDown = true;
            _fDownAt = now;
            _fStage = 0;
            _fConsumed = false;
            if (_morseBuf.length() > 0) {
                // Offenes Zeichen bestaetigen; dieser Druck loest sonst nichts aus
                _fConsumed = true;
                commitMorse();
                if (_active) {
                    stopTimerIfIdle();
                }
                return true;
            }
            if (_fPending && (now - _fReleasedAt) > Config.F_DOUBLE_MS) {
                // Zu spaet fuer einen Doppelklick: erster Klick zaehlt einzeln
                _fPending = false;
                onFShort();
                if (!_active) {
                    return true;
                }
            }
            startTimer();
        } else if (key == Config.BACK_KEY) {
            if (!_bDown) {
                _bDown = true;
                _bDownAt = now;
                startTimer();
            }
        } else if (key == Config.MORSE_DOT_KEY) {
            if (!wantsMorse()) {
                onUp();
                return true;
            }
            // Punkt sofort beim Druecken (UP halten loest systemseitig KEY_MENU aus)
            Haptics.morseDot();
            appendMorse(".");
            _lastMorseInput = now;
            startTimer();
        } else if (key == Config.MORSE_DASH_KEY) {
            if (!wantsMorse()) {
                onDown();
                return true;
            }
            if (!_mDown) {
                _mDown = true;
                _mDownAt = now;
                _mBackspaceSignaled = false;
                startTimer();
            }
        }
        return true;
    }

    function onKeyReleased(keyEvent as WatchUi.KeyEvent) as Boolean {
        var key = keyEvent.getKey();
        if (!isOwnKey(key)) {
            return false;
        }
        if (!_active) {
            return true;
        }
        var now = System.getTimer();

        if (key == Config.F_KEY && _fDown) {
            _fDown = false;
            var held = now - _fDownAt;
            if (_fConsumed) {
                // nur Zeichen bestaetigt
            } else if (_fStage < 2) {
                if (held >= Config.F_LONG_MS) {
                    fireFLong();
                } else if (held >= Config.F_MEDIUM_MS) {
                    // Zweiter Druck war lang -> kein Doppelklick, erster Klick verfaellt
                    _fPending = false;
                    onFMedium();
                } else if ((_fDownAt - _lastAutoCommit) < Config.CONFIRM_GUARD_MS) {
                    // Zu kurz nach automatischem Zeichenabschluss -> ignorieren
                } else if (_fPending) {
                    _fPending = false;
                    onFDouble();
                } else if (wantsFDouble()) {
                    _fPending = true;
                    _fReleasedAt = now;
                } else {
                    onFShort();
                }
            }
        } else if (key == Config.BACK_KEY && _bDown) {
            _bDown = false;
            if (_morseBuf.length() > 0) {
                // BACK verwirft zuerst das offene Morsezeichen
                _morseBuf = "";
                Haptics.morseBackspace();
                onMorseBufferChanged(_morseBuf);
            } else {
                _fPending = false;
                onBack();
            }
        } else if (key == Config.MORSE_DASH_KEY && _mDown) {
            _mDown = false;
            if (!_mBackspaceSignaled) {
                // Sonst wurde Backspace bereits im Timer ausgeloest
                Haptics.morseDash();
                appendMorse("-");
            }
            _lastMorseInput = now;
        }

        if (_active) {
            stopTimerIfIdle();
        }
        return true;
    }

    //! Blockiert die Standardaktionen (onBack/onSelect/onMenu/Blaettern/Beenden) aller Tasten.
    function onKey(keyEvent as WatchUi.KeyEvent) as Boolean {
        var key = keyEvent.getKey();
        return isOwnKey(key) || key == WatchUi.KEY_MENU;
    }

    //! Wischgesten (Touch) blockieren, damit nicht versehentlich "Zurueck" ausgeloest wird.
    function onSwipe(swipeEvent as WatchUi.SwipeEvent) as Boolean {
        return true;
    }

    private function isOwnKey(key as Number) as Boolean {
        return key == Config.F_KEY || key == Config.BACK_KEY
                || key == Config.MORSE_DOT_KEY || key == Config.MORSE_DASH_KEY;
    }

    // ------------------------------------------------------------ Timer

    function onTick() as Void {
        if (!_active) {
            stopTimer();
            return;
        }
        var now = System.getTimer();

        if (_fDown) {
            var held = now - _fDownAt;
            if (_fStage == 0 && held >= Config.F_MEDIUM_MS && !_fConsumed) {
                _fStage = 1;
                Haptics.holdMedium();
            }
            if (_fStage == 1 && held >= Config.F_LONG_MS && !_fConsumed) {
                _fStage = 2;
                fireFLong();
                if (!_active) {
                    return;
                }
            }
        }

        if (_bDown && (now - _bDownAt) >= Config.BACK_QUIT_MS) {
            // BACK sehr lang: App beenden
            Haptics.holdLong();
            leave();
            System.exit();
        }

        if (_fPending && !_fDown && (now - _fReleasedAt) >= Config.F_DOUBLE_MS) {
            _fPending = false;
            onFShort();
            if (!_active) {
                return;
            }
        }

        if (_mDown && !_mBackspaceSignaled && (now - _mDownAt) >= Config.MORSE_BACKSPACE_MS) {
            // Backspace sofort beim Erreichen der Schwelle, nicht erst beim Loslassen
            _mBackspaceSignaled = true;
            Haptics.morseBackspace();
            handleBackspace();
            if (!_active) {
                return;
            }
        }

        if (!_mDown && _morseBuf.length() > 0
                && (now - _lastMorseInput) >= Config.MORSE_CHAR_GAP_MS) {
            _lastAutoCommit = now;
            commitMorse();
            if (!_active) {
                return;
            }
        }

        stopTimerIfIdle();
    }

    private function startTimer() as Void {
        if (!_timerRunning) {
            _timer.start(method(:onTick), Config.INPUT_TICK_MS, true);
            _timerRunning = true;
        }
    }

    private function stopTimer() as Void {
        if (_timerRunning) {
            _timer.stop();
            _timerRunning = false;
        }
    }

    private function stopTimerIfIdle() as Void {
        if (!_fDown && !_fPending && !_bDown && !_mDown && _morseBuf.length() == 0) {
            stopTimer();
        }
    }

    // ------------------------------------------------------------ Intern

    private function fireFLong() as Void {
        Haptics.holdLong();
        _fPending = false;
        _morseBuf = "";
        onFLong();
    }

    private function appendMorse(sym as String) as Void {
        if (_morseBuf.length() >= 6) {
            // Laenger als jedes gueltige Zeichen -> verwerfen
            _morseBuf = "";
            onMorseBufferChanged(_morseBuf);
            Haptics.error();
            onMorseInvalid();
        } else {
            _morseBuf += sym;
            onMorseBufferChanged(_morseBuf);
        }
    }

    private function handleBackspace() as Void {
        if (_morseBuf.length() > 0) {
            _morseBuf = "";
            onMorseBufferChanged(_morseBuf);
        } else {
            onMorseBackspace();
        }
    }

    private function commitMorse() as Void {
        if (_morseBuf.length() == 0) {
            return;
        }
        var c = MorseDecoder.decode(_morseBuf);
        _morseBuf = "";
        onMorseBufferChanged(_morseBuf);
        if (!_active) {
            return;
        }
        if (c != null) {
            onMorseChar(c);
        } else {
            Haptics.error();
            onMorseInvalid();
        }
    }
}
