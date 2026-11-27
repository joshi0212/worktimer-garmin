/**
 * WorkTimer -> Google Sheets Sync-Empfaenger (Google Apps Script Web-App)
 *
 * Nimmt POST {"token": "...", "entries": [ {...}, ... ]} von der Uhr entgegen und
 * haengt neue Messungen an das Tabellenblatt "Messungen" an (Tidy-Data-Format).
 *
 *  - Token liegt in den Script-Eigenschaften (SYNC_TOKEN), nicht im Code.
 *  - Deduplizierung ueber die Spalte "id": Retries der Uhr erzeugen nie doppelte Zeilen.
 *  - LockService serialisiert gleichzeitige Requests.
 *  - Apps Script antwortet immer mit HTTP 200; Erfolg wird daher im Body signalisiert:
 *      {"status":"ok","added":N}  bzw.  {"status":"error","error":"..."}
 *    Die Uhr loescht Eintraege nur bei status == "ok".
 *  - Nachtraegliche Aenderungen von der Uhr (GET mit Parameter "op"):
 *      op=del&ids=a;b;c        -> Zeilen mit diesen ids loeschen
 *      op=ren&code=XY&name=NEU -> program_name aller Zeilen mit program_code XY setzen
 *    Antwort {"status":"ok","op":"del"|"ren","changed":N}. Die Uhr verlangt das
 *    "op"-Echo, damit ein altes Script ohne diese Funktion nichts "quittiert".
 *
 *  Nach jeder Aenderung an diesem Script: Bereitstellen -> Bereitstellungen verwalten
 *  -> Bearbeiten -> Version: Neue Version (URL bleibt gleich).
 */

var SHEET_NAME = 'Messungen';
var COLUMNS = ['id', 'timestamp_iso', 'timestamp_unix', 'program_code',
               'program_name', 'step_index', 'duration_ms'];

/** Einmalig im Editor ausfuehren: legt Blatt + Kopfzeile an und setzt den Token. */
function setup() {
  var token = Utilities.getUuid().replace(/-/g, '');
  PropertiesService.getScriptProperties().setProperty('SYNC_TOKEN', token);
  getSheet_();
  Logger.log('SYNC_TOKEN (in Secrets.mc eintragen): ' + token);
}

/** JSON-POST (curl, Tests). Die Uhr nutzt GET, siehe doGet(). */
function doPost(e) {
  try {
    var body = JSON.parse((e && e.postData && e.postData.contents) || '{}');
    return store_(body.token, Array.isArray(body.entries) ? body.entries : []);
  } catch (err) {
    return json_({status: 'error', error: String(err)});
  }
}

/**
 * Uhr: GET ?token=...&d=id,ts,code,name,step,dur;...
 * (GET, weil der 302-Redirect von Apps Script einen POST im Simulator zerstoert.)
 * Ohne Parameter "d": Erreichbarkeitstest, zeigt {"status":"ok"}.
 */
function doGet(e) {
  var p = (e && e.parameter) || {};
  if (p.op !== undefined) {
    return op_(p);
  }
  if (p.d === undefined) {
    return json_({status: 'ok', service: 'worktimer-sync'});
  }
  try {
    var entries = String(p.d).split(';').filter(function (s) { return s.length > 0; })
      .map(function (s) {
        var f = s.split(',');
        return {
          id: f[0], timestamp_unix: Number(f[1]), program_code: f[2],
          program_name: f[3], step_index: Number(f[4]), duration_ms: Number(f[5])
        };
      });
    return store_(p.token, entries);
  } catch (err) {
    return json_({status: 'error', error: String(err)});
  }
}

function store_(token, entries) {
  try {
    var expected = PropertiesService.getScriptProperties().getProperty('SYNC_TOKEN');
    if (!expected || token !== expected) {
      return json_({status: 'error', error: 'unauthorized'});
    }

    var lock = LockService.getScriptLock();
    lock.waitLock(20000);
    try {
      var sheet = getSheet_();
      var seen = existingIds_(sheet);
      var rows = [];
      entries.forEach(function (x) {
        if (!valid_(x) || seen[x.id]) return;  // ungueltig oder schon vorhanden
        seen[x.id] = true;
        rows.push([
          x.id,
          new Date(x.timestamp_unix * 1000).toISOString().replace(/\.\d{3}Z$/, 'Z'),
          x.timestamp_unix, x.program_code, x.program_name, x.step_index, x.duration_ms
        ]);
      });
      if (rows.length > 0) {
        sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, COLUMNS.length).setValues(rows);
        SpreadsheetApp.flush();
      }
      return json_({status: 'ok', added: rows.length});
    } finally {
      lock.releaseLock();
    }
  } catch (err) {
    return json_({status: 'error', error: String(err)});
  }
}

/** Loeschen / Umbenennen bereits gespeicherter Zeilen. */
function op_(p) {
  try {
    var expected = PropertiesService.getScriptProperties().getProperty('SYNC_TOKEN');
    if (!expected || p.token !== expected) {
      return json_({status: 'error', error: 'unauthorized'});
    }
    var op = String(p.op);
    if (op !== 'del' && op !== 'ren') {
      return json_({status: 'error', error: 'unknown op'});
    }
    var code = String(p.code || '');
    var name = String(p.name || '');
    if (op === 'ren' && (!/^[A-Z]{2}$/.test(code) || !/^[A-Z0-9]{1,24}$/.test(name))) {
      return json_({status: 'error', error: 'invalid rename'});
    }

    var lock = LockService.getScriptLock();
    lock.waitLock(20000);
    try {
      var sheet = getSheet_();
      var n = sheet.getLastRow() - 1;
      var changed = 0;
      if (n > 0 && op === 'del') {
        var ids = {};
        String(p.ids || '').split(';').forEach(function (id) { if (id) ids[id] = true; });
        var col = sheet.getRange(2, 1, n, 1).getValues();
        for (var i = n - 1; i >= 0; i--) {  // von unten, damit Zeilennummern stimmen
          if (ids[String(col[i][0])]) {
            sheet.deleteRow(i + 2);
            changed++;
          }
        }
      } else if (n > 0 && op === 'ren') {
        var range = sheet.getRange(2, 4, n, 2);  // program_code, program_name
        var values = range.getValues();
        values.forEach(function (r) {
          if (String(r[0]) === code && String(r[1]) !== name) {
            r[1] = name;
            changed++;
          }
        });
        if (changed > 0) {
          range.setValues(values);
        }
      }
      SpreadsheetApp.flush();
      return json_({status: 'ok', op: op, changed: changed});
    } finally {
      lock.releaseLock();
    }
  } catch (err) {
    return json_({status: 'error', error: String(err)});
  }
}

function getSheet_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName(SHEET_NAME) || ss.insertSheet(SHEET_NAME);
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(COLUMNS);
    sheet.setFrozenRows(1);
    // id und timestamp_iso als Text, damit Sheets nichts umformatiert
    sheet.getRange('A:B').setNumberFormat('@');
  }
  return sheet;
}

function existingIds_(sheet) {
  var seen = {};
  var n = sheet.getLastRow() - 1;
  if (n > 0) {
    sheet.getRange(2, 1, n, 1).getValues().forEach(function (r) { seen[String(r[0])] = true; });
  }
  return seen;
}

function valid_(x) {
  return x && typeof x.id === 'string' && x.id.length > 0 && x.id.length <= 64
      && typeof x.timestamp_unix === 'number'
      && typeof x.program_code === 'string'
      && typeof x.program_name === 'string'
      && typeof x.step_index === 'number' && x.step_index >= 0 && x.step_index <= 9
      && typeof x.duration_ms === 'number' && x.duration_ms >= 0;
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
      .setMimeType(ContentService.MimeType.JSON);
}
