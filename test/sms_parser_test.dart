import 'package:arthiq/services/sms_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// Run with: flutter test
/// These cases were checked against the exact same patterns during development.
void main() {
  final d = DateTime(2026, 12, 7, 10, 30);

  ParsedSms? parse(String sender, String body) =>
      SmsParser.parse(sender: sender, body: body, date: d);

  void expects(
    String name,
    String sender,
    String body, {
    required bool income,
    required double amount,
    required String merchant,
    String? last4,
    String? category,
  }) {
    test(name, () {
      final p = parse(sender, body);
      expect(p, isNotNull);
      expect(p!.isIncome, income);
      expect(p.amount, amount);
      expect(p.merchant, merchant);
      if (last4 != null) expect(p.last4, last4);
      if (category != null) expect(p.categoryHint, category);
    });
  }

  void rejects(String name, String sender, String body) {
    test(name, () => expect(parse(sender, body), isNull));
  }

  group('detects transactions', () {
    expects('HDFC UPI debit', 'VM-HDFCBK',
        'Sent Rs.450.00 From HDFC Bank A/C *1234 To SWIGGY On 07/12/26 Ref 123456789012 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808',
        income: false, amount: 450, merchant: 'Swiggy', last4: '1234', category: 'Food & Dining');

    expects('SBI UPI debit without Rs', 'AD-SBIUPI',
        'Dear UPI user A/C X1234 debited by 250.0 on date 07Dec26 trf to RAMESH KUMAR Refno 123456789012. If not u? call 1800111109. -SBI',
        income: false, amount: 250, merchant: 'Ramesh Kumar', last4: '1234');

    expects('ICICI card spend ignores available limit', 'AX-ICICIB',
        'Rs 1,299.00 spent on ICICI Bank Card XX4321 on 07-Dec-26 at AMAZON PAY INDIA. Avl Limit: Rs 1,20,000.00. If not you, call 18002662',
        income: false, amount: 1299, merchant: 'Amazon Pay India', last4: '4321', category: 'Shopping');

    expects('salary credit', 'VM-AXISBK',
        'INR 52,000.00 credited to A/c no. XX5678 on 01-12-26 by NEFT-TCS LIMITED SALARY. Avl Bal INR 60,000.00',
        income: true, amount: 52000, merchant: 'Salary', last4: '5678', category: 'Salary');

    expects('UPI credit from VPA', 'VK-HDFCBK',
        'Credited Rs. 1500.00 to A/c XX1234 on 07-12-26 from VPA rahul@oksbi (UPI 123456789012)',
        income: true, amount: 1500, merchant: 'Rahul', last4: '1234');

    expects('Paytm wallet payment', 'VM-PAYTMB',
        'Paid Rs.120 to Chai Point from Paytm Balance. Updated Balance Rs 800',
        income: false, amount: 120, merchant: 'Chai Point', category: 'Food & Dining');

    expects('UPI debit to VPA', 'VM-HDFCBK',
        'Rs.89.00 debited from a/c **5555** on 07-12-26 to VPA zomato@icici (UPI Ref No 98765)',
        income: false, amount: 89, merchant: 'Zomato', last4: '5555', category: 'Food & Dining');

    expects('card txn at merchant', 'AX-HDFCBK',
        'Txn of INR 2,350.00 done on HDFC Bank Card x7890 at BIGBASKET on 2026-12-07.',
        income: false, amount: 2350, merchant: 'Bigbasket', last4: '7890', category: 'Groceries');

    expects('ATM withdrawal', 'VM-SBIINB',
        'Rs.5000 withdrawn from ATM on 07-12-26 using card xx9999. Avl Bal Rs.10000',
        income: false, amount: 5000, merchant: 'ATM withdrawal', last4: '9999');

    expects('salary towards', 'VM-HDFCBK',
        'Your a/c XXXX1234 is credited with Rs.75000.00 on 01-Dec-26 towards salary',
        income: true, amount: 75000, merchant: 'Salary', last4: '1234');

    expects('interest credit', 'VM-HDFCBK',
        'Rs 123.45 credited to a/c XX1234 as interest for the quarter',
        income: true, amount: 123.45, merchant: 'Interest', category: 'Interest');

    expects('PhonePe sent', 'PHONEPE', 'Rs 500 sent to Mom via PhonePe on 07-12-26',
        income: false, amount: 500, merchant: 'Mom');
  });

  group('ignores noise', () {
    rejects('OTP', 'VM-HDFCBK',
        '123456 is your OTP for txn of Rs.500 at AMAZON. Do not share with anyone.');
    rejects('failed payment', 'VM-HDFCBK',
        'Your UPI transaction of Rs.500 to X failed. Amount will be refunded to your account.');
    rejects('card bill reminder', 'VM-HDFCBK',
        'Your credit card bill of Rs.5000 is due on 10-Dec. Min due Rs 250. Pay now to avoid charges.');
    rejects('upcoming mandate', 'VM-HDFCBK',
        'Rs 199 will be debited on 10-Dec-26 for Netflix mandate from your a/c XX1234');
    rejects('personal number', '+919876543210',
        'hey i paid 500 and my account was debited for dinner yesterday');
    rejects('card bill payment received', 'VM-HDFCBK',
        'Payment of Rs 5,000 received on your HDFC Bank Credit Card XX4321. Thank you');
    rejects('loan promo', 'AD-HDFCBK',
        'Pre-approved loan of Rs 5,00,000 for you. Apply now and get instant approval');
    rejects('balance only', 'VM-HDFCBK',
        'Avl Bal in a/c XX1234 is Rs.5000.00 as on 07-Dec-26. Thank you for banking with us');
    rejects('link message', 'AD-SHOP',
        'Your order is paid. Track it at http://shop.example/track/123456');
  });

  test('same message always gets the same hash (no duplicates)', () {
    const body = 'Rs.100 debited from a/c XX1234 to VPA a@ybl (UPI Ref 1)';
    final a = parse('VM-HDFCBK', body)!;
    final b = parse('VM-HDFCBK', body)!;
    expect(a.hash, b.hash);
  });
}
