import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;

//! Gefuehrte Programmerstellung: 1) Name  2) Kuerzel  3) maxStep.
//! Mit `rename` != null nur Schritt 1 (Name aendern, vorbelegt).
class CreateProgramView extends WatchUi.View {

    const STEP_NAME = 0;
    const STEP_CODE = 1;
    const STEP_MAX = 2;

    private var _step as Number = 0;
    private var _name as String = "";
    private var _code as String = "";
    private var _digit as String = "";
    private var _rename as Boolean = false;
    //! Vorschau des gerade getippten (noch offenen) Morsezeichens, "" = keins
    private var _pending as String = "";

    // Vorberechnete Anzeige-Strings
    private var _title as String = "";
    private var _field as String = "_";

    private var _info as String = "";
    private var _infoIsError as Boolean = false;
    private var _morse as Array<Char> = [] as Array<Char>;

    // Layout
    private var _cx as Number = 0;
    private var _yTitle as Number = 0;
    private var _yField as Number = 0;
    private var _yMorse as Number = 0;
    private var _yInfo as Number = 0;
    private var _fieldMaxW as Number = 0;


    function initialize(rename as Program or Null) {
        View.initialize();
        if (rename != null) {
            _rename = true;
            _name = rename.name;
            _code = rename.code;
        }
        refresh();
    }

    function isRename() as Boolean {
        return _rename;
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        _cx = dc.getWidth() / 2;
        _yTitle = h * 15 / 100;
        _yField = h * 37 / 100;
        _yMorse = h * 52 / 100;
        _yInfo = h * 66 / 100;
        // Feldbreite: Sehne auf Hoehe des Feldes abzgl. START-Symbol rechts
        _fieldMaxW = dc.getWidth() * 67 / 100;
        KeyHints.layout(dc);
    }

    //! BACK: einen Schritt zurueck. false = schon am Anfang (Screen verlassen).
    function stepBack() as Boolean {
        if (_rename || _step == STEP_NAME) {
            return false;
        }
        _step -= 1;
        _infoIsError = false;
        refresh();
        return true;
    }

    // ------------------------------------------------------------ Eingabe-Logik

    function setMorse(buf as String) as Void {
        _morse = buf.toCharArray();
        if (buf.length() == 0) {
            _pending = "";
        } else {
            var c = MorseDecoder.decode(buf);
            _pending = (c != null) ? c : "?";
        }
        refresh();
    }

    function hasPending() as Boolean {
        return _pending.length() > 0;
    }

    //! F halten: aktuelles Feld komplett leeren.
    function clearField() as Void {
        if (_step == STEP_NAME) {
            _name = "";
        } else if (_step == STEP_CODE) {
            _code = "";
        } else {
            _digit = "";
        }
        _infoIsError = false;
        refresh();
    }

    //! Haengt ein dekodiertes Zeichen an das aktuelle Feld an. false = abgelehnt.
    function appendChar(c as String) as Boolean {
        var ok = false;
        if (_step == STEP_NAME) {
            if (_name.length() < Config.MAX_NAME_LEN) {
                _name += c;
                ok = true;
            } else {
                setError("Max. " + Config.MAX_NAME_LEN);
            }
        } else if (_step == STEP_CODE) {
            if (!MorseDecoder.isLetter(c)) {
                setError("Nur A-Z");
            } else if (_code.length() >= 2) {
                setError("Nur 2 Zeichen");
            } else {
                _code += c;
                ok = true;
            }
        } else {
            var d = MorseDecoder.toDigit(c);
            if (d == null) {
                setError("Nur 0-9 / A-J");
            } else {
                c = d;       // Anzeige "-> 3" statt "-> D"
                _digit = d;  // einzelne Ziffer, ersetzt vorherige
                ok = true;
            }
        }
        if (ok) {
            _infoIsError = false;
        }
        refresh();
        return ok;
    }

    function backspace() as Void {
        if (_step == STEP_NAME && _name.length() > 0) {
            _name = _name.substring(0, _name.length() - 1) as String;
        } else if (_step == STEP_CODE && _code.length() > 0) {
            _code = _code.substring(0, _code.length() - 1) as String;
        } else if (_step == STEP_MAX) {
            _digit = "";
        }
        _infoIsError = false;
        refresh();
    }

    function signalInvalid() as Void {
        setError("Ungueltig");
        refresh();
    }

    //! F kurz. Liefert true, wenn das Programm gespeichert wurde.
    function confirm() as Boolean {
        if (_step == STEP_NAME) {
            if (_name.length() < 1) {
                setError("Name fehlt");
            } else if (_rename) {
                if (StorageManager.renameProgram(_code, _name)) {
                    return true;
                }
                setError("Speicherfehler");
            } else {
                _step = STEP_CODE;
                _infoIsError = false;
            }
        } else if (_step == STEP_CODE) {
            if (_code.length() != 2) {
                setError("2 Buchstaben");
            } else if (_code.equals(Config.TRAINER_CODE)) {
                setError(_code + " reserviert");
            } else if (StorageManager.findProgram(_code) != null) {
                setError(_code + " vergeben");
            } else {
                _step = STEP_MAX;
                _infoIsError = false;
            }
        } else {
            var max = (_digit.length() == 0) ? 0 : (_digit.toNumber() as Number);
            if (StorageManager.addProgram(new Program(_name, _code, max))) {
                return true;
            }
            setError("Speicherfehler");
        }
        refresh();
        return false;
    }

    private function setError(msg as String) as Void {
        _info = msg;
        _infoIsError = true;
    }

    //! Baut alle Anzeige-Strings neu auf (nur bei Aenderungen, nie in onUpdate).
    private function refresh() as Void {
        var cursor = (_pending.length() > 0) ? _pending : "_";
        if (_step == STEP_NAME) {
            _title = _rename ? "NAME " + _code : "1/3 NAME";
            _field = _name + cursor;
            if (!_infoIsError) {
                _info = "";
            }
        } else if (_step == STEP_CODE) {
            _title = "2/3 KUERZEL";
            _field = _code + (_code.length() < 2 ? cursor : "");
            if (!_infoIsError) {
                _info = _name;
            }
        } else {
            _title = "3/3 ABSCHNITTE";
            _field = (_pending.length() > 0) ? _pending : ((_digit.length() == 0) ? "_" : _digit);
            if (!_infoIsError) {
                if (_digit.length() == 0 || _digit.equals("0")) {
                    _info = "nur 0";
                } else {
                    _info = "0.." + _digit;
                }
            }
        }
    }

    // ------------------------------------------------------------ Zeichnen

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        Theme.drawBezel(dc);
        KeyHints.drawMorse(dc);
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTitle, Graphics.FONT_XTINY, _title, cc);

        // Offenes Morsezeichen: Feld in Morsefarbe (Vorschau, noch nicht uebernommen)
        dc.setColor(_pending.length() > 0 ? Theme.MORSE : Theme.CREAM, Graphics.COLOR_TRANSPARENT);
        // Groesste Schrift, in die das Feld passt (Messen allokiert nichts)
        var fieldFont = Graphics.FONT_MEDIUM;
        if (dc.getTextWidthInPixels(_field, fieldFont) > _fieldMaxW) {
            fieldFont = Graphics.FONT_TINY;
        }
        if (dc.getTextWidthInPixels(_field, fieldFont) > _fieldMaxW) {
            fieldFont = Graphics.FONT_XTINY;
        }
        dc.drawText(_cx, _yField, fieldFont, _field, cc);

        dc.setColor(Theme.MORSE, Graphics.COLOR_TRANSPARENT);
        MorseDecoder.drawSequence(dc, _morse, _cx, _yMorse);

        dc.setColor(_infoIsError ? Theme.ERROR_RED : Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yInfo, Graphics.FONT_XTINY, _info, cc);
    }
}

class CreateProgramDelegate extends ButtonController {

    private var _view as CreateProgramView;

    function initialize(view as CreateProgramView) {
        ButtonController.initialize();
        _view = view;
    }

    //! BACK: einen Schritt zurueck, im ersten Schritt zur Programmliste.
    function onBack() as Void {
        if (_view.stepBack()) {
            WatchUi.requestUpdate();
            return;
        }
        leave();
        Nav.goPrograms();
    }

    //! START kurz: Weiter bzw. Speichern (START halten = Feld leeren).
    function onFShort() as Void {
        if (_view.confirm()) {
            Haptics.success();
            var rename = _view.isRename();
            leave();
            if (rename) {
                SyncManager.trySync();
                Nav.goPrograms();
            } else {
                Nav.goHome();
            }
            return;
        }
        WatchUi.requestUpdate();
    }

    function onFMedium() as Void {
        _view.clearField();
        WatchUi.requestUpdate();
    }

    function onMorseChar(c as String) as Void {
        if (!_view.appendChar(c)) {
            Haptics.error();
        }
        WatchUi.requestUpdate();
    }

    function onMorseBackspace() as Void {
        _view.backspace();
        WatchUi.requestUpdate();
    }

    function onMorseInvalid() as Void {
        _view.signalInvalid();
        WatchUi.requestUpdate();
    }

    function onMorseBufferChanged(buf as String) as Void {
        _view.setMorse(buf);
        WatchUi.requestUpdate();
    }
}
