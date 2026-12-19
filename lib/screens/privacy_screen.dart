import 'package:flutter/material.dart' hide Text;

import '../config.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// The privacy policy, shown inside the app (no website needed).
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = <List<String>>[
    [
      'What stays on your phone',
      'Your accounts, transactions, budgets, loans, assets, notes and the private vault are stored only on this phone. There are no ads, no analytics tools and no sign-up.',
    ],
    [
      'What we receive when you install or update',
      'When you first open Arthiq after setup, and again after each update, it tells our server a random install ID, the app version, your Android version and phone model, the name and age you entered at setup (if any), and an approximate city looked up from your internet address through a public lookup service. We use this only to count installs and see which versions are in use. We never receive your transactions, balances, notes, messages or vault.',
    ],
    [
      'Text messages (SMS)',
      kSmsEnabled
          ? 'If you turn on SMS tracking, Arthiq reads bank and UPI messages on your phone to suggest transactions. Messages are read and discarded on the phone. Only the amount, merchant, date, bank and last 4 digits of the account are saved, and nothing is uploaded. Some builds of Arthiq do not include this feature.'
          : 'Arthiq does not read your text messages. You add every entry yourself.',
    ],
    [
      'Google Drive backup',
      'If you turn it on, a copy of your data is saved in a hidden folder of your own Google Drive. It is not sent to us. Your private vault is included, still encrypted, and only your vault PIN can open it.',
    ],
    [
      'Live prices and exchange rates',
      'When you open Assets or Exchange rates, Arthiq asks public websites for gold, silver, share and currency prices. Like any website, they can see your internet address, but they receive nothing about your money.',
    ],
    [
      'Updates',
      'Check for updates downloads the new version from our server and asks Android to install it.',
    ],
    [
      'App lock and private vault',
      'Fingerprint and PIN checks happen on your phone. The vault PIN is never stored or sent. If you forget it, the vault cannot be recovered.',
    ],
    [
      'Your choices',
      kSmsEnabled
          ? 'You can erase all data in Settings, turn off Drive backup and SMS tracking at any time, and uninstall Arthiq to remove everything from the phone. To ask us to delete your install record, send us an email.'
          : 'You can erase all data in Settings, turn off Drive backup at any time, and uninstall Arthiq to remove everything from the phone. To ask us to delete your install record, send us an email.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Privacy policy', style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Text(
              'Arthiq keeps your money records on your phone. This page explains the few things that leave it.',
              style: TextStyle(color: t.muted, height: 1.45)),
          const SizedBox(height: 16),
          for (final s in _sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AuCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s[0], style: AppText.display(19)),
                    const SizedBox(height: 8),
                    Text(s[1], style: const TextStyle(height: 1.5)),
                  ],
                ),
              ),
            ),
          AuCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Contact', style: AppText.display(19)),
                const SizedBox(height: 8),
                Text('Dharma Web Services, Hyderabad, India',
                    style: const TextStyle(height: 1.5)),
                const SizedBox(height: 4),
                SelectableText(kSupportEmail,
                    style: TextStyle(color: t.gold, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
