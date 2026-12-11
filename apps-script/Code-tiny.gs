// TINY INVENTORY RECEIVER - v2
// Paste ALL lines into Apps Script (Extensions > Apps Script).
// Replace CHANGE_ME with your own access code (not a Google password).
var SECRET = 'CHANGE_ME';
var SHEET = '\u041E\u0442\u0432\u0435\u0442\u044B';
var META = ['\u041F\u043E\u043B\u0443\u0447\u0435\u043D\u043E', '\u0421\u043E\u0442\u0440\u0443\u0434\u043D\u0438\u043A', '\u0425\u043E\u0441\u0442', '\u0421\u0442\u0430\u0442\u0443\u0441', '\u041E\u0448\u0438\u0431\u043A\u0430'];

function doPost(e) {
  if (!e || !e.postData || !e.postData.contents) {
    return out_({ ok: true, service: 'inventory', version: 'v2', hint: 'doPost \u0436\u0434\u0451\u0442 POST \u0441 JSON \u043E\u0442 \u043F\u0440\u043E\u0433\u0440\u0430\u043C\u043C\u044B. \u0412\u0440\u0443\u0447\u043D\u0443\u044E \u0438\u0437 \u0440\u0435\u0434\u0430\u043A\u0442\u043E\u0440\u0430 \u0437\u0430\u043F\u0443\u0441\u043A\u0430\u0442\u044C \u043D\u0435 \u043D\u0443\u0436\u043D\u043E: \u043E\u0442\u043A\u0440\u043E\u0439\u0442\u0435 URL \u0432\u0435\u0431-\u043F\u0440\u0438\u043B\u043E\u0436\u0435\u043D\u0438\u044F \u0432 \u0431\u0440\u0430\u0443\u0437\u0435\u0440\u0435.' });
  }
  var b = JSON.parse(e.postData.contents);
  if (SECRET && b.secret !== SECRET) {
    return out_({ ok: false, error: 'bad secret' });
  }
  var vals = b.values || toValues_(b.row);
  var host = String(b.hostname || '');
  var now = new Date();
  var who = String(b.employee || '');
  var st = String(b.status || 'ok');
  var err = String(b.error || '');
  var head = [now, who, host, st, err];
  var sh = sheet_();

  if (sh.getLastRow() === 0) {
    sh.appendRow(META.concat(Object.keys(b.row || {})));
    sh.setFrozenRows(1);
  }

  if (host && sh.getLastRow() > 1) {
    var col = sh.getRange(2, 3, sh.getLastRow() - 1, 1).getValues();
    for (var i = 0; i < col.length; i++) {
      if (String(col[i][0]).toLowerCase() === host.toLowerCase()) {
        sh.getRange(i + 2, 1, 1, 5 + vals.length).setValues([head.concat(vals)]);
        return out_({ ok: true, updated: true });
      }
    }
  }

  sh.appendRow(head.concat(vals));
  return out_({ ok: true });
}

function doGet() {
  return out_({ ok: true, service: 'inventory', version: 'v2' });
}

function toValues_(row) {
  row = row || {};
  var keys = Object.keys(row);
  var out = [];
  for (var i = 0; i < keys.length; i++) out.push(row[keys[i]]);
  return out;
}

function sheet_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sh = ss.getSheetByName(SHEET);
  return sh || ss.insertSheet(SHEET);
}

function out_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}
