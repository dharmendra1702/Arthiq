import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../services/vault.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'tx.dart';

/// A backup can carry the private vault. It is still the encrypted file, so
/// only the vault PIN you had when it was backed up opens it. Skipping keeps
/// the vault that is on this phone now.
Future<void> offerVaultRestore(BuildContext context, Uint8List vault) async {
  final pin = TextEditingController();
  String? error;
  var busy = false;
  final restored = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (bctx, setS) => AlertDialog(
        title: const Text('Restore your private vault?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This backup also holds your private vault. Enter the vault PIN you had when it was backed up.',
              style: TextStyle(color: bctx.t.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: pin,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: VaultService.maxPinLength,
              decoration: InputDecoration(
                hintText: tr('Vault PIN'),
                counterText: '',
                errorText: error == null ? null : tr(error!),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(dialogContext, false),
            child: const Text('Skip'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    setS(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await VaultService.restoreBytes(vault, pin.text);
                      VaultService.lock(); // the vault opens only when asked
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, true);
                      }
                    } on VaultException {
                      setS(() {
                        busy = false;
                        error = 'That PIN does not open this backup.';
                      });
                    } catch (_) {
                      setS(() {
                        busy = false;
                        error = 'Could not restore the vault.';
                      });
                    }
                  },
            child: Text('Restore', style: TextStyle(color: bctx.t.gold)),
          ),
        ],
      ),
    ),
  );
  pin.dispose();
  if (restored == true && context.mounted) toast(context, 'Vault restored');
}
