import Toybox.Lang;
import Toybox.Graphics;

//! ITU-Morse-Dekodierung (A-Z, 0-9) und Hilfsfunktionen fuer die Anzeige.
module MorseDecoder {

    var _table as Dictionary<String, String> or Null = null;

    function table() as Dictionary<String, String> {
        var t = _table;
        if (t == null) {
            t = {
                ".-" => "A",   "-..." => "B", "-.-." => "C", "-.." => "D",
                "." => "E",    "..-." => "F", "--." => "G",  "...." => "H",
                ".." => "I",   ".---" => "J", "-.-" => "K",  ".-.." => "L",
                "--" => "M",   "-." => "N",   "---" => "O",  ".--." => "P",
                "--.-" => "Q", ".-." => "R",  "..." => "S",  "-" => "T",
                "..-" => "U",  "...-" => "V", ".--" => "W",  "-..-" => "X",
                "-.--" => "Y", "--.." => "Z",
                "-----" => "0", ".----" => "1", "..---" => "2", "...--" => "3",
                "....-" => "4", "....." => "5", "-...." => "6", "--..." => "7",
                "---.." => "8", "----." => "9"
            } as Dictionary<String, String>;
            _table = t;
        }
        return t;
    }

    //! Dekodiert eine Folge aus "." und "-". Liefert null bei ungueltiger Folge.
    function decode(seq as String) as String or Null {
        if (seq.length() == 0) {
            return null;
        }
        return table()[seq];
    }

    //! Morsefolge zu einem Zeichen (Umkehrung von decode), "" wenn unbekannt.
    function encode(c as String) as String {
        var t = table();
        var keys = t.keys();
        for (var i = 0; i < keys.size(); i++) {
            var v = t[keys[i]];
            if (v != null && v.equals(c)) {
                return keys[i];
            }
        }
        return "";
    }

    function isDigit(c as String) as Boolean {
        return c.length() == 1 && "0123456789".find(c) != null;
    }

    //! Ziffer fuer eine Ziffer-Position: echte Ziffer oder Buchstabe aus
    //! Config.LETTER_DIGITS (A=0 ... J=9). null, wenn keines von beiden.
    function toDigit(c as String) as String or Null {
        if (isDigit(c)) {
            return c;
        }
        if (c.length() != 1) {
            return null;
        }
        var idx = Config.LETTER_DIGITS.find(c);
        return (idx != null) ? idx.toString() : null;
    }

    function isLetter(c as String) as Boolean {
        return c.length() == 1 && "ABCDEFGHIJKLMNOPQRSTUVWXYZ".find(c) != null;
    }

    //! Zeichnet die live getippte Folge als grafische Punkte/Striche, zentriert um (cx, cy).
    //! `chars` wird ausserhalb von onUpdate() vorberechnet -> keine Allokation beim Zeichnen.
    function drawSequence(dc as Graphics.Dc, chars as Array<Char>, cx as Number, cy as Number) as Void {
        var n = chars.size();
        if (n == 0) {
            return;
        }
        var dotW = 14;
        var dashW = 36;
        var gap = 10;
        var w = gap * (n - 1);
        for (var i = 0; i < n; i++) {
            w += (chars[i] == '.') ? dotW : dashW;
        }
        var x = cx - w / 2;
        for (var i = 0; i < n; i++) {
            if (chars[i] == '.') {
                dc.fillCircle(x + dotW / 2, cy, dotW / 2);
                x += dotW;
            } else {
                dc.fillRoundedRectangle(x, cy - 7, dashW, 14, 7);
                x += dashW;
            }
            x += gap;
        }
    }
}
