import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// A bank / UPI / card message turned into structured data.
/// The message body itself is never stored - only these fields.
class ParsedSms {
  final bool isIncome;
  final double amount;
  final String merchant;
  final String? last4;
  final String bank;
  final DateTime date;
  final String hash;
  final String categoryHint; // category *name*, resolved by AppState
  final bool confident; // merchant was really found in the message

  const ParsedSms({
    required this.isIncome,
    required this.amount,
    required this.merchant,
    required this.last4,
    required this.bank,
    required this.date,
    required this.hash,
    required this.categoryHint,
    required this.confident,
  });
}

/// Pure-Dart, offline parser tuned for Indian bank, card and UPI alerts.
/// Patterns are plain strings so they can be reviewed and tested easily.
class SmsParser {
  // ───────────── patterns ─────────────

  static const _pSkip =
      r'\b(?:otp|one[\s-]?time|do not share|failed|declined|unsuccessful|insufficient|reversed|will be debited|will be credited|is due|min(?:imum)? (?:amount )?due|total due|due (?:on|by|date)|statement|bill (?:of|for|generated)|reminder|mandate|autopay|e-?nach|requested|collect request|pre-?approved|loan offer|apply now|offer|click|http|www\.)';

  static const _pCardPay = r'\bpayment\b[^.]{0,60}\breceived\b';

  static const _pDebit =
      r'\b(?:debited|dr|spent|paid|payment of|purchase|withdrawn|withdrawal|sent|txn of|transaction of|trf to|transferred to|(?:used|swiped) (?:for|at|on))\b';

  static const _pCredit = r'\b(?:credited|received|deposited|refunded|refund|cr)\b';

  static const _pAmountA = r'(?:\b(?:rs\.?|inr)|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)';

  static const _pAmountB =
      r'\b(?:debited|credited|withdrawn|spent|paid|sent|received)\s+(?:(?:by|with|for|of)\s+)?(?:(?:rs\.?|inr|₹)\s*)?([0-9][0-9,]*(?:\.[0-9]{1,2})?)';

  // Bounded repeats ({0,12}) keep this linear-ish on hostile input.
  static const _pLast4 =
      r'(?:a\/c|acct?|account|card|\bac)\b[\sxX*#•.:\-]{0,12}(?:(?:no|number)\b\.?)?[\sxX*#•.:\-]{0,12}(?:ending(?:\s+(?:with|in))?)?[\sxX*#•.:\-]{0,12}(\d{4})(?!\d)';

  /// Real bank alerts are short. Anything longer is skipped so a crafted
  /// message can never stall the scan.
  static const _maxLen = 600;

  static const _pMasked = r'[xX*]{2,}(\d{4})(?!\d)';

  // Merchant extraction, tried in order. Each captures group 1.
  static const _mDebit = [
    r'\b(?:paid|sent|transferred|trf|transfer)\s+to\s+(?:vpa\s+)?([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
    r'\b(?:at|towards|merchant)\s+([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
    r'\bto\s+(?:vpa\s+)?([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
    r'\binfo[:\-\s]+([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
  ];

  static const _mCredit = [
    r'\b(?:from|by)\s+(?:vpa\s+)?([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
    r'\binfo[:\-\s]+([A-Za-z0-9&@_ ]{2,40}?)(?=\s+(?:on|ref|refno|upi|via|using|txn|utr|from|avl|avail|bal|a\/c|ac|acct|card|dated|date|if|not|call|clear|total|for|is|has|was|thru|through)\b|[.,;(\-]|$)',
  ];

  static final _reSkip = RegExp(_pSkip, caseSensitive: false);
  static final _reCardPay = RegExp(_pCardPay, caseSensitive: false);
  static final _reDebit = RegExp(_pDebit, caseSensitive: false);
  static final _reCredit = RegExp(_pCredit, caseSensitive: false);
  static final _reAmountA = RegExp(_pAmountA, caseSensitive: false);
  static final _reAmountB = RegExp(_pAmountB, caseSensitive: false);
  static final _reLast4 = RegExp(_pLast4, caseSensitive: false);
  static final _reMasked = RegExp(_pMasked);
  static final _reBalCtx = RegExp(
      r'(?:bal|balance|limit|avl|avail|available|outstanding|due)\W*$');
  static final _reMerchDebit =
      _mDebit.map((p) => RegExp(p, caseSensitive: false)).toList();
  static final _reMerchCredit =
      _mCredit.map((p) => RegExp(p, caseSensitive: false)).toList();

  // ───────────── public API ─────────────

  static ParsedSms? parse({
    required String sender,
    required String body,
    required DateTime date,
  }) {
    if (!isServiceSender(sender)) return null;
    final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length < 15 || text.length > _maxLen) return null;
    final lower = text.toLowerCase();

    if (_reSkip.hasMatch(text)) return null;
    if (_reCardPay.hasMatch(text) && lower.contains('card')) return null;

    final dm = _reDebit.firstMatch(text);
    final cm = _reCredit.firstMatch(text);
    if (dm == null && cm == null) return null;
    final income = dm == null ? true : (cm == null ? false : cm.start < dm.start);

    final amount = _amount(text);
    if (amount == null) return null;

    final last4 =
        _reLast4.firstMatch(text)?.group(1) ?? _reMasked.firstMatch(text)?.group(1);
    final bank = bankFor(sender);

    // Keyword matches (salary, interest, ATM...) beat regex guesses.
    var merchant = _fallbackMerchant(lower, income) ?? _merchant(text, income);
    final confident = merchant != null;
    merchant ??= income ? '$bank credit' : '$bank debit';

    final hash = sha1
        .convert(utf8.encode('$sender|${date.millisecondsSinceEpoch}|$text'))
        .toString();

    return ParsedSms(
      isIncome: income,
      amount: amount,
      merchant: merchant,
      last4: last4,
      bank: bank,
      date: date,
      hash: hash,
      categoryHint: suggestCategory(merchant, income, lower),
      confident: confident,
    );
  }

  /// Bank and service alerts come from alphanumeric headers like VM-HDFCBK.
  /// Plain phone numbers are personal chats and are ignored.
  static bool isServiceSender(String sender) {
    final t = sender.trim();
    if (t.isEmpty) return false;
    if (RegExp(r'^\+?[0-9\s\-]+$').hasMatch(t)) return false;
    return RegExp(r'[A-Za-z]').hasMatch(t);
  }

  static String bankFor(String sender) {
    final code = sender.toUpperCase().split('-').last;
    const map = <String, String>{
      'HDFC': 'HDFC Bank',
      'ICICI': 'ICICI Bank',
      'SBI': 'SBI',
      'AXIS': 'Axis Bank',
      'KOTAK': 'Kotak',
      'PNB': 'PNB',
      'BARODA': 'Bank of Baroda',
      'BOB': 'Bank of Baroda',
      'CANBNK': 'Canara Bank',
      'CANARA': 'Canara Bank',
      'IDFC': 'IDFC FIRST',
      'YESB': 'Yes Bank',
      'INDUS': 'IndusInd',
      'UNION': 'Union Bank',
      'PAYTM': 'Paytm',
      'PHONEPE': 'PhonePe',
      'AMAZON': 'Amazon Pay',
      'SCB': 'Standard Chartered',
      'HSBC': 'HSBC',
      'AUBANK': 'AU Bank',
      'FEDBNK': 'Federal Bank',
      'RBL': 'RBL Bank',
      'IDBI': 'IDBI',
      'BOI': 'Bank of India',
      'IOB': 'Indian Overseas Bank',
      'DBS': 'DBS',
    };
    for (final e in map.entries) {
      if (code.contains(e.key)) return e.value;
    }
    return code.isEmpty ? 'Bank' : code;
  }

  // ───────────── internals ─────────────

  static double? _amount(String t) {
    for (final re in [_reAmountA, _reAmountB]) {
      for (final m in re.allMatches(t)) {
        final from = max(0, m.start - 32);
        final before = t.substring(from, m.start).toLowerCase();
        if (_reBalCtx.hasMatch(before)) continue;
        final v = double.tryParse(m.group(1)!.replaceAll(',', ''));
        if (v != null && v > 0 && v < 100000000) return v;
      }
    }
    return null;
  }

  static String? _merchant(String text, bool income) {
    final list = income ? _reMerchCredit : _reMerchDebit;
    for (final re in list) {
      for (final m in re.allMatches(text)) {
        final c = _clean(m.group(1) ?? '');
        if (c != null) return c;
      }
    }
    return null;
  }

  static String? _clean(String raw) {
    var m = raw.trim();
    if (m.contains('@')) m = m.split('@').first;
    m = m.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    m = m
        .replaceAll(
            RegExp(r'\b(?:pvt|ltd|limited|private)\b\.?', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (m.length < 2) return null;
    if (RegExp(r'^[0-9 ]+$').hasMatch(m)) return null;
    final l = m.toLowerCase();
    if (l.startsWith('your') || l.startsWith('you ')) return null;
    if (const {'you', 'a/c', 'ac', 'account', 'bank', 'the', 'me', 'self', 'vpa'}
        .contains(l)) {
      return null;
    }
    return _titleCase(m);
  }

  static const _acronyms = {
    'KFC', 'LIC', 'PNB', 'SBI', 'HDFC', 'ICICI', 'ATM', 'UPI', 'IRCTC',
    'BPCL', 'HPCL', 'IOCL', 'PVR', 'OYO', 'DTH', 'NEFT', 'IMPS',
  };

  static String _titleCase(String s) => s.split(' ').map((w) {
        if (w.isEmpty) return w;
        if (_acronyms.contains(w.toUpperCase())) return w.toUpperCase();
        return w[0].toUpperCase() + w.substring(1).toLowerCase();
      }).join(' ');

  static String? _fallbackMerchant(String lower, bool income) {
    if (income) {
      if (lower.contains('salary')) return 'Salary';
      if (lower.contains('interest')) return 'Interest';
      if (lower.contains('refund')) return 'Refund';
      if (lower.contains('cashback')) return 'Cashback';
      if (lower.contains('dividend')) return 'Dividend';
    } else if (lower.contains('atm') && lower.contains('withdraw')) {
      return 'ATM withdrawal';
    }
    return null;
  }

  // ───────────── categorisation ─────────────

  static const _keywords = <String, List<String>>{
    'Food & Dining': [
      'swiggy', 'zomato', 'dominos', 'domino', 'mcdonald', 'kfc', 'pizza',
      'burger', 'starbucks', 'cafe', 'restaurant', 'biryani', 'bakery',
      'dunkin', 'chai', 'haldiram', 'eatfit',
    ],
    'Groceries': [
      'bigbasket', 'blinkit', 'zepto', 'dmart', 'grofers', 'instamart',
      'jiomart', 'reliance fresh', 'supermarket', 'kirana', 'more retail',
    ],
    'Transport': [
      'uber', 'ola', 'rapido', 'irctc', 'redbus', 'metro', 'fastag', 'namma',
      'railway',
    ],
    'Fuel': ['petrol', 'hpcl', 'bpcl', 'iocl', 'indian oil', 'shell', 'fuel'],
    'Shopping': [
      'amazon', 'flipkart', 'myntra', 'ajio', 'meesho', 'nykaa', 'decathlon',
      'zara', 'croma', 'reliance digital',
    ],
    'Bills': [
      'electricity', 'bescom', 'tneb', 'tsspdcl', 'tata power', 'airtel',
      'jio', 'vodafone', 'bsnl', 'broadband', 'fibernet', 'recharge', 'dth',
      'tatasky', 'postpaid', 'insurance', 'lic',
    ],
    'Subscriptions': [
      'netflix', 'spotify', 'hotstar', 'disney', 'youtube', 'prime video',
      'apple', 'google play', 'icloud', 'zee5', 'sonyliv', 'audible',
      'linkedin', 'canva', 'openai', 'chatgpt',
    ],
    'Entertainment': ['bookmyshow', 'pvr', 'inox', 'steam', 'playstation'],
    'Health': [
      'pharmacy', 'apollo', 'medplus', '1mg', 'pharmeasy', 'hospital',
      'clinic', 'diagnostic', 'dental', 'netmeds',
    ],
    'Rent': ['rent', 'landlord', 'nobroker'],
    'Travel': [
      'makemytrip', 'goibibo', 'indigo', 'air india', 'vistara', 'oyo',
      'airbnb', 'cleartrip', 'yatra', 'ixigo',
    ],
    'Education': [
      'udemy', 'coursera', 'byju', 'unacademy', 'school', 'college',
      'tuition', 'exam',
    ],
  };

  static final _keywordRegex = {
    for (final e in _keywords.entries)
      e.key: RegExp(r'\b(?:' + e.value.map(RegExp.escape).join('|') + r')\b',
          caseSensitive: false),
  };

  /// Returns a category *name* ("Other" when nothing matches).
  static String suggestCategory(String merchant, bool income, String lowerBody) {
    if (income) {
      final m = merchant.toLowerCase();
      if (m == 'salary' || lowerBody.contains('salary')) return 'Salary';
      if (m == 'interest' || lowerBody.contains('interest')) return 'Interest';
      return 'Other';
    }
    for (final e in _keywordRegex.entries) {
      if (e.value.hasMatch(merchant)) return e.key;
    }
    return 'Other';
  }
}
