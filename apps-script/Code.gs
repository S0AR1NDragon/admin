/**
 * ПРИЁМНИК ИНВЕНТАРИЗАЦИИ (Google Apps Script)
 *
 * Что делает: принимает POST с JSON от Inventory.exe и кладёт данные
 * строкой в Google-таблицу. Повторная отправка с того же ПК перезаписывает
 * строку, а не создаёт дубль.
 *
 * Установка — см. README.md в этой же папке.
 */

// ======================= НАСТРОЙКИ =======================
// СЕКРЕТ (код доступа) — это НЕ пароль от Google, почты или Windows.
// Придумайте любое слово сами, например 'nordic-inv-7f3k', и вставьте вместо
// CHANGE_ME. Оно нужно только для того, чтобы посторонний, узнав адрес
// приёмника, не мог насыпать мусор в таблицу. То же самое слово вводится
// при сборке exe в ответ на вопрос "Secret".
var SECRET = 'CHANGE_ME';          // ← замените CHANGE_ME на своё слово
var SHEET_NAME = 'Ответы';         // лист для приёма (создастся автоматически)
var DEDUPE_BY_HOST = true;         // true = перезаписывать строку того же ПК
var VERSION = 'v1';
// ========================================================

var FIELDS = [
  'ФИО Сотрудника', 'Тип', 'Имя пользователя', 'Имя устройства', 'Инвентарный номер',
  'Версия ОС', 'Серийный номер', 'IP Адрес', 'Производитель', 'Модель',
  'Производитель (МП)', 'Модель (МП)', 'Процессор', 'DDR', 'Размер (ОЗУ)', 'Слоты',
  'Модель диска', 'Размер диска', 'Тип диска', 'Видеокарта', 'Объём видеопамяти',
  'Модель монитора', 'Серийный номер монитора'
];

var META = ['Получено', 'Введённое имя', 'Хост', 'BIOS SN', 'Плата SN', 'Версия', 'Статус', 'Ошибка'];

var HOST_COLUMN = 3; // «Хост» — третья колонка (для поиска дублей)

function doPost(e) {
  try {
    // Запуск вручную из редактора (кнопка ▶) приходит без аргумента e —
    // это не ошибка, а неправильный способ проверки: нужен POST.
    if (!e || !e.postData || !e.postData.contents) {
      return respond_({
        ok: true,
        service: 'inventory',
        version: VERSION,
        hint: 'doPost ждёт POST с JSON от программы. Вручную из редактора запускать не нужно: откройте URL веб-приложения в браузере.'
      });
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
      VERSION,
      body.status || 'ok',
      body.error || ''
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
  // Проверка «жив ли приёмник»: открыть URL в браузере -> {"ok":true,...}
  return respond_({ ok: true, service: 'inventory', version: VERSION });
}

function getSheet_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = ss.getSheetByName(SHEET_NAME);
  if (!sheet) {
    sheet = ss.insertSheet(SHEET_NAME);
  }
  if (sheet.getLastRow() === 0) {
    var header = META.concat(FIELDS).concat(['JSON (служебное)']);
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
