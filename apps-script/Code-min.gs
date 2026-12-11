// INVENTORY RECEIVER - compact ASCII build of Code.gs
// Paste the WHOLE file into Apps Script (Extensions > Apps Script).
// Russian text is written as \uXXXX escapes on purpose:
// so no Windows encoding can break it.

// >>> zastavte zdes svoy kod dostupa vmesto CHANGE_ME:
// (eto NE parol ot Google - pridumayte slovo sami)
var SECRET = 'CHANGE_ME';
var SHEET_NAME = '\u041E\u0442\u0432\u0435\u0442\u044B';
var DEDUPE_BY_HOST = true;
var VERSION = 'v1';
var FIELDS = [
  '\u0424\u0418\u041E \u0421\u043E\u0442\u0440\u0443\u0434\u043D\u0438\u043A\u0430', '\u0422\u0438\u043F', '\u0418\u043C\u044F \u043F\u043E\u043B\u044C\u0437\u043E\u0432\u0430\u0442\u0435\u043B\u044F', '\u0418\u043C\u044F \u0443\u0441\u0442\u0440\u043E\u0439\u0441\u0442\u0432\u0430', '\u0418\u043D\u0432\u0435\u043D\u0442\u0430\u0440\u043D\u044B\u0439 \u043D\u043E\u043C\u0435\u0440',
  '\u0412\u0435\u0440\u0441\u0438\u044F \u041E\u0421', '\u0421\u0435\u0440\u0438\u0439\u043D\u044B\u0439 \u043D\u043E\u043C\u0435\u0440', 'IP \u0410\u0434\u0440\u0435\u0441', '\u041F\u0440\u043E\u0438\u0437\u0432\u043E\u0434\u0438\u0442\u0435\u043B\u044C', '\u041C\u043E\u0434\u0435\u043B\u044C',
  '\u041F\u0440\u043E\u0438\u0437\u0432\u043E\u0434\u0438\u0442\u0435\u043B\u044C (\u041C\u041F)', '\u041C\u043E\u0434\u0435\u043B\u044C (\u041C\u041F)', '\u041F\u0440\u043E\u0446\u0435\u0441\u0441\u043E\u0440', 'DDR', '\u0420\u0430\u0437\u043C\u0435\u0440 (\u041E\u0417\u0423)', '\u0421\u043B\u043E\u0442\u044B',
  '\u041C\u043E\u0434\u0435\u043B\u044C \u0434\u0438\u0441\u043A\u0430', '\u0420\u0430\u0437\u043C\u0435\u0440 \u0434\u0438\u0441\u043A\u0430', '\u0422\u0438\u043F \u0434\u0438\u0441\u043A\u0430', '\u0412\u0438\u0434\u0435\u043E\u043A\u0430\u0440\u0442\u0430', '\u041E\u0431\u044A\u0451\u043C \u0432\u0438\u0434\u0435\u043E\u043F\u0430\u043C\u044F\u0442\u0438',
  '\u041C\u043E\u0434\u0435\u043B\u044C \u043C\u043E\u043D\u0438\u0442\u043E\u0440\u0430', '\u0421\u0435\u0440\u0438\u0439\u043D\u044B\u0439 \u043D\u043E\u043C\u0435\u0440 \u043C\u043E\u043D\u0438\u0442\u043E\u0440\u0430'
];
var META = ['\u041F\u043E\u043B\u0443\u0447\u0435\u043D\u043E', '\u0412\u0432\u0435\u0434\u0451\u043D\u043D\u043E\u0435 \u0438\u043C\u044F', '\u0425\u043E\u0441\u0442', 'BIOS SN', '\u041F\u043B\u0430\u0442\u0430 SN', '\u0412\u0435\u0440\u0441\u0438\u044F'];
var HOST_COLUMN = 3;
function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return respond_({ ok: false, error: 'empty request' });
    }
    var body = JSON.parse(e.postData.contents);
    if (SECRET && body.secret !== SECRET) {
      return respond_({ ok: false, error: 'bad secret' });
    }
    var sheet = getSheet_();
    var rowData = body.row || {};
    var details = body.details || {};
    var values = FIELDS.map(function (field) {
      var value = rowData[field];
      return (value === undefined || value === null) ? '' : String(value);
    });
    var meta = [
      new Date(),
      body.employee || '',
      body.hostname || '',
      details.BiosSerial || '',
      details.BoardSerial || '',
      VERSION
    ];
    var all = meta.concat(values).concat([JSON.stringify(body)]);
    var target = -1;
    var lastRow = sheet.getLastRow();
    if (DEDUPE_BY_HOST && body.hostname && lastRow > 1) {
      var hosts = sheet.getRange(2, HOST_COLUMN, lastRow - 1, 1).getValues();
      for (var i = 0; i < hosts.length; i++) {
        if (String(hosts[i][0]).toLowerCase() === String(body.hostname).toLowerCase()) {
          target = i + 2;
          break;
        }
      }
    }
    if (target > 0) {
      sheet.getRange(target, 1, 1, all.length).setValues([all]);
    } else {
      sheet.appendRow(all);
    }
    return respond_({ ok: true });
  } catch (err) {
    return respond_({ ok: false, error: String(err) });
  }
}
function doGet() {
  return respond_({ ok: true, service: 'inventory', version: VERSION });
}
function getSheet_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName(SHEET_NAME);
  if (!sheet) {
    sheet = ss.insertSheet(SHEET_NAME);
  }
  if (sheet.getLastRow() === 0) {
    var header = META.concat(FIELDS).concat(['JSON (\u0441\u043B\u0443\u0436\u0435\u0431\u043D\u043E\u0435)']);
    sheet.getRange(1, 1, 1, header.length).setValues([header]);
    sheet.getRange(1, 1, 1, header.length).setFontWeight('bold');
    sheet.setFrozenRows(1);
    sheet.setColumnWidth(1, 140);
  }
  return sheet;
}
function respond_(obj) {
  return ContentService
    .createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

// After deploy: open the web app URL in a browser.
// Expected answer: {"ok":true,"service":"inventory","version":"v1"}
