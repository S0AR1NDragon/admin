/**
 * Самопроверка компактного приёмника Code-tiny.gs.
 * Запуск:  node apps-script/selftest-tiny.js
 */
const fs = require('fs');
const path = require('path');
const src = fs.readFileSync(path.join(__dirname, 'Code-tiny.gs'), 'utf8');

let store = { rows: [], frozen: false };
const sheet = {
  getLastRow: () => store.rows.length,
  getRange: (r, c, nr, nc) => ({
    getValues: () => { const o=[]; for (let i=0;i<nr;i++) o.push([(store.rows[r-1+i]||[])[c-1]]); return o; },
    setValues: (v) => v.forEach((row,i)=>{ store.rows[r-1+i]=row; }),
    setFontWeight() { return this; }
  }),
  appendRow: (v) => store.rows.push(v),
  setFrozenRows: () => { store.frozen = true; },
  setColumnWidth: () => {}
};
global.SpreadsheetApp = { getActiveSpreadsheet: () => ({ getSheetByName: () => null, insertSheet: () => sheet }) };
global.ContentService = {
  createTextOutput: (s) => ({ _s: s, setMimeType() { return this; } }),
  MimeType: { JSON: 'json' }
};
eval(src);
const secret = SECRET;

const post = (p) => JSON.parse(doPost({ postData: { contents: JSON.stringify(p) } })._s);
const assert = (c, m) => { if (!c) { console.error('FAIL:', m); process.exit(1); } console.log('ok  :', m); };

const row = {};
for (let i = 0; i < 23; i++) row['F' + i] = 'v' + i;
const values = Object.keys(row).map(k => row[k]);

assert(post({ secret: 'wrong', hostname: 'X', values }).ok === false, 'неверный секрет отклонён');

let r = post({ secret, employee: 'Балак', hostname: 'DESKTOP-BEQJOF8', row, values, details: {} });
assert(r.ok === true, 'первый POST принят');
assert(store.rows.length === 2, 'шапка + строка');
assert(store.rows[0].length === 5 + 23, 'шапка: 5 служебных + 23 поля = ' + store.rows[0].length);
assert(store.frozen === true, 'шапка закреплена');
assert(store.rows[1][2] === 'DESKTOP-BEQJOF8', 'хост в третьей колонке');
assert(store.rows[1][5] === 'v0' && store.rows[1][27] === 'v22', 'значения в правильном порядке');

r = post({ secret, employee: 'Балак', hostname: 'desktop-beqjof8', row, values });
assert(r.ok === true && r.updated === true, 'повторный POST с того же хоста (в другом регистре)');
assert(store.rows.length === 2, 'дубль не создан — строка обновлена');

r = post({ secret, employee: 'Белолюбский', hostname: 'DESKTOP-4IL0N8N', row, values });
assert(r.ok === true && store.rows.length === 3, 'новый ПК добавлен строкой');

// старый отправитель без values — порядок берётся из ключей row
r = post({ secret, employee: 'Старый', hostname: 'OLD-PC', row });
assert(r.ok === true && store.rows.length === 4, 'отправитель без values тоже принят');
assert(store.rows[3][5] === 'v0', 'порядок из ключей JSON сохранён');

assert(JSON.parse(doGet()._s).ok === true, 'doGet отвечает ok');
// ошибочный отчёт
post({ secret, employee: 'Сбойный', hostname: 'DESKTOP-ERR1', status: 'error', error: 'тестовая ошибка', row: {}, values: [] });
const errRow = store.rows[store.rows.length - 1];
assert(errRow[3] === 'error' && String(errRow[4]).indexOf('тестовая ошибка') > -1, 'статус и ошибка в отчёте (колонки 4 и 5)');

// ручной запуск из редактора (без аргумента e) не должен падать
let manual;
try { manual = JSON.parse(doPost()._s); } catch (err) { console.error('FAIL: doPost падает при ручном запуске:', err.message); process.exit(1); }
assert(manual.ok === true && typeof manual.hint === 'string', 'ручной запуск без запроса: понятная подсказка вместо TypeError');

console.log('\nВсе проверки пройдены.');
