import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../models/models.dart';

class CsvRow {
  CsvRow({
    required this.date,
    required this.type,
    required this.amount,
    required this.account,
    required this.toAccount,
    required this.category,
    required this.note,
  });
  final DateTime date;
  final TxType type;
  final double amount;
  final String account;
  final String toAccount;
  final String category;
  final String note;
}

/// Reads Arthiq's CSV export (and similar files with the same column names).
class CsvImport {
  /// Turns file bytes into text. Ivy Wallet saves UTF-16 with a byte-order mark;
  /// other apps use UTF-8.
  static String decode(Uint8List b) {
    if (b.length >= 2 && b[0] == 0xFE && b[1] == 0xFF) return _utf16(b, 2, true);
    if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) return _utf16(b, 2, false);
    final start = (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) ? 3 : 0;
    return utf8.decode(b.sublist(start), allowMalformed: true);
  }

  static String _utf16(Uint8List b, int from, bool bigEndian) {
    final units = <int>[];
    for (var i = from; i + 1 < b.length; i += 2) {
      units.add(bigEndian ? (b[i] << 8) | b[i + 1] : (b[i + 1] << 8) | b[i]);
    }
    return String.fromCharCodes(units);
  }

  /// Splits CSV text into rows, honouring quotes and doubled quotes.
  static List<List<String>> split(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        if (row.any((x) => x.isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        cell.write(c);
      }
    }
    row.add(cell.toString());
    if (row.any((x) => x.isNotEmpty)) rows.add(row);
    return rows;
  }

  static DateTime? _date(String v) {
    final s = v.trim();
    final iso = DateTime.tryParse(s.replaceFirst(' ', 'T'));
    if (iso != null) return iso;
    for (final f in ['dd/MM/yyyy HH:mm', 'dd/MM/yyyy', 'd MMM y', 'MM/dd/yyyy']) {
      try {
        return DateFormat(f).parseStrict(s);
      } catch (_) {}
    }
    return null;
  }

  static TxType? _type(String v) {
    switch (v.trim().toLowerCase()) {
      case 'expense':
      case 'debit':
      case 'spent':
        return TxType.expense;
      case 'income':
      case 'credit':
      case 'received':
        return TxType.income;
      case 'transfer':
        return TxType.transfer;
      case 'adjust':
      case 'adjustment':
        return TxType.adjust;
    }
    return null;
  }

  /// Rows that cannot be understood are skipped.
  static List<CsvRow> parse(String text, {String defaultCurrency = ''}) {
    final all = split(text.replaceFirst('﻿', ''));
    if (all.length < 2) return const [];
    final head = [for (final h in all.first) h.trim().toLowerCase()];
    int col(List<String> names) {
      for (final n in names) {
        final i = head.indexOf(n);
        if (i >= 0) return i;
      }
      return -1;
    }

    final cDate = col(['date']);
    final cType = col(['type']);
    final cAmt = col(['amount']);
    final cAcc = col(['account']);
    final cTo = col(['to account', 'to_account']);
    final cCat = col(['category']);
    final cNote = col(['note', 'notes', 'title', 'description']);
    final cDesc = col(['description']); // Ivy keeps a second text field
    final cTransfer = col(['transfer amount']); // Ivy: transfers carry their amount here
    if (cDate < 0 || cType < 0 || cAmt < 0) return const [];

    String at(List<String> r, int i) =>
        (i >= 0 && i < r.length) ? r[i].trim() : '';
    // Undo the apostrophe the exporter adds in front of "=", "+", "-", "@".
    String clean(String v) =>
        RegExp(r"^'[=+\-@]").hasMatch(v) ? v.substring(1) : v;

    final out = <CsvRow>[];
    for (final r in all.skip(1)) {
      final d = _date(at(r, cDate));
      final t = _type(at(r, cType));
      final rawAmt = double.tryParse(at(r, cAmt).replaceAll(',', ''));
      var a = t == TxType.adjust ? rawAmt : rawAmt?.abs();
      if (t == TxType.transfer && (a == null || a <= 0)) {
        a = double.tryParse(at(r, cTransfer).replaceAll(',', ''))?.abs();
      }
      if (d == null || t == null || a == null || a == 0 || (a < 0 && t != TxType.adjust)) continue;
      var note = clean(at(r, cNote));
      final desc = cDesc >= 0 && cDesc != cNote ? clean(at(r, cDesc)) : '';
      if (desc.isNotEmpty) note = note.isEmpty ? desc : '$note · $desc';
      out.add(CsvRow(
        date: d,
        type: t,
        amount: a,
        account: clean(at(r, cAcc)),
        toAccount: clean(at(r, cTo)),
        category: clean(at(r, cCat)),
        note: note,
      ));
      if (out.length >= 20000) break;
    }
    return out;
  }
}
