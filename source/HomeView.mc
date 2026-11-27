import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;
import Toybox.System;

//! Hauptmenue: Titel, Tabelle der Messungen (UP/DOWN blaettern + auswaehlen,
//! START loescht die Auswahl nach Rueckfrage), Bedienhilfe.
class HomeView extends WatchUi.View {

    // Vorberechnete Tabellenzeilen (ab _top, neueste zuerst) -> onUpdate allokiert nichts
    private var _rowTime as Array<String> = [] as Array<String>;
    private var _rowLabel as Array<String> = [] as Array<String>;
    private var _rowDur as Array<String> = [] as Array<String>;

    // Auswahl (Index in der Liste "neueste zuerst"; -1 = keine)
    private var _sel as Number = -1;
    private var _top as Number = 0;
    private var _confirmDel as Boolean = false;

    // Layout
    private var _cx as Number = 0;
    private var _cy as Number = 0;
    private var _yTitle as Number = 0;
    private var _yRow0 as Number = 0;
    private var _rowH as Number = 0;
    private var _rows as Number = Config.HOME_ROWS;
    private var _yHint as Number = 0;
    private var _ySync as Number = 0;

    // Vorberechnete Texte (nur bei Zustandsaenderung neu aufgebaut)
    private var _syncCount as Number = -1;
    private var _syncText as String = "";
    private var _syncColor as Number = Theme.GOOD_GREEN;
    private var _title as String = "WORKTIMER";
    private var _hint as String = "";
    private var _rowFont as Graphics.FontDefinition = Graphics.FONT_XTINY;
    private var _xTime as Number = 0;
    private var _xLabel as Number = 0;
    private var _xDur as Number = 0;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        _cx = w / 2;
        _cy = h / 2;
        KeyHints.layout(dc);

        // Rundes Display: alle Zeilen liegen dort, wo die Kreissehne breit genug ist
        // (Tabellenbreite ca. 290 px -> Zeilen nur zwischen ca. 20 % und 80 % der Hoehe).
        _rowH = dc.getFontHeight(Graphics.FONT_XTINY);
        _yTitle = h * 15 / 100;
        _yRow0 = h * 24 / 100;
        _rows = Config.HOME_ROWS;
        _ySync = h * 72 / 100;
        _yHint = h * 82 / 100;

        // Spaltenpositionen aus realen Textbreiten berechnen
        var gap = 14;  // Tabelle + Markierung < 285 px, damit das OK-Symbol frei bleibt
        var wT = dc.getTextWidthInPixels("00:00", _rowFont);
        var wL = dc.getTextWidthInPixels("WW9", _rowFont);
        var wD = dc.getTextWidthInPixels("00:00.0", _rowFont);
        var total = wT + wL + wD + 2 * gap;
        var x0 = _cx - total / 2;
        _xTime = x0;
        _xLabel = x0 + wT + gap + wL / 2;
        _xDur = x0 + total;
        reload();
    }

    function onShow() as Void {
        reload();
        SyncManager.trySync();
    }

    // ------------------------------------------------------------ Auswahl / Loeschen

    function hasSelection() as Boolean {
        return _sel >= 0;
    }

    //! delta -1 = nach oben (neuer), +1 = nach unten (aelter). Ohne Auswahl: erste Zeile.
    function moveSelection(delta as Number) as Boolean {
        var n = StorageManager.getMeasurements().size();
        if (n == 0) {
            return false;
        }
        if (_sel < 0) {
            _sel = 0;
        } else {
            _sel += delta;
            if (_sel < 0) {
                _sel = n - 1;  // umlaufend
            } else if (_sel >= n) {
                _sel = 0;
            }
        }
        _confirmDel = false;
        reload();
        return true;
    }

    function clearSelection() as Void {
        _sel = -1;
        _top = 0;
        _confirmDel = false;
        reload();
    }

    //! Erster Aufruf: Rueckfrage anzeigen. Zweiter Aufruf: loeschen. true = geloescht.
    function deleteSelected() as Boolean {
        var list = StorageManager.getMeasurements();
        if (_sel < 0 || _sel >= list.size()) {
            return false;
        }
        if (!_confirmDel) {
            _confirmDel = true;
            reload();
            return false;
        }
        StorageManager.deleteMeasurement(list[list.size() - 1 - _sel].id);
        _confirmDel = false;
        var n = StorageManager.getMeasurements().size();
        if (n == 0) {
            _sel = -1;
            _top = 0;
        } else if (_sel >= n) {
            _sel = n - 1;
        }
        reload();
        SyncManager.trySync();
        return true;
    }

    //! Tabellenzeilen und Texte aus dem Storage aufbereiten (ausserhalb von onUpdate).
    function reload() as Void {
        var list = StorageManager.getMeasurements();
        var total = list.size();

        // Sichtfenster so verschieben, dass die Auswahl sichtbar ist
        if (_sel >= 0) {
            if (_sel < _top) {
                _top = _sel;
            } else if (_sel >= _top + _rows) {
                _top = _sel - _rows + 1;
            }
        } else {
            _top = 0;
        }

        _rowTime = [] as Array<String>;
        _rowLabel = [] as Array<String>;
        _rowDur = [] as Array<String>;
        for (var k = _top; k < total && _rowTime.size() < _rows; k++) {
            var m = list[total - 1 - k];
            var prog = StorageManager.findProgram(m.programCode);
            var maxStep = (prog != null) ? prog.maxStep : (m.stepIndex > 0 ? 9 : 0);
            _rowTime.add(Fmt.clock(m.timestamp));
            _rowLabel.add(Fmt.codeLabel(m.programCode, m.stepIndex, maxStep));
            _rowDur.add(Fmt.duration(m.durationMs));
        }

        if (_sel >= 0) {
            _title = (_sel + 1) + " / " + total;
            _hint = _confirmDel ? "OK: Wirklich?" : "OK: Loeschen";
        } else {
            _title = "WORKTIMER";
            var last = HomeView.lastProgram();
            _hint = (last != null) ? "2x OK: " + last.code : "";
        }
    }

    //! Programm der neuesten Messung (null, wenn keine Messung oder Programm geloescht).
    static function lastProgram() as Program or Null {
        var list = StorageManager.getMeasurements();
        if (list.size() == 0) {
            return null;
        }
        return StorageManager.findProgram(list[list.size() - 1].programCode);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        Theme.drawBezel(dc);
        KeyHints.drawNav(dc, true);

        var vc = Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTitle, Graphics.FONT_XTINY, _title, Graphics.TEXT_JUSTIFY_CENTER | vc);

        var n = _rowTime.size();
        if (n == 0) {
            dc.setColor(Theme.CREAM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_cx, _cy - 20, Graphics.FONT_TINY, "Noch keine", Graphics.TEXT_JUSTIFY_CENTER | vc);
            dc.drawText(_cx, _cy + 20, Graphics.FONT_TINY, "Messungen", Graphics.TEXT_JUSTIFY_CENTER | vc);
        } else {
            for (var i = 0; i < n; i++) {
                var y = _yRow0 + i * _rowH;
                if (_top + i == _sel) {
                    dc.setColor(_confirmDel ? Theme.ERROR_RED : Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
                    dc.fillRoundedRectangle(_xTime - 8, y - _rowH / 2, _xDur - _xTime + 16, _rowH, 6);
                }
                dc.setColor(Theme.CREAM, Graphics.COLOR_TRANSPARENT);
                dc.drawText(_xTime, y, _rowFont, _rowTime[i], Graphics.TEXT_JUSTIFY_LEFT | vc);
                dc.drawText(_xDur, y, _rowFont, _rowDur[i], Graphics.TEXT_JUSTIFY_RIGHT | vc);
                dc.setColor(_top + i == _sel ? Theme.CREAM : Theme.BRASS, Graphics.COLOR_TRANSPARENT);
                dc.drawText(_xLabel, y, _rowFont, _rowLabel[i], Graphics.TEXT_JUSTIFY_CENTER | vc);
            }
        }

        // Sync-Status: String nur neu bauen, wenn sich die Anzahl geaendert hat
        var open = StorageManager.getPendingCount();
        if (open != _syncCount) {
            _syncCount = open;
            _syncText = (open == 0) ? "Sync OK" : "Offen " + open;
            _syncColor = (open == 0) ? Theme.GOOD_GREEN : Theme.BRASS;
        }
        dc.setColor(_syncColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _ySync, Graphics.FONT_XTINY, _syncText, Graphics.TEXT_JUSTIFY_CENTER | vc);

        dc.setColor(_confirmDel ? Theme.ERROR_RED : Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yHint, Graphics.FONT_XTINY, _hint, Graphics.TEXT_JUSTIFY_CENTER | vc);
    }
}

class HomeDelegate extends ButtonController {

    private var _view as HomeView;

    function initialize(view as HomeView) {
        ButtonController.initialize();
        _view = view;
    }

    //! UP/DOWN blaettern hier durch die Historie statt zu morsen.
    function wantsMorse() as Boolean {
        return false;
    }

    function onUp() as Void {
        select(-1);
    }

    function onDown() as Void {
        select(1);
    }

    private function select(delta as Number) as Void {
        if (_view.moveSelection(delta)) {
            Haptics.morseDot();
        } else {
            Haptics.error();
        }
        WatchUi.requestUpdate();
    }

    //! START kurz: mit Auswahl loeschen (zweimal), sonst Messen.
    function onFShort() as Void {
        if (_view.hasSelection()) {
            if (_view.deleteSelected()) {
                Haptics.success();
            } else {
                Haptics.holdMedium();
            }
            WatchUi.requestUpdate();
            return;
        }
        leave();
        Nav.goSelectProgram();
    }

    //! BACK: Auswahl aufheben (Beenden: BACK sehr lang halten).
    function onBack() as Void {
        if (_view.hasSelection()) {
            _view.clearSelection();
            WatchUi.requestUpdate();
        }
    }

    function wantsFDouble() as Boolean {
        return !_view.hasSelection();
    }

    //! Doppelklick: Auswahl ueberspringen, zuletzt gemessenes Programm ab Abschnitt 0.
    function onFDouble() as Void {
        var p = HomeView.lastProgram();
        if (p == null) {
            Haptics.error();
            return;
        }
        leave();
        Nav.goStopwatch(p, 0);
    }

    function onFMedium() as Void {
        leave();
        Nav.goPrograms();
    }

    //! START lang: schon im Hauptmenue -> nichts tun.
    function onFLong() as Void {
    }
}
