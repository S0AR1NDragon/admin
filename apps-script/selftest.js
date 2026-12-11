/**
 * Самопроверка приёмника Code.gs без Google Apps Script.
 * Запуск:  node apps-script/selftest.js
 *
 * Подменяет SpreadsheetApp/ContentService заглушками и проверяет:
 *  - отказ при неверном пароле;
 *  - создание шапки на 30 колонок;
 *  - порядок колонок: META(6) + 23 поля + JSON;
 *  - перезапись строки того же ПК вместо дубля.
 */
const fs = require('fs');
const path = require('path');

// Путь к проверяемому файлу: по умолчанию Code.gs, можно передать аргументом
// (например: node apps-script/selftest.js apps-script/Code-min.gs)
const codePath = process.argv[2] || path.join(__dirname, 'Code.gs');
const src = fs.readFileSync(codePath, 'utf8');
console.log('Файл:', codePath, '\n');

let store = { rows: [] };
const sheet = {
  getLastRow: () => store.rows.length,
  getRange: (r, c, nr) => ({
    getValues: () => {
      const out = [];
      for (let i = 0; i < nr; i++) out.push([(store.rows[r - 1 + i] || [])[c - 1]]);
      return out;
    },
    setValues: (vals) => vals.forEach((v, i) => { store.rows[r - 1 + i] = v; }),
    setFontWeight() { return this; }
  }),
  appendRow: (vals) => { store.rows.push(vals); },
  setFrozenRows: () => {},
  setColumnWidth: () => {}
};

global.SpreadsheetApp = {
  getActiveSpreadsheet: () => ({ getSheetByName: () => sheet, insertSheet: () => sheet })
};
global.ContentService = {
  createTextOutput: (s) => ({ _s: s, setMimeType() { return this; } }),
  MimeType: { JSON: 'json' }
};

eval(src);

const post = (payload) =>
  JSON.parse(doPost({ postData: { contents: JSON.stringify(payload) } })._s);

function assert(cond, message) {
  if (!cond) {
    console.error('FAIL:', message);
    process.exit(1);
  }
  console.log('ok  :', message);
}

const row = {};
FIELDS.forEach((f, i) => { row[f] = 'v' + i; });
row['ФИО Сотрудника'] = 'Балак Полина Сергеевна';
row['Имя устройства'] = 'DESKTOP-BEQJOF8';
row['IP Адрес'] = '192.168.102.44';
row['Серийный номер'] = 'T5N0CV03B175199';

const secret = SECRET;

assert(post({ secret: 'wrong', row, hostname: 'X' }).ok === false, 'неверный пароль отклонён');

assert(post({ secret, employee: 'Балак', hostname: 'DESKTOP-BEQJOF8', row, details: {} }).ok === true, 'первый POST принят');
assert(store.rows.length === 2, 'появились шапка и строка данных');
assert(store.rows[0].length === META.length + FIELDS.length + 1, 'шапка: META + 23 поля + JSON');
assert(store.rows[1][META.length] === 'Балак Полина Сергеевна', 'ФИО попало в первую колонку полей');
assert(store.rows[1][META.length + 6] === 'T5N0CV03B175199', 'серийный номер в правильной колонке');

row['IP Адрес'] = '192.168.102.99';
assert(post({ secret, employee: 'Балак', hostname: 'DESKTOP-BEQJOF8', row, details: {} }).ok === true, 'повторный POST принят');
assert(store.rows.length === 2, 'дубль не создан — строка перезаписана');
assert(store.rows[1][META.length + 7] === '192.168.102.99', 'обновлённое значение записалось');

const row2 = Object.assign({}, row);
row2['Имя устройства'] = 'DESKTOP-4IL0N8N';
assert(post({ secret, employee: 'Белолюбский', hostname: 'DESKTOP-4IL0N8N', row: row2, details: {} }).ok === true, 'POST с другого ПК принят');
assert(store.rows.length === 3, 'для другого ПК добавлена новая строка');

// ошибочный отчёт: статус и текст ошибки попадают в свои колонки
const errRow = {};
errRow['Имя устройства'] = 'DESKTOP-ERR1';
post({ secret, employee: 'Сбойный', hostname: 'DESKTOP-ERR1', status: 'error', error: 'шаг "сбор данных": тестовая ошибка', row: errRow, details: {} });
const last = store.rows[store.rows.length - 1];
assert(last[META.length - 2] === 'error', 'статус error записан в колонку «Статус»');
assert(String(last[META.length - 1]).indexOf('тестовая ошибка') > -1, 'текст ошибки записан в колонку «Ошибка»');

// ручной запуск из редактора (без аргумента e) не должен падать
let manual;
try { manual = JSON.parse(doPost()._s); } catch (err) { console.error('FAIL: doPost падает при ручном запуске:', err.message); process.exit(1); }
assert(manual.ok === true && typeof manual.hint === 'string', 'ручной запуск без запроса: понятная подсказка вместо TypeError');

console.log('\nВсе проверки пройдены.');
