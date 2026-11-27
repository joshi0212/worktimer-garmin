import Toybox.Lang;
import Toybox.Graphics;
import Toybox.WatchUi;
import Toybox.System;
import Toybox.Timer;
import Toybox.Time;
import Toybox.Math;

//! Stoppuhr im Stil einer altmodischen mechanischen Stoppuhr:
//! Elfenbein-Zifferblatt, Messing-Luenette, 60-s-Teilung mit rotem Sekundenzeiger,
//! 30-Minuten-Totalisator und kleines Digitalfenster (MM:SS.d).
//! Zeitberechnung driftfrei ueber System.getTimer()-Differenzen.
class StopwatchView extends WatchUi.View {

    const STATE_READY = 0;
    const STATE_RUNNING = 1;
    const STATE_PAUSED = 2;

    private var _program as Program;
    private var _startStep as Number;
    private var _currentStep as Number;

    private var _state as Number = 0;
    private var _accMs as Number = 0;     // aufsummierte Zeit vor dem aktuellen Lauf
    private var _runStart as Number = 0;  // System.getTimer() beim letzten Start

    private var _timer as Timer.Timer;
    private var _timerOn as Boolean = false;

    // Vorberechnete Anzeige-Strings
    private var _label as String = "";
    private var _nameText as String = "";  // auf Zifferblattbreite gekuerzt
    private var _statusText as String = "BEREIT";
    private var _statusColor as Number = Theme.INK_SOFT;
    private var _lastLap as String = "";

    // Geometrie (in onLayout vorberechnet -> keine Allokation in onUpdate)
    private var _cx as Number = 0;
    private var _cy as Number = 0;
    private var _rDial as Number = 0;
    private var _rHand as Number = 0;
    private var _tick as Array<Number> = [] as Array<Number>;      // 60 x (x1,y1,x2,y2)
    private var _numX as Array<Number> = [] as Array<Number>;      // 12 Ziffernpositionen
    private var _numY as Array<Number> = [] as Array<Number>;
    private var _numText as Array<String> = [] as Array<String>;
    private var _subCx as Number = 0;
    private var _subCy as Number = 0;
    private var _subR as Number = 0;
    private var _subTick as Array<Number> = [] as Array<Number>;   // 30 x (x1,y1,x2,y2)
    private var _yCode as Number = 0;
    private var _yName as Number = 0;
    private var _yStatus as Number = 0;
    private var _yWindow as Number = 0;
    private var _winW as Number = 0;
    private var _winH as Number = 0;

    function initialize(program as Program, startStep as Number) {
        View.initialize();
        _program = program;
        _startStep = startStep;
        _currentStep = startStep;
        _timer = new Timer.Timer();
        updateLabel();
        updateStatus();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        _cx = w / 2;
        _cy = h / 2;
        var r = _cx < _cy ? _cx : _cy;
        _rDial = r - 10;

        // 60 Sekunden-Teilstriche, jeder 5. lang
        _tick = [] as Array<Number>;
        for (var i = 0; i < 60; i++) {
            var a = i * Math.PI / 30.0;
            var outer = _rDial - 4;
            var inner = (i % 5 == 0) ? _rDial - 22 : _rDial - 12;
            var s = Math.sin(a);
            var c = Math.cos(a);
            _tick.add((_cx + outer * s).toNumber());
            _tick.add((_cy - outer * c).toNumber());
            _tick.add((_cx + inner * s).toNumber());
            _tick.add((_cy - inner * c).toNumber());
        }

        // Ziffern 5..60
        var fhX = dc.getFontHeight(Graphics.FONT_XTINY);
        var rNum = _rDial - 22 - fhX * 6 / 10;
        _numX = [] as Array<Number>;
        _numY = [] as Array<Number>;
        _numText = [] as Array<String>;
        for (var i = 0; i < 12; i++) {
            var a = i * Math.PI / 6.0;
            _numX.add((_cx + rNum * Math.sin(a)).toNumber());
            _numY.add((_cy - rNum * Math.cos(a)).toNumber());
            _numText.add(i == 0 ? "60" : (i * 5).toString());
        }
        _rHand = _rDial - 8;

        // Innenbereich (innerhalb der Ziffern)
        var rInner = rNum - fhX * 6 / 10;

        // Textzeilen oben
        _yCode = _cy - rInner * 78 / 100;
        _yName = _cy - rInner * 52 / 100;
        _yStatus = _cy - rInner * 26 / 100;
        // Sehne des Innenbereichs auf Hoehe der Namenszeile (Oberkante), mit Rand
        var dn = _cy - _yName + fhX / 2;
        var half = Math.sqrt(rInner * rInner - dn * dn).toNumber();
        _nameText = Theme.fit(dc, _program.name, Graphics.FONT_XTINY, 2 * half - 16);

        // Digitalfenster unter der Mitte
        _winW = dc.getTextWidthInPixels("00:00.0", Graphics.FONT_XTINY) + 20;
        _winH = fhX + 4;
        _yWindow = _cy + rInner * 30 / 100;

        // 30-Minuten-Totalisator unten
        _subR = rInner * 26 / 100;
        _subCx = _cx;
        _subCy = _cy + rInner * 70 / 100;
        _subTick = [] as Array<Number>;
        for (var i = 0; i < 30; i++) {
            var a = i * Math.PI / 15.0;
            var outer = _subR - 2;
            var inner = (i % 5 == 0) ? _subR - 9 : _subR - 5;
            var s = Math.sin(a);
            var c = Math.cos(a);
            _subTick.add((_subCx + outer * s).toNumber());
            _subTick.add((_subCy - outer * c).toNumber());
            _subTick.add((_subCx + inner * s).toNumber());
            _subTick.add((_subCy - inner * c).toNumber());
        }
    }

    function onShow() as Void {
        if (_state == STATE_RUNNING) {
            startRefresh();
        }
    }

    function onHide() as Void {
        stopRefresh();
    }

    // ------------------------------------------------------------ Logik

    function elapsedMs() as Number {
        if (_state == STATE_RUNNING) {
            return _accMs + (System.getTimer() - _runStart);
        }
        return _accMs;
    }

    //! F kurz: Start <-> Pause
    function toggle() as Void {
        if (_state == STATE_RUNNING) {
            _accMs += System.getTimer() - _runStart;
            _state = STATE_PAUSED;
            stopRefresh();
        } else {
            _runStart = System.getTimer();
            _state = STATE_RUNNING;
            _lastLap = "";
            startRefresh();
        }
        updateStatus();
    }

    //! F mittel: Messung speichern, Stoppuhr zuruecksetzen, naechster Abschnitt.
    //! Liefert false, wenn nichts zu speichern war oder Speichern fehlschlug.
    function saveAndNext() as Boolean {
        var dur = elapsedMs();
        if (dur <= 0) {
            return false;
        }
        var ok = StorageManager.addMeasurement(Time.now().value(), _program, _currentStep, dur);
        // Direkt versuchen zu synchronisieren (bricht still ab, wenn offline)
        SyncManager.trySync();
        _lastLap = ok
                ? Fmt.codeLabel(_program.code, _currentStep, _program.maxStep) + " " + Fmt.duration(dur)
                : "Speicherfehler!";

        // Reset
        stopRefresh();
        _accMs = 0;
        _state = STATE_READY;
        updateStatus();

        // Abschnitts-Zyklus: startStep .. maxStep
        if (_currentStep >= _program.maxStep) {
            _currentStep = _startStep;
        } else {
            _currentStep += 1;
        }
        updateLabel();
        return ok;
    }

    function stopAll() as Void {
        stopRefresh();
    }

    function onRefresh() as Void {
        WatchUi.requestUpdate();
    }

    private function startRefresh() as Void {
        if (!_timerOn) {
            _timer.start(method(:onRefresh), Config.STOPWATCH_REFRESH_MS, true);
            _timerOn = true;
        }
    }

    private function stopRefresh() as Void {
        if (_timerOn) {
            _timer.stop();
            _timerOn = false;
        }
    }

    private function updateLabel() as Void {
        _label = Fmt.codeLabel(_program.code, _currentStep, _program.maxStep);
    }

    private function updateStatus() as Void {
        if (_state == STATE_RUNNING) {
            _statusText = "LAEUFT";
            _statusColor = Theme.OK_GREEN;
        } else if (_state == STATE_PAUSED) {
            _statusText = "PAUSE";
            _statusColor = Theme.PAUSE_AMBER;
        } else if (_lastLap.length() > 0) {
            // Nach dem Speichern: zuletzt gesicherte Runde anzeigen
            _statusText = "OK " + _lastLap;
            _statusColor = Theme.OK_GREEN;
        } else {
            _statusText = "BEREIT";
            _statusColor = Theme.INK_SOFT;
        }
    }

    // ------------------------------------------------------------ Zeichnen

    function onUpdate(dc as Graphics.Dc) as Void {
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var tr = Graphics.COLOR_TRANSPARENT;
        var ms = elapsedMs();

        // Hintergrund + Messing-Luenette
        dc.setColor(Theme.BG, Theme.BG);
        dc.clear();
        dc.setColor(Theme.BRASS_DARK, tr);
        dc.fillCircle(_cx, _cy, _rDial + 10);
        dc.setColor(Theme.BRASS, tr);
        dc.fillCircle(_cx, _cy, _rDial + 6);
        dc.setColor(Theme.BRASS_DARK, tr);
        dc.fillCircle(_cx, _cy, _rDial + 1);

        // Zifferblatt
        dc.setColor(Theme.IVORY, tr);
        dc.fillCircle(_cx, _cy, _rDial);

        // Teilstriche
        dc.setColor(Theme.INK, tr);
        for (var i = 0; i < 60; i++) {
            dc.setPenWidth(i % 5 == 0 ? 4 : 2);
            var k = i * 4;
            dc.drawLine(_tick[k], _tick[k + 1], _tick[k + 2], _tick[k + 3]);
        }
        dc.setPenWidth(1);

        // Ziffern
        for (var i = 0; i < 12; i++) {
            dc.drawText(_numX[i], _numY[i], Graphics.FONT_XTINY, _numText[i], cc);
        }

        // Programmkuerzel, Name, Status
        dc.drawText(_cx, _yCode, Graphics.FONT_SMALL, _label, cc);
        dc.setColor(Theme.INK_SOFT, tr);
        dc.drawText(_cx, _yName, Graphics.FONT_XTINY, _nameText, cc);
        dc.setColor(_statusColor, tr);
        dc.drawText(_cx, _yStatus, Graphics.FONT_XTINY, _statusText, cc);

        // Digitalfenster
        dc.setColor(Theme.INK, tr);
        dc.fillRoundedRectangle(_cx - _winW / 2, _yWindow - _winH / 2, _winW, _winH, 6);
        dc.setColor(Theme.IVORY, tr);
        dc.drawText(_cx, _yWindow, Graphics.FONT_XTINY, Fmt.duration(ms), cc);

        // 30-Minuten-Totalisator
        dc.setColor(Theme.INK_SOFT, tr);
        dc.setPenWidth(2);
        dc.drawCircle(_subCx, _subCy, _subR);
        dc.setPenWidth(1);
        for (var i = 0; i < 30; i++) {
            var k = i * 4;
            dc.drawLine(_subTick[k], _subTick[k + 1], _subTick[k + 2], _subTick[k + 3]);
        }
        var minA = ((ms / 1000) % 1800) * Math.PI / 900.0;
        var subLen = _subR - 6;
        dc.setColor(Theme.INK, tr);
        dc.setPenWidth(3);
        dc.drawLine(_subCx, _subCy,
                (_subCx + subLen * Math.sin(minA)).toNumber(),
                (_subCy - subLen * Math.cos(minA)).toNumber());
        dc.fillCircle(_subCx, _subCy, 4);

        // Sekundenzeiger (mit Gegengewicht), Zehntel-Aufloesung
        var secA = (ms % 60000) * Math.PI / 30000.0;
        var s = Math.sin(secA);
        var c = Math.cos(secA);
        var tail = 34;
        dc.setColor(Theme.HAND_RED, tr);
        dc.setPenWidth(3);
        dc.drawLine((_cx - tail * s).toNumber(), (_cy + tail * c).toNumber(),
                (_cx + _rHand * s).toNumber(), (_cy - _rHand * c).toNumber());
        dc.setPenWidth(1);
        dc.fillCircle((_cx - (tail - 4) * s).toNumber(), (_cy + (tail - 4) * c).toNumber(), 6);
        dc.fillCircle(_cx, _cy, 9);
        dc.setColor(Theme.BRASS, tr);
        dc.fillCircle(_cx, _cy, 4);
    }
}

class StopwatchDelegate extends ButtonController {

    private var _view as StopwatchView;

    function initialize(view as StopwatchView) {
        ButtonController.initialize();
        _view = view;
    }

    //! Kein Morsen in der Stoppuhr.
    function wantsMorse() as Boolean {
        return false;
    }

    //! START kurz: Start <-> Pause.
    function onFShort() as Void {
        _view.toggle();
        WatchUi.requestUpdate();
    }

    //! BACK (BACK/LAP): Uhr auf 0 -> zurueck zu "Messen"; sonst Runde speichern
    //! (nie ungespeicherte Zeit verwerfen).
    function onBack() as Void {
        if (_view.elapsedMs() <= 0) {
            _view.stopAll();
            leave();
            Nav.goSelectProgram();
            return;
        }
        onFMedium();
    }

    function onFMedium() as Void {
        if (_view.saveAndNext()) {
            Haptics.success();
        } else {
            Haptics.error();
        }
        WatchUi.requestUpdate();
    }

    //! Zurueck ins Hauptmenue, ungespeicherte Zeit wird verworfen.
    function onFLong() as Void {
        _view.stopAll();
        leave();
        Nav.goHome();
    }
}
