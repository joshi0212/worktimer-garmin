import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;

//! Programmliste: Eintrag 0 = "+ NEU", danach alle Programme.
//! UP/DOWN waehlen, START oeffnet (Neu anlegen bzw. umbenennen), BACK = zurueck.
class ProgramListView extends WatchUi.View {

    private var _sel as Number = 0;
    private var _top as Number = 0;

    // Vorberechnete Anzeige-Strings
    private var _lines as Array<String> = [] as Array<String>;  // alle Eintraege (auf Breite gekuerzt)

    // Layout
    private var _cx as Number = 0;
    private var _yTitle as Number = 0;
    private var _yRow0 as Number = 0;
    private var _rowH as Number = 0;
    private var _hlW as Number = 0;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        _cx = dc.getWidth() / 2;
        KeyHints.layout(dc);
        _yTitle = h * 15 / 100;
        _rowH = dc.getFontHeight(Graphics.FONT_XTINY) + 4;
        // 5 Zeilen um die Mitte; dort ist die Sehne (abzgl. Tastensymbole) ca. 280 px breit
        _yRow0 = h / 2 - 2 * _rowH;
        _hlW = dc.getWidth() * 66 / 100;  // frei von OK-/F-Symbol am rechten Rand
        var maxW = _hlW - 12;
        var list = StorageManager.getPrograms();
        _lines = ["+ NEU"] as Array<String>;
        for (var i = 0; i < list.size(); i++) {
            _lines.add(Theme.fit(dc, list[i].code + " " + list[i].name, Graphics.FONT_XTINY, maxW));
        }
    }

    function move(delta as Number) as Void {
        var n = _lines.size();
        if (n == 0) {
            return;
        }
        _sel = (_sel + delta + n) % n;
        if (_sel < _top) {
            _top = _sel;
        } else if (_sel >= _top + Config.LIST_ROWS) {
            _top = _sel - Config.LIST_ROWS + 1;
        }
    }

    //! Ausgewaehltes Programm oder null fuer "+ NEU".
    function selectedProgram() as Program or Null {
        if (_sel == 0) {
            return null;
        }
        var list = StorageManager.getPrograms();
        return (_sel - 1 < list.size()) ? list[_sel - 1] : null;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        Theme.drawBezel(dc);
        KeyHints.drawNav(dc, true);
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Theme.BRASS, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTitle, Graphics.FONT_XTINY, "PROGRAMME", cc);

        for (var i = 0; i < Config.LIST_ROWS && _top + i < _lines.size(); i++) {
            var y = _yRow0 + i * _rowH;
            var selected = (_top + i == _sel);
            if (selected) {
                dc.setColor(Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(_cx - _hlW / 2, y - _rowH / 2, _hlW, _rowH, 8);
            }
            dc.setColor(selected ? Theme.CREAM : Theme.BRASS, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_cx, y, Graphics.FONT_XTINY, _lines[_top + i], cc);
        }
    }
}

class ProgramListDelegate extends ButtonController {

    private var _view as ProgramListView;

    function initialize(view as ProgramListView) {
        ButtonController.initialize();
        _view = view;
    }

    function wantsMorse() as Boolean {
        return false;
    }

    function onUp() as Void {
        _view.move(-1);
        Haptics.morseDot();
        WatchUi.requestUpdate();
    }

    function onDown() as Void {
        _view.move(1);
        Haptics.morseDot();
        WatchUi.requestUpdate();
    }

    //! BACK: zurueck ins Hauptmenue.
    function onBack() as Void {
        leave();
        Nav.goHome();
    }

    //! START: Neu anlegen bzw. umbenennen.
    function onFShort() as Void {
        var p = _view.selectedProgram();
        leave();
        if (p == null) {
            Nav.goCreateProgram();
        } else {
            Nav.goRenameProgram(p);
        }
    }
}
