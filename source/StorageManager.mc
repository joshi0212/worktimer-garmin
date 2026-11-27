import Toybox.Lang;
import Toybox.Application.Storage;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Ein Programm (= Arbeitsschritt / Tabellenspalte).
class Program {
    public var name as String;
    public var code as String;     // exakt 2 Grossbuchstaben
    public var maxStep as Number;  // 0..9, hoechster gueltiger Abschnitt

    function initialize(n as String, c as String, m as Number) {
        name = n;
        code = c;
        maxStep = m;
    }

    function stepsText() as String {
        return maxStep == 0 ? "nur Abschnitt 0" : "Abschnitte 0.." + maxStep;
    }
}

//! Ein Tabelleneintrag (eine gespeicherte Messung).
class Measurement {
    public var id as String;           // eindeutig: "<timestamp>_<counter>" (fuer idempotenten Sync)
    public var timestamp as Number;    // Unix-Epoch (s)
    public var programCode as String;
    public var stepIndex as Number;    // 0..9
    public var durationMs as Number;

    function initialize(mid as String, ts as Number, code as String, step as Number, dur as Number) {
        id = mid;
        timestamp = ts;
        programCode = code;
        stepIndex = step;
        durationMs = dur;
    }
}

//! Persistenz ueber Application.Storage.
//!
//! Format (Schema-Version 2), bewusst kompakt als Arrays, um das Storage-Limit zu schonen:
//!   "wt_schema"   => 2
//!   "wt_programs" => [ [name, code, maxStep], ... ]
//!   "wt_meas"     => [ [timestamp, programCode, stepIndex, durationMs, id], ... ]  (aelteste zuerst, max. 200)
//!   "wt_queue"    => [ [id, timestamp, programCode, programName, stepIndex, durationMs], ... ]
//!                    Offline-Queue der noch nicht synchronisierten Messungen (aelteste zuerst)
//!   "wt_ops"      => [ ["del", id, ""] | ["ren", code, name], ... ]
//!                    offene Server-Aenderungen fuer bereits gesendete Zeilen (aelteste zuerst)
//!   "wt_seq"      => fortlaufender Zaehler fuer eindeutige IDs
//! Schema-1-Daten (Messungen ohne id) werden beim Laden weiterhin gelesen.
module StorageManager {
    const SCHEMA = 2;
    const KEY_SCHEMA = "wt_schema";
    const KEY_PROGRAMS = "wt_programs";
    const KEY_MEAS = "wt_meas";
    const KEY_QUEUE = "wt_queue";
    const KEY_SEQ = "wt_seq";
    const KEY_OPS = "wt_ops";
    const OP_DEL = "del";
    const OP_REN = "ren";

    var _programs as Array<Program> or Null = null;
    var _meas as Array<Measurement> or Null = null;
    var _queue as Array<Array<Storage.ValueType>> or Null = null;
    var _ops as Array<Array<String>> or Null = null;

    // ---------------------------------------------------------------- Programme

    function getPrograms() as Array<Program> {
        var p = _programs;
        if (p == null) {
            p = loadPrograms();
            _programs = p;
        }
        return p;
    }

    function findProgram(code as String) as Program or Null {
        var list = getPrograms();
        for (var i = 0; i < list.size(); i++) {
            if (list[i].code.equals(code)) {
                return list[i];
            }
        }
        return null;
    }

    function addProgram(p as Program) as Boolean {
        if (findProgram(p.code) != null) {
            return false;
        }
        getPrograms().add(p);
        return savePrograms();
    }

    //! Benennt ein Programm um. Die lokale Historie speichert nur das Kuerzel und zeigt
    //! den neuen Namen sofort; offene Queue-Eintraege bekommen den neuen Namen, bereits
    //! synchronisierte Zeilen im Sheet werden per "ren"-Auftrag nachgezogen.
    function renameProgram(code as String, newName as String) as Boolean {
        var p = findProgram(code);
        if (p == null) {
            return false;
        }
        if (p.name.equals(newName)) {
            return true;
        }
        p.name = newName;
        var ok = savePrograms();

        var q = getQueue();
        for (var i = 0; i < q.size(); i++) {
            if ((q[i][2] as String).equals(code)) {
                q[i][3] = newName;
            }
        }
        ok = saveQueue() && ok;

        // Aelteren, noch offenen Umbenennungs-Auftrag fuer dasselbe Kuerzel ersetzen
        var ops = getOps();
        var keep = [] as Array<Array<String>>;
        for (var i = 0; i < ops.size(); i++) {
            if (!(ops[i][0].equals(OP_REN) && ops[i][1].equals(code))) {
                keep.add(ops[i]);
            }
        }
        _ops = keep;
        addOp([OP_REN, code, newName] as Array<String>);
        return saveOps() && ok;
    }

    //! Kommagetrennte Kuerzel-Liste, max. `limit` Eintraege, Rest als "+n".
    function codesSummary(limit as Number) as String {
        var list = getPrograms();
        if (list.size() == 0) {
            return "keine";
        }
        var s = "";
        var n = list.size() < limit ? list.size() : limit;
        for (var i = 0; i < n; i++) {
            s += (i == 0 ? "" : " ") + list[i].code;
        }
        if (list.size() > n) {
            s += " +" + (list.size() - n);
        }
        return s;
    }

    // ---------------------------------------------------------------- Messungen

    function getMeasurements() as Array<Measurement> {
        var m = _meas;
        if (m == null) {
            m = loadMeasurements();
            _meas = m;
        }
        return m;
    }

    //! Legt eine neue Messung mit eindeutiger ID an, speichert sie in der lokalen
    //! Historie UND haengt sie an die Offline-Sync-Queue an.
    function addMeasurement(ts as Number, program as Program, step as Number, dur as Number) as Boolean {
        var m = new Measurement(nextId(ts), ts, program.code, step, dur);

        var list = getMeasurements();
        list.add(m);
        if (list.size() > Config.MAX_MEASUREMENTS) {
            list = list.slice(list.size() - Config.MAX_MEASUREMENTS, null);
            _meas = list;
        }
        var okHistory = saveMeasurements();

        var q = getQueue();
        q.add([m.id, m.timestamp, m.programCode, program.name, m.stepIndex, m.durationMs]
                as Array<Storage.ValueType>);
        if (q.size() > Config.MAX_QUEUE) {
            q = q.slice(q.size() - Config.MAX_QUEUE, null);
            _queue = q;
        }
        var okQueue = saveQueue();
        return okHistory && okQueue;
    }

    //! Loescht eine Messung lokal (Historie + Queue). Wurde sie schon gesendet
    //! (oder ist gerade unterwegs), wird zusaetzlich ein "del"-Auftrag fuer das Sheet angelegt.
    function deleteMeasurement(id as String) as Boolean {
        var list = getMeasurements();
        var keepM = [] as Array<Measurement>;
        for (var i = 0; i < list.size(); i++) {
            if (!list[i].id.equals(id)) {
                keepM.add(list[i]);
            }
        }
        _meas = keepM;
        var ok = saveMeasurements();

        var q = getQueue();
        var keepQ = [] as Array<Array<Storage.ValueType>>;
        var wasQueued = false;
        for (var i = 0; i < q.size(); i++) {
            if ((q[i][0] as String).equals(id)) {
                wasQueued = true;
            } else {
                keepQ.add(q[i]);
            }
        }
        if (wasQueued) {
            _queue = keepQ;
            ok = saveQueue() && ok;
        }

        if (!wasQueued || SyncManager.isInFlight(id)) {
            addOp([OP_DEL, id, ""] as Array<String>);
            ok = saveOps() && ok;
        }
        return ok;
    }

    //! Eindeutige ID "<timestamp>_<counter>"; der Zaehler ist persistent.
    function nextId(ts as Number) as String {
        var seq = 0;
        try {
            var raw = Storage.getValue(KEY_SEQ);
            if (raw instanceof Number) {
                seq = raw;
            }
        } catch (ex) {
        }
        seq += 1;
        try {
            Storage.setValue(KEY_SEQ, seq);
        } catch (ex) {
        }
        return ts.toString() + "_" + seq.toString();
    }

    // ---------------------------------------------------------------- Sync-Queue

    function getQueue() as Array<Array<Storage.ValueType>> {
        var q = _queue;
        if (q == null) {
            q = loadQueue();
            _queue = q;
        }
        return q;
    }

    function getUnsyncedCount() as Number {
        return getQueue().size();
    }

    //! Alles, was noch zum Server muss (neue Messungen + Loeschen/Umbenennen).
    function getPendingCount() as Number {
        return getQueue().size() + getOps().size();
    }

    // ---------------------------------------------------------------- Server-Auftraege

    function getOps() as Array<Array<String>> {
        var o = _ops;
        if (o == null) {
            o = loadOps();
            _ops = o;
        }
        return o;
    }

    function addOp(op as Array<String>) as Void {
        var ops = getOps();
        ops.add(op);
        if (ops.size() > Config.MAX_OPS) {
            _ops = ops.slice(ops.size() - Config.MAX_OPS, null);
        }
    }

    //! Entfernt die quittierten Auftraege (Vergleich ueber Inhalt, nicht Position,
    //! weil waehrend des Requests neue Auftraege dazukommen koennen).
    function removeOps(sent as Array<Array<String>>) as Void {
        var ops = getOps();
        var keep = [] as Array<Array<String>>;
        var used = [] as Array<Boolean>;
        for (var j = 0; j < sent.size(); j++) {
            used.add(false);
        }
        for (var i = 0; i < ops.size(); i++) {
            var drop = false;
            for (var j = 0; j < sent.size() && !drop; j++) {
                if (!used[j] && ops[i][0].equals(sent[j][0]) && ops[i][1].equals(sent[j][1])
                        && ops[i][2].equals(sent[j][2])) {
                    used[j] = true;
                    drop = true;
                }
            }
            if (!drop) {
                keep.add(ops[i]);
            }
        }
        if (keep.size() != ops.size()) {
            _ops = keep;
            saveOps();
        }
    }

    //! Die aeltesten `limit` offenen Eintraege als JSON-taugliche Dictionaries.
    function getUnsyncedBatch(limit as Number) as Array<Dictionary<String, String or Number>> {
        var q = getQueue();
        var n = q.size() < limit ? q.size() : limit;
        var out = [] as Array<Dictionary<String, String or Number>>;
        for (var i = 0; i < n; i++) {
            var e = q[i];
            out.add({
                "id" => e[0] as String,
                "timestamp_unix" => e[1] as Number,
                "program_code" => e[2] as String,
                "program_name" => e[3] as String,
                "step_index" => e[4] as Number,
                "duration_ms" => e[5] as Number
            } as Dictionary<String, String or Number>);
        }
        return out;
    }

    //! Entfernt NUR die quittierten IDs. Eintraege, die waehrend eines laufenden
    //! Requests neu dazugekommen sind, bleiben erhalten.
    function removeSyncedIds(ids as Array<String>) as Void {
        if (ids.size() == 0) {
            return;
        }
        var q = getQueue();
        var keep = [] as Array<Array<Storage.ValueType>>;
        for (var i = 0; i < q.size(); i++) {
            var id = q[i][0] as String;
            if (ids.indexOf(id) < 0) {
                keep.add(q[i]);
            }
        }
        if (keep.size() != q.size()) {
            _queue = keep;
            saveQueue();
        }
    }

    // ---------------------------------------------------------------- Laden

    function loadPrograms() as Array<Program> {
        var out = [] as Array<Program>;
        try {
            var raw = Storage.getValue(KEY_PROGRAMS);
            if (raw instanceof Array) {
                for (var i = 0; i < raw.size(); i++) {
                    var e = raw[i];
                    if (e instanceof Array && e.size() >= 3) {
                        var n = e[0];
                        var c = e[1];
                        var m = e[2];
                        if (n instanceof String && c instanceof String && m instanceof Number
                                && c.length() == 2 && m >= 0 && m <= 9) {
                            out.add(new Program(n, c, m));
                        }
                    }
                }
            }
        } catch (ex) {
            // Defekte Daten -> leere Liste als Fallback
        }
        return out;
    }

    function loadMeasurements() as Array<Measurement> {
        var out = [] as Array<Measurement>;
        try {
            var raw = Storage.getValue(KEY_MEAS);
            if (raw instanceof Array) {
                for (var i = 0; i < raw.size(); i++) {
                    var e = raw[i];
                    if (e instanceof Array && e.size() >= 4) {
                        var ts = e[0];
                        var c = e[1];
                        var s = e[2];
                        var d = e[3];
                        if (ts instanceof Number && c instanceof String
                                && s instanceof Number && d instanceof Number) {
                            var mid = (e.size() >= 5 && e[4] instanceof String)
                                    ? e[4] as String : ts.toString() + "_legacy" + i;
                            out.add(new Measurement(mid, ts, c, s, d));
                        }
                    }
                }
            }
        } catch (ex) {
            // Fallback: leere Historie
        }
        if (out.size() > Config.MAX_MEASUREMENTS) {
            out = out.slice(out.size() - Config.MAX_MEASUREMENTS, null);
        }
        return out;
    }

    function loadQueue() as Array<Array<Storage.ValueType>> {
        var out = [] as Array<Array<Storage.ValueType>>;
        try {
            var raw = Storage.getValue(KEY_QUEUE);
            if (raw instanceof Array) {
                for (var i = 0; i < raw.size(); i++) {
                    var e = raw[i];
                    if (e instanceof Array && e.size() >= 6
                            && e[0] instanceof String && e[1] instanceof Number
                            && e[2] instanceof String && e[3] instanceof String
                            && e[4] instanceof Number && e[5] instanceof Number) {
                        out.add(e);
                    }
                }
            }
        } catch (ex) {
            // Fallback: leere Queue
        }
        return out;
    }

    function loadOps() as Array<Array<String>> {
        var out = [] as Array<Array<String>>;
        try {
            var raw = Storage.getValue(KEY_OPS);
            if (raw instanceof Array) {
                for (var i = 0; i < raw.size(); i++) {
                    var e = raw[i];
                    if (e instanceof Array && e.size() >= 3 && e[0] instanceof String
                            && e[1] instanceof String && e[2] instanceof String) {
                        out.add([e[0] as String, e[1] as String, e[2] as String] as Array<String>);
                    }
                }
            }
        } catch (ex) {
            // Fallback: keine offenen Auftraege
        }
        return out;
    }

    // ---------------------------------------------------------------- Speichern

    function savePrograms() as Boolean {
        var list = getPrograms();
        var arr = [] as Array<Storage.ValueType>;
        for (var i = 0; i < list.size(); i++) {
            var p = list[i];
            arr.add([p.name, p.code, p.maxStep] as Array<Storage.ValueType>);
        }
        return write(KEY_PROGRAMS, arr);
    }

    function saveMeasurements() as Boolean {
        var list = getMeasurements();
        var arr = [] as Array<Storage.ValueType>;
        for (var i = 0; i < list.size(); i++) {
            var m = list[i];
            arr.add([m.timestamp, m.programCode, m.stepIndex, m.durationMs, m.id] as Array<Storage.ValueType>);
        }
        return write(KEY_MEAS, arr);
    }

    function saveQueue() as Boolean {
        return write(KEY_QUEUE, getQueue() as Array<Storage.ValueType>);
    }

    function saveOps() as Boolean {
        return write(KEY_OPS, getOps() as Array<Storage.ValueType>);
    }

    function write(key as String, value as Array<Storage.ValueType>) as Boolean {
        try {
            Storage.setValue(KEY_SCHEMA, SCHEMA);
            Storage.setValue(key, value);
            return true;
        } catch (ex) {
            return false;
        }
    }
}

//! Formatierungshilfen (ausserhalb von onUpdate aufrufen, wo moeglich).
module Fmt {
    //! MM:SS.d
    function duration(ms as Number) as String {
        if (ms < 0) {
            ms = 0;
        }
        var tenths = (ms / 100) % 10;
        var totalSec = ms / 1000;
        var sec = totalSec % 60;
        var min = totalSec / 60;
        return min.format("%02d") + ":" + sec.format("%02d") + "." + tenths.format("%d");
    }

    //! HH:MM (lokale Uhrzeit) aus Unix-Epoch
    function clock(ts as Number) as String {
        var info = Gregorian.info(new Time.Moment(ts), Time.FORMAT_SHORT);
        return info.hour.format("%02d") + ":" + info.min.format("%02d");
    }

    //! "XY" bei Programmen ohne Unterkategorien, sonst "XY<n>"
    function codeLabel(code as String, step as Number, maxStep as Number) as String {
        return maxStep == 0 ? code : code + step;
    }
}
