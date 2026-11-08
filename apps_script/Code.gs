/**
 * DuitKu — Google Apps Script sync endpoint (dua arah).
 *
 * Cara pakai singkat:
 * 1. Buka Spreadsheet > Extensions > Apps Script.
 * 2. Tempel isi file ini ke Code.gs (ganti kode lama).
 * 3. Deploy > New deployment > Web app.
 *    - Execute as: Me
 *    - Who has access: Anyone
 * 4. Salin URL /exec ke kGoogleAppsScriptUrl di aplikasi.
 *
 * Sheet boleh berisi data manual. Script mencocokkan kolom lewat nama header
 * (mendukung istilah Indonesia/Inggris) dan otomatis menambahkan kolom UUID
 * agar data manual ikut tersinkron tanpa input ulang.
 */

const SHEET_NAME = 'Sheet1';
// Kosongkan jika script terikat langsung ke Spreadsheet.
const SPREADSHEET_ID = '';

const CANONICAL = [
  'uuid',
  'type',
  'amount',
  'category',
  'note',
  'date',
  'createdAt',
  'updatedAt',
];

const ALIASES = {
  uuid: ['uuid', 'id', 'idtransaksi', 'transactionid'],
  type: ['type', 'tipe', 'jenis', 'jenistransaksi'],
  amount: ['amount', 'jumlah', 'nominal', 'total', 'nilai'],
  income: ['pemasukan', 'income', 'masuk', 'kredit', 'pendapatan'],
  expense: ['pengeluaran', 'expense', 'keluar', 'debit', 'belanja'],
  category: ['category', 'kategori'],
  note: ['note', 'catatan', 'keterangan', 'deskripsi', 'description'],
  date: ['date', 'tanggal', 'tgl'],
  createdAt: ['createdat', 'dibuat', 'created'],
  updatedAt: ['updatedat', 'diubah', 'updated'],
};

function doGet(e) {
  try {
    const action = e && e.parameter
      ? String(e.parameter.action || 'pull').toLowerCase()
      : 'pull';
    if (action === 'pull' || action === 'get' || action === 'list') {
      return json_({ ok: true, data: getRecords_(getSheet_()) });
    }
    return json_({ ok: true, message: 'DuitKu sync endpoint aktif' });
  } catch (err) {
    return json_({ ok: false, error: String(err) });
  }
}

function doPost(e) {
  const lock = LockService.getScriptLock();
  try {
    lock.waitLock(30000);
    const body = e && e.postData && e.postData.contents
      ? JSON.parse(e.postData.contents)
      : {};
    const action = String(body.action || 'upsert').toLowerCase();
    const sheet = getSheet_();

    if (action === 'delete') {
      return json_({
        ok: true,
        deleted: deleteByUuid_(sheet, body.uuid),
      });
    }
    if (action === 'pull' || action === 'get' || action === 'list') {
      return json_({ ok: true, data: getRecords_(sheet) });
    }
    return json_(upsert_(sheet, body));
  } catch (err) {
    return json_({ ok: false, error: String(err) });
  } finally {
    try {
      lock.releaseLock();
    } catch (_) {
      // abaikan
    }
  }
}

function getSpreadsheet_() {
  const active = SpreadsheetApp.getActiveSpreadsheet();
  if (active) return active;
  if (SPREADSHEET_ID) return SpreadsheetApp.openById(SPREADSHEET_ID);
  throw new Error('Spreadsheet tidak ditemukan. Isi SPREADSHEET_ID.');
}

function getSheet_() {
  const ss = getSpreadsheet_();
  let sheet = ss.getSheetByName(SHEET_NAME);
  if (!sheet) {
    sheet = ss.getSheets()[0];
    if (!sheet) sheet = ss.insertSheet(SHEET_NAME);
  }
  return sheet;
}

function normalize_(value) {
  return String(value === null || value === undefined ? '' : value)
    .toLowerCase()
    .replace(/[\s_\-]+/g, '');
}

function resolveIndex_(headerNorm, field) {
  const aliases = ALIASES[field] || [];
  for (let i = 0; i < headerNorm.length; i++) {
    if (aliases.indexOf(headerNorm[i]) !== -1) return i;
  }
  return -1;
}

function getHeaderInfo_(sheet) {
  const lastCol = Math.max(sheet.getLastColumn(), 1);
  let header = sheet
    .getRange(1, 1, 1, lastCol)
    .getValues()[0]
    .map(function (value) {
      return String(value === null || value === undefined ? '' : value).trim();
    });

  if (header.every(function (value) { return !value; })) {
    header = CANONICAL.slice();
    sheet.getRange(1, 1, 1, header.length).setValues([header]);
  }

  const norm = header.map(normalize_);
  const map = {};
  Object.keys(ALIASES).forEach(function (field) {
    map[field] = resolveIndex_(norm, field);
  });
  return { header: header, map: map };
}

function ensureCanonicalForPush_(header, map) {
  let changed = false;
  CANONICAL.forEach(function (field) {
    if (map[field] === undefined || map[field] === -1) {
      map[field] = header.length;
      header.push(field);
      changed = true;
    }
  });
  return changed;
}

function getRecords_(sheet) {
  const info = getHeaderInfo_(sheet);
  const header = info.header;
  const map = info.map;

  // UUID wajib ada agar sync tidak menduplikasi data.
  let headerChanged = false;
  if (map.uuid === -1) {
    map.uuid = header.length;
    header.push('uuid');
    headerChanged = true;
  }
  if (headerChanged) {
    sheet.getRange(1, 1, 1, header.length).setValues([header]);
  }

  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];

  const rows = sheet
    .getRange(2, 1, lastRow - 1, header.length)
    .getValues();

  const records = [];
  const uuidColumn = [];
  let uuidChanged = false;

  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const isBlank = row.every(function (cell) {
      return cell === '' || cell === null || cell === undefined;
    });
    if (isBlank) {
      uuidColumn.push(['']);
      continue;
    }

    let uuid = String(row[map.uuid] || '').trim();
    if (!uuid) {
      uuid = Utilities.getUuid();
      uuidChanged = true;
    }
    uuidColumn.push([uuid]);

    const rawType = map.type !== -1 ? row[map.type] : '';
    const rawAmount = map.amount !== -1 ? row[map.amount] : '';
    const rawIncome = map.income !== -1 ? row[map.income] : '';
    const rawExpense = map.expense !== -1 ? row[map.expense] : '';

    const amountValue = parseAmount_(rawAmount);
    const incomeValue = parseAmount_(rawIncome);
    const expenseValue = parseAmount_(rawExpense);

    let type = 'expense';
    let amount = 0;
    if (incomeValue > 0 && expenseValue <= 0) {
      type = 'income';
      amount = incomeValue;
    } else if (expenseValue > 0 && incomeValue <= 0) {
      type = 'expense';
      amount = expenseValue;
    } else if (String(rawType).trim() !== '' || amountValue !== 0) {
      type = parseType_(rawType);
      amount = Math.abs(amountValue);
    } else if (incomeValue > 0) {
      type = 'income';
      amount = incomeValue;
    } else if (expenseValue > 0) {
      type = 'expense';
      amount = expenseValue;
    }

    const date =
      toLocalIso_(map.date !== -1 ? row[map.date] : '') || nowLocalIso_();
    const createdAt =
      toLocalIso_(map.createdAt !== -1 ? row[map.createdAt] : '') || date;
    const updatedAt =
      toLocalIso_(map.updatedAt !== -1 ? row[map.updatedAt] : '') || date;

    records.push({
      uuid: uuid,
      type: type,
      amount: amount,
      category:
        map.category !== -1 ? String(row[map.category] || '').trim() : '',
      note: map.note !== -1 ? String(row[map.note] || '').trim() : '',
      date: date,
      createdAt: createdAt,
      updatedAt: updatedAt,
    });
  }

  if (uuidChanged) {
    sheet
      .getRange(2, map.uuid + 1, uuidColumn.length, 1)
      .setValues(uuidColumn);
  }
  return records;
}

function upsert_(sheet, body) {
  const info = getHeaderInfo_(sheet);
  const header = info.header;
  const map = info.map;

  if (ensureCanonicalForPush_(header, map)) {
    sheet.getRange(1, 1, 1, header.length).setValues([header]);
  }

  const uuid = String(body.uuid || '').trim() || Utilities.getUuid();
  const now = nowLocalIso_();
  const values = {
    uuid: uuid,
    type: parseType_(body.type),
    amount: parseAmount_(body.amount),
    category: String(body.category || '').trim(),
    note: String(body.note || ''),
    date: toLocalIso_(body.date) || now,
    createdAt: toLocalIso_(body.createdAt) || now,
    updatedAt: toLocalIso_(body.updatedAt) || now,
  };

  const lastRow = sheet.getLastRow();
  let targetRow = -1;
  if (lastRow >= 2) {
    const uuids = sheet
      .getRange(2, map.uuid + 1, lastRow - 1, 1)
      .getValues();
    for (let i = 0; i < uuids.length; i++) {
      if (String(uuids[i][0]).trim() === uuid) {
        targetRow = i + 2;
        break;
      }
    }
  }
  if (targetRow === -1) targetRow = Math.max(lastRow + 1, 2);

  const row = new Array(header.length).fill('');
  CANONICAL.forEach(function (field) {
    row[map[field]] = values[field];
  });
  sheet.getRange(targetRow, 1, 1, header.length).setValues([row]);

  return { ok: true, uuid: uuid, row: targetRow };
}

function deleteByUuid_(sheet, uuid) {
  const target = String(uuid || '').trim();
  if (!target) return false;

  const info = getHeaderInfo_(sheet);
  if (info.map.uuid === -1) return false;

  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return false;

  const uuids = sheet
    .getRange(2, info.map.uuid + 1, lastRow - 1, 1)
    .getValues();
  for (let i = uuids.length - 1; i >= 0; i--) {
    if (String(uuids[i][0]).trim() === target) {
      sheet.deleteRow(i + 2);
      return true;
    }
  }
  return false;
}

function parseType_(value) {
  const text = normalize_(value);
  if (!text) return 'expense';
  if (
    text.indexOf('income') !== -1 ||
    text.indexOf('masuk') !== -1 ||
    text.indexOf('pemasukan') !== -1 ||
    text.indexOf('kredit') !== -1 ||
    text.indexOf('pendapatan') !== -1
  ) {
    return 'income';
  }
  return 'expense';
}

function parseAmount_(value) {
  if (typeof value === 'number') return value;
  if (value === null || value === undefined || value === '') return 0;

  let text = String(value).replace(/[^\d,.\-]/g, '');
  if (!text) return 0;

  if (text.indexOf(',') !== -1 && text.indexOf('.') !== -1) {
    text = text.replace(/\./g, '').replace(/,/g, '.');
  } else if (text.indexOf(',') !== -1) {
    const parts = text.split(',');
    if (parts.length === 2 && parts[1].length <= 2) {
      text = parts[0] + '.' + parts[1];
    } else {
      text = text.replace(/,/g, '');
    }
  } else if (text.indexOf('.') !== -1) {
    const parts = text.split('.');
    if (parts.length > 2 || (parts.length === 2 && parts[1].length === 3)) {
      text = text.replace(/\./g, '');
    }
  }

  const number = parseFloat(text);
  return isNaN(number) ? 0 : number;
}

function toDate_(value) {
  if (value instanceof Date && !isNaN(value.getTime())) return value;
  if (typeof value === 'number') {
    const fromNumber = new Date(value);
    return isNaN(fromNumber.getTime()) ? null : fromNumber;
  }

  const text = String(value === null || value === undefined ? '' : value).trim();
  if (!text) return null;

  if (/^\d{4}-\d{2}-\d{2}/.test(text)) {
    const iso = new Date(text);
    if (!isNaN(iso.getTime())) return iso;
  }

  const match = text.match(/^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{2,4})$/);
  if (match) {
    let year = parseInt(match[3], 10);
    if (year < 100) year += 2000;
    const parsed = new Date(
      year,
      parseInt(match[2], 10) - 1,
      parseInt(match[1], 10)
    );
    if (!isNaN(parsed.getTime())) return parsed;
  }

  const fallback = new Date(text);
  return isNaN(fallback.getTime()) ? null : fallback;
}

function toLocalIso_(value) {
  const date = toDate_(value);
  if (!date) return '';
  return Utilities.formatDate(
    date,
    Session.getScriptTimeZone(),
    "yyyy-MM-dd'T'HH:mm:ss"
  );
}

function nowLocalIso_() {
  return Utilities.formatDate(
    new Date(),
    Session.getScriptTimeZone(),
    "yyyy-MM-dd'T'HH:mm:ss"
  );
}

function json_(payload) {
  return ContentService.createTextOutput(JSON.stringify(payload)).setMimeType(
    ContentService.MimeType.JSON
  );
}
