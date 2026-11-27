import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;

//! Auswahl des Programms per Morse: "XY" oder "XYk" (k = Start-Abschnitt).
//! Config.TRAINER_CODE ("AA" / "AAk", k = Stufe) oeffnet stattdessen den Morse-Trainer.
class SelectProgramView extends WatchUi.View {

    private var _input as String = "";
    private var _program as Program or Null = null;
    private var _startStep as Number = 0;
    private var _valid as Boolean = false;
    //! Eingabe ist Config.TRAINER_CODE -> Morse-Trainer statt Stoppuhr
    private var _trainer as Boolean = false;

    // Vorberechnete Anzeige-Strings
    private var _codeText as String = "__";
    private var _status as String = "";
    private var _sub as String = "";
    private var _statusIsError as Boolean = false;
    private var _available as String = "";
    private var _morse as Array<Char> = [] as Array<Char>;
    //! Vorschau des offenen Morsezeichens, "" = keins
    private var _pending as String = "";

    // Layout
    private var _cx as Number = 0;
    private var _yTitle as Number = 0;
    private var _yCode as Number = 0;
    private var _yMorse as Number = 0;
    private var _yStatus as Number = 0;
    private var _ySub as Number = 0;
    private var _yAvail as Number = 0;

    function initialize() {
        View.initialize();
        _available = StorageManager.codesSummary(4);
        evaluate();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        _cx = dc.getWidth() / 2;
        _yTitle = h * 15 / 100;
        _yCode = h * 33 / 100;
        _yMorse = h * 49 / 100;
        _yStatus = h * 61 / 100;
        _ySub = h * 70 / 100;
        _yAvail = h * 81 / 100;
        KeyHints.layout(dc);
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
        evaluate();
    }

    function appendChar(c as String) as Boolean {
        var pos = _input.length();
        var ok = false;
        if (pos < 2) {
            ok = MorseDecoder.isLetter(c);
            if (!ok) {
                setError("Erst 2 Buchst.");
            }
        } else if (pos == 2) {
            var d = MorseDecoder.toDigit(c);
            ok = (d != null);
            if (d != null) {
                c = d;
            } else {
                setError("Nur 0-9 / A-J");
            }
        } else {
            setError("Max. 3");
        }
        if (ok) {
            _input += c;
            evaluate();
        }
        return ok;
    }

    function backspace() as Void {
        if (_input.length() > 0) {
            _input = _input.substring(0, _input.length() - 1) as String;
        }
        evaluate();
    }

    function signalInvalid() as Void {
        setError("Ungueltig");
    }

    function isValid() as Boolean {
        return _valid;
    }

    function isTrainer() as Boolean {
        return _trainer;
    }

    function getProgram() as Program or Null {
        return _program;
    }

    function getStartStep() as Number {
        return _startStep;
    }

    //! Prueft die Eingabe und baut die Anzeige-Strings neu auf.
    private function evaluate() as Void {
        _valid = false;
        _trainer = false;
        _program = null;
        _startStep = 0;
        _statusIsError = false;
        _sub = "";

        var len = _input.length();
        if (_pending.length() > 0) {
            _codeText = _input + _pending + (len == 0 ? "_" : "");
        } else {
            _codeText = _input + (len < 2 ? (len == 0 ? "__" : "_") : "");
        }

        if (len < 2) {
            _status = "";
            _sub = "";
            return;
        }

        var code = _input.substring(0, 2) as String;
        if (code.equals(Config.TRAINER_CODE)) {
            _status = "Morse-Trainer";
            if (len == 3) {
                _startStep = (_input.substring(2, 3) as String).toNumber() as Number;
            }
            _sub = "Stufe " + _startStep;
            _trainer = true;
            _valid = true;
            return;
        }
        var p = StorageManager.findProgram(code);
        if (p == null) {
            setError(code + " unbekannt");
            return;
        }
        _program = p;
        _status = p.name;
        _sub = (p.maxStep == 0) ? "" : "0.." + p.maxStep;

        if (len == 3) {
            var kStr = _input.substring(2, 3) as String;
            var k = kStr.toNumber() as Number;
            if (k > p.maxStep) {
                setError(k + " > " + p.maxStep);
                return;
            }
            _startStep = k;
        }
        _valid = true;
    }

    private function setError(msg as String) as Void {
        _status = msg;
        _statusIsError = true;
    }

    // ------------------------------------------------------------ Zeichnen

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        Theme.drawBezel(dc);
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTitle, Graphics.FONT_XTINY, "MESSEN", cc);

        dc.setColor(_pending.length() > 0 ? Theme.MORSE : Theme.CREAM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yCode, Graphics.FONT_LARGE, _codeText, cc);

        dc.setColor(Theme.MORSE, Graphics.COLOR_TRANSPARENT);
        MorseDecoder.drawSequence(dc, _morse, _cx, _yMorse);

        var statusColor = _statusIsError ? Theme.ERROR_RED
                : (_valid ? Theme.GOOD_GREEN : Theme.CREAM);
        dc.setColor(statusColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yStatus, Graphics.FONT_XTINY, _status, cc);

        dc.setColor(Theme.CREAM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _ySub, Graphics.FONT_XTINY, _sub, cc);

        // Vorhandene Kuerzel nur, solange noch nichts eingegeben ist
        if (_input.length() == 0) {
            dc.setColor(Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_cx, _yAvail, Graphics.FONT_XTINY, _available, cc);
        }
        KeyHints.drawMorse(dc);
    }
}

class SelectProgramDelegate extends ButtonController {

    private var _view as SelectProgramView;

    function initialize(view as SelectProgramView) {
        ButtonController.initialize();
        _view = view;
    }

    //! BACK: zurueck ins Hauptmenue.
    function onBack() as Void {
        leave();
        Nav.goHome();
    }

    //! START: Stoppuhr starten (wenn Kuerzel gueltig).
    function onFShort() as Void {
        if (_view.isValid() && _view.isTrainer()) {
            leave();
            Nav.goMorseTrainer(_view.getStartStep());
            return;
        }
        var p = _view.getProgram();
        if (_view.isValid() && p != null) {
            leave();
            Nav.goStopwatch(p, _view.getStartStep());
            return;
        }
        Haptics.error();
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
