import Toybox.Lang;
import Toybox.System;
import Toybox.Communications;
import Toybox.WatchUi;

//! Offline-First-Sync der gespeicherten Messungen ueber das gekoppelte Smartphone.
//!
//! - Messungen liegen in der persistenten Queue (StorageManager, "wt_queue").
//! - trySync() schickt den aeltesten Batch per GET (Query-Parameter) an Secrets.SYNC_URL
//!   (Google Apps Script Web-App, schreibt in ein Google Sheet).
//! - Apps Script kann keine Request-Header lesen -> Token steht als Parameter "token".
//! - Apps Script antwortet immer mit HTTP 200 -> Erfolg nur, wenn der Body
//!   {"status":"ok"} enthaelt. Erst dann werden GENAU die gesendeten IDs entfernt.
//! - Alles andere (offline, Timeout, falscher Token, Scriptfehler) laesst die Queue
//!   unveraendert; der naechste trySync() versucht es erneut. Doppelte Zeilen
//!   verhindert das Script anhand der eindeutigen ID.
//! - Ist die Messungs-Queue leer, folgen offene Auftraege ("wt_ops"):
//!   ?op=del&ids=a;b  bzw.  ?op=ren&code=XY&name=NEU. Entfernt werden sie nur, wenn der
//!   Body {"status":"ok","op":<gleicher Typ>} lautet (ein altes Script ohne op-Support
//!   antwortet ohne "op" -> Auftraege bleiben erhalten).
module SyncManager {

    var _client as SyncClient or Null = null;

    //! Singleton der Sync-Klasse
    function client() as SyncClient {
        var c = _client;
        if (c == null) {
            c = new SyncClient();
            _client = c;
        }
        return c;
    }

    function trySync() as Void {
        client().trySync();
    }

    function isSyncing() as Boolean {
        return client().isSyncing;
    }

    //! true, wenn die Messung gerade in einem laufenden Request steckt.
    function isInFlight(id as String) as Boolean {
        return client().isInFlight(id);
    }
}

//! Zentrale Sync-Klasse (ueber SyncManager.client() als Singleton verwendet).
class SyncClient {

    //! Verhindert parallele Requests
    public var isSyncing as Boolean = false;
    //! Letzter HTTP-/Fehlercode (0 = noch kein Versuch), nur zur Anzeige/Diagnose
    public var lastResponseCode as Number = 0;
    private var _inFlightIds as Array<String> = [] as Array<String>;
    private var _inFlightOps as Array<Array<String>> = [] as Array<Array<String>>;
    private var _inFlightOpType as String = "";

    function initialize() {
    }

    function isInFlight(id as String) as Boolean {
        return isSyncing && _inFlightIds.indexOf(id) >= 0;
    }

    function trySync() as Void {
        if (isSyncing) {
            return;
        }
        if (StorageManager.getPendingCount() == 0) {
            return;
        }
        if (!System.getDeviceSettings().phoneConnected) {
            System.println("SYNC skip: phoneConnected=false");
            return;
        }
        if (StorageManager.getUnsyncedCount() == 0) {
            sendOps();
            return;
        }

        var batch = StorageManager.getUnsyncedBatch(Config.SYNC_BATCH_SIZE);
        if (batch.size() == 0) {
            return;
        }
        var ids = [] as Array<String>;
        for (var i = 0; i < batch.size(); i++) {
            ids.add(batch[i]["id"] as String);
        }

        // GET statt POST: Apps Script antwortet mit 302 auf script.googleusercontent.com.
        // Wird ein POST weitergeleitet, bleibt er (Simulator) ein POST und landet auf
        // einer HTML-Fehlerseite (-400). Ein GET uebersteht die Weiterleitung.
        // Kompaktes Format "id,ts,code,name,step,dur;..." (Namen nur A-Z/0-9).
        var d = "";
        for (var i = 0; i < batch.size(); i++) {
            var e = batch[i];
            if (i > 0) {
                d += ";";
            }
            d += (e["id"] as String) + "," + e["timestamp_unix"] + "," + e["program_code"]
                    + "," + e["program_name"] + "," + e["step_index"] + "," + e["duration_ms"];
        }
        var payload = {
            "token" => Secrets.SYNC_TOKEN,
            "d" => d
        } as Dictionary<Object, Object>;
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };

        isSyncing = true;
        _inFlightIds = ids;
        try {
            Communications.makeWebRequest(Secrets.SYNC_URL, payload, options,
                    method(:onSyncResponse));
        } catch (ex) {
            // z. B. fehlende Berechtigung / zu viele Requests -> spaeter erneut
            isSyncing = false;
            _inFlightIds = [] as Array<String>;
            lastResponseCode = -1;
        }
    }

    function onSyncResponse(responseCode as Number, data as Communications.ContentType or Null) as Void {
        isSyncing = false;
        lastResponseCode = responseCode;
        // Diagnose: erscheint im Terminal von monkeydo
        System.println("SYNC code=" + responseCode + " data=" + data);
        var sent = _inFlightIds;
        _inFlightIds = [] as Array<String>;

        var bodyOk = false;
        if (data instanceof Dictionary) {
            var status = data["status"];
            bodyOk = (status instanceof String) && status.equals("ok");
        }

        if ((responseCode == 200 || responseCode == 201) && bodyOk) {
            StorageManager.removeSyncedIds(sent);
            WatchUi.requestUpdate();
            if (StorageManager.getPendingCount() > 0) {
                trySync();
            }
        } else {
            // Offline, Timeout (-2/-104 ...), 4xx/5xx, {"status":"error"}:
            // Eintraege bleiben in der Queue.
            WatchUi.requestUpdate();
        }
    }

    //! Sendet den aeltesten Auftrag; aufeinanderfolgende Loeschungen werden gebuendelt.
    private function sendOps() as Void {
        var ops = StorageManager.getOps();
        if (ops.size() == 0) {
            return;
        }
        var type = ops[0][0];
        var sent = [] as Array<Array<String>>;
        var payload = {"token" => Secrets.SYNC_TOKEN, "op" => type} as Dictionary<Object, Object>;
        if (type.equals(StorageManager.OP_REN)) {
            sent.add(ops[0]);
            payload["code"] = ops[0][1];
            payload["name"] = ops[0][2];
        } else if (type.equals(StorageManager.OP_DEL)) {
            var ids = "";
            for (var i = 0; i < ops.size() && sent.size() < Config.SYNC_BATCH_SIZE; i++) {
                if (!ops[i][0].equals(StorageManager.OP_DEL)) {
                    break;
                }
                ids += (sent.size() == 0 ? "" : ";") + ops[i][1];
                sent.add(ops[i]);
            }
            payload["ids"] = ids;
        } else {
            // Unbekannter Typ (defekte Daten) -> verwerfen
            StorageManager.removeOps([ops[0]] as Array<Array<String>>);
            return;
        }
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        isSyncing = true;
        _inFlightOps = sent;
        _inFlightOpType = type;
        try {
            Communications.makeWebRequest(Secrets.SYNC_URL, payload, options,
                    method(:onOpsResponse));
        } catch (ex) {
            isSyncing = false;
            _inFlightOps = [] as Array<Array<String>>;
            lastResponseCode = -1;
        }
    }

    function onOpsResponse(responseCode as Number, data as Communications.ContentType or Null) as Void {
        isSyncing = false;
        lastResponseCode = responseCode;
        System.println("SYNC op code=" + responseCode + " data=" + data);
        var sent = _inFlightOps;
        _inFlightOps = [] as Array<Array<String>>;

        var bodyOk = false;
        if (data instanceof Dictionary) {
            var status = data["status"];
            var op = data["op"];
            bodyOk = (status instanceof String) && status.equals("ok")
                    && (op instanceof String) && op.equals(_inFlightOpType);
        }
        WatchUi.requestUpdate();
        if (responseCode == 200 && bodyOk) {
            StorageManager.removeOps(sent);
            if (StorageManager.getPendingCount() > 0) {
                trySync();
            }
        }
    }
}
