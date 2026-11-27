import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;
import Toybox.Math;
import Toybox.System;

//! Morse-Trainer (in MESSEN "AA" bzw. "AAk", k = Stufe 0..9): zeigt ein Zufallswort,
//! das Zeichen fuer Zeichen gemorst wird. Die Stufe bestimmt Wortlaenge und Anzahl
//! verschiedener Zeichen (Config.TRAINER_LEN / TRAINER_SET). Fehler -> Loesung des
//! aktuellen Zeichens wird gezeigt, nochmal versuchen. START = Loesung / ueberspringen.
//! Nichts wird gespeichert oder synchronisiert.
class MorseTrainerView extends WatchUi.View {

    private var _level as Number = 0;
    private var _setSize as Number = 0;
    private var _wordLen as Number = 1;
    private var _word as String = "";
    private var _pos as Number = 0;          // aktuelles Zeichen im Wort
    private var _target as String = "";      // = _word[_pos]
    private var _wordClean as Boolean = true; // Wort bisher fehlerfrei
    private var _solutionShown as Boolean = false;
    private var _words as Number = 0;
    private var _clean as Number = 0;
    private var _streak as Number = 0;

    // Vorberechnete Anzeige
    private var _title as String = "";
    private var _done as String = "";        // bereits gemorster Teil des Worts
    private var _rest as String = "";        // offener Teil
    private var _morse as Array<Char> = [] as Array<Char>;
    private var _solution as Array<Char> = [] as Array<Char>;
    private var _pending as String = "";
    private var _status as String = "";
    private var _statusColor as Number = Theme.CREAM;
    private var _score as String = "";

    // Layout
    private var _cx as Number = 0;
    private var _yTitle as Number = 0;
    private var _yTarget as Number = 0;
    private var _yMorse as Number = 0;
    private var _yStatus as Number = 0;
    private var _ySolution as Number = 0;
    private var _yScore as Number = 0;
    private var _wordFont as Graphics.FontDefinition = Graphics.FONT_LARGE;

    function initialize(level as Number) {
        View.initialize();
        var max = Config.TRAINER_SET.size() - 1;
        _level = level < 0 ? 0 : (level > max ? max : level);
        _setSize = Config.TRAINER_SET[_level];
        _wordLen = Config.TRAINER_LEN[_level];
        _title = "STUFE " + _level;
        Math.srand(System.getTimer());
        nextWord();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        _cx = dc.getWidth() / 2;
        _yTitle = h * 15 / 100;
        _yTarget = h * 32 / 100;
        _yMorse = h * 49 / 100;
        _yStatus = h * 60 / 100;
        _ySolution = h * 70 / 100;
        _yScore = h * 81 / 100;
        // Laengstes Wort muss in die Kreissehne passen
        if (dc.getTextWidthInPixels("WWWWWW", Graphics.FONT_LARGE) > 280) {
            _wordFont = Graphics.FONT_MEDIUM;
        }
        KeyHints.layout(dc);
    }

    // ------------------------------------------------------------ Logik

    //! Neues Zufallswort aus den ersten _setSize Zeichen (keine zwei gleichen nebeneinander).
    private function nextWord() as Void {
        var chars = Config.TRAINER_CHARS;
        var w = "";
        var last = _word.length() > 0 ? _word.substring(_word.length() - 1, _word.length()) as String : "";
        for (var k = 0; k < _wordLen; k++) {
            var c = last;
            while (c.equals(last)) {
                var i = Math.rand() % _setSize;
                c = chars.substring(i, i + 1) as String;
            }
            w += c;
            last = c;
        }
        _word = w;
        _pos = 0;
        _wordClean = true;
        setPos();
    }

    private function setPos() as Void {
        _target = _word.substring(_pos, _pos + 1) as String;
        _done = _word.substring(0, _pos) as String;
        _rest = _word.substring(_pos, _word.length()) as String;
        _solutionShown = false;
        _solution = [] as Array<Char>;
        refreshScore();
    }

    private function showSolution() as Void {
        _solutionShown = true;
        _wordClean = false;
        _streak = 0;
        _solution = MorseDecoder.encode(_target).toCharArray();
    }

    private function wordFinished() as Void {
        _words++;
        if (_wordClean) {
            _clean++;
            _streak++;
        }
        nextWord();
    }

    function setMorse(buf as String) as Void {
        _morse = buf.toCharArray();
        if (buf.length() == 0) {
            _pending = "";
        } else {
            var c = MorseDecoder.decode(buf);
            _pending = (c != null) ? c : "?";
            // Live-Vorschau statt alter Meldung
            _status = _pending;
            _statusColor = Theme.MORSE;
        }
    }

    //! Bewertet ein gemorstes Zeichen. true = richtig.
    function check(c as String) as Boolean {
        if (c.equals(_target)) {
            _statusColor = Theme.GOOD_GREEN;
            if (_pos + 1 >= _word.length()) {
                _status = _wordClean ? "Richtig" : "Fertig";
                wordFinished();
            } else {
                _status = "";
                _pos++;
                setPos();
            }
            return true;
        }
        _status = "Falsch: " + c;
        _statusColor = Theme.ERROR_RED;
        showSolution();
        refreshScore();
        return false;
    }

    function signalInvalid() as Void {
        _status = "Ungueltig";
        _statusColor = Theme.ERROR_RED;
        showSolution();
        refreshScore();
    }

    //! START: erst Loesung des aktuellen Zeichens zeigen, beim zweiten Mal Wort ueberspringen.
    function hintOrSkip() as Void {
        if (_solutionShown) {
            _status = "";
            _wordClean = false;
            wordFinished();
        } else {
            _status = "Loesung";
            _statusColor = Theme.BRASS;
            showSolution();
            refreshScore();
        }
    }

    private function refreshScore() as Void {
        _score = _clean + "/" + _words + "  Serie " + _streak;
    }

    // ------------------------------------------------------------ Zeichnen

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        Theme.drawBezel(dc);
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTitle, Graphics.FONT_XTINY, _title, cc);

        // Wort: erledigter Teil gruen, offener Teil hell
        var vc = Graphics.TEXT_JUSTIFY_VCENTER;
        var wDone = dc.getTextWidthInPixels(_done, _wordFont);
        var x = _cx - (wDone + dc.getTextWidthInPixels(_rest, _wordFont)) / 2;
        dc.setColor(Theme.GOOD_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, _yTarget, _wordFont, _done, Graphics.TEXT_JUSTIFY_LEFT | vc);
        dc.setColor(Theme.CREAM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + wDone, _yTarget, _wordFont, _rest, Graphics.TEXT_JUSTIFY_LEFT | vc);

        dc.setColor(Theme.MORSE, Graphics.COLOR_TRANSPARENT);
        MorseDecoder.drawSequence(dc, _morse, _cx, _yMorse);

        dc.setColor(_statusColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yStatus, Graphics.FONT_XTINY, _status, cc);

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        MorseDecoder.drawSequence(dc, _solution, _cx, _ySolution);

        dc.setColor(Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yScore, Graphics.FONT_XTINY, _score, cc);
        KeyHints.drawMorse(dc);
    }
}

class MorseTrainerDelegate extends ButtonController {

    private var _view as MorseTrainerView;

    function initialize(view as MorseTrainerView) {
        ButtonController.initialize();
        _view = view;
    }

    //! BACK: zurueck ins Hauptmenue.
    function onBack() as Void {
        leave();
        Nav.goHome();
    }

    function onFShort() as Void {
        _view.hintOrSkip();
        Haptics.holdMedium();
        WatchUi.requestUpdate();
    }

    function onMorseChar(c as String) as Void {
        if (_view.check(c)) {
            Haptics.success();
        } else {
            Haptics.error();
        }
        WatchUi.requestUpdate();
    }

    //! Backspace: offenes Zeichen ist schon verworfen, sonst nichts zu tun.
    function onMorseBackspace() as Void {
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
