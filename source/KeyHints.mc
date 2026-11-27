import Toybox.Lang;
import Toybox.Graphics;
import Toybox.Math;

//! Kleine Tastenbeschriftungen am Displayrand, jeweils neben der physischen Taste
//! (Forerunner 265, Winkel im Uhrzeigersinn ab 12 Uhr).
//! Positionen werden einmalig in layout() berechnet -> draw*() allokiert nichts.
module KeyHints {
    const ANGLE_START = 62;
    const ANGLE_BACK = 119;
    const ANGLE_DOWN = 241;
    const ANGLE_UP = 270;
    //! Abstand der Beschriftung vom Displayrand (innerhalb der Luenette)
    const INSET = 22;

    var _ready as Boolean = false;
    var _sx as Number = 0;
    var _sy as Number = 0;
    var _bx as Number = 0;
    var _by as Number = 0;
    var _ux as Number = 0;
    var _uy as Number = 0;
    var _dx as Number = 0;
    var _dy as Number = 0;
    var _triUp as Array<Graphics.Point2D> = [] as Array<Graphics.Point2D>;
    var _triDown as Array<Graphics.Point2D> = [] as Array<Graphics.Point2D>;

    function layout(dc as Graphics.Dc) as Void {
        if (_ready) {
            return;
        }
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = (cx < cy ? cx : cy) - INSET;
        _sx = px(cx, r, ANGLE_START);
        _sy = py(cy, r, ANGLE_START);
        _bx = px(cx, r, ANGLE_BACK);
        _by = py(cy, r, ANGLE_BACK);
        _ux = px(cx, r, ANGLE_UP);
        _uy = py(cy, r, ANGLE_UP);
        _dx = px(cx, r, ANGLE_DOWN);
        _dy = py(cy, r, ANGLE_DOWN);
        var t = 7;
        _triUp = [[_ux - t, _uy + t / 2], [_ux + t, _uy + t / 2], [_ux, _uy - t]] as Array<Graphics.Point2D>;
        _triDown = [[_dx - t, _dy - t / 2], [_dx + t, _dy - t / 2], [_dx, _dy + t]] as Array<Graphics.Point2D>;
        _ready = true;
    }

    //! Morse-Screens: Punkt (UP), Strich (DOWN), OK (START), < (BACK).
    function drawMorse(dc as Graphics.Dc) as Void {
        dc.setColor(Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_ux, _uy, 5);
        dc.fillRoundedRectangle(_dx - 10, _dy - 4, 20, 8, 4);
        drawText(dc, true);
    }

    //! Listen-Screens: Pfeile (UP/DOWN), optional OK (START), < (BACK).
    function drawNav(dc as Graphics.Dc, withOk as Boolean) as Void {
        dc.setColor(Theme.BRASS_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(_triUp);
        dc.fillPolygon(_triDown);
        drawText(dc, withOk);
    }

    function drawText(dc as Graphics.Dc, withOk as Boolean) as Void {
        var cc = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (withOk) {
            dc.drawText(_sx, _sy, Graphics.FONT_XTINY, "OK", cc);
        }
        dc.drawText(_bx, _by, Graphics.FONT_XTINY, "<", cc);
    }

    function px(cx as Number, r as Number, deg as Number) as Number {
        return (cx + r * Math.sin(Math.toRadians(deg))).toNumber();
    }

    function py(cy as Number, r as Number, deg as Number) as Number {
        return (cy - r * Math.cos(Math.toRadians(deg))).toNumber();
    }
}
