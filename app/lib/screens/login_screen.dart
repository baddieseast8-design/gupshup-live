import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController(text: '+92');
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) toast(context, e.toString());
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 60),
            const Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Gupshup', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800)),
                TextSpan(text: ' Live', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: AppColors.coral)),
              ]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text('Voice rooms, dost aur gupshup', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 48),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              enabled: !_codeSent,
              decoration: const InputDecoration(labelText: 'Phone number', hintText: '+923001234567'),
            ),
            if (_codeSent) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: '6 digit code', counterText: ''),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        if (!_codeSent) {
                          final dev = await s.sendOtp(_phone.text.trim());
                          setState(() => _codeSent = true);
                          if (dev && mounted) toast(context, 'Test mode: code 123456 hai');
                        } else {
                          await s.verifyOtp(_phone.text.trim(), _code.text.trim());
                        }
                      }),
              child: Text(_codeSent ? 'Login' : 'Code bhejein'),
            ),
            if (_codeSent)
              TextButton(onPressed: () => setState(() => _codeSent = false), child: const Text('Number badlein')),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : () => _run(s.guestLogin),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),
              child: const Text('Guest ke taur par dekhein'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: Text(apiUrl.isEmpty ? 'Server address likhein' : 'Server: $apiUrl', overflow: TextOverflow.ellipsis),
              onPressed: () async {
                final t = TextEditingController(text: apiUrl);
                final v = await showDialog<String>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Server address'),
                    content: TextField(controller: t, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'https://gupshup-live-api.onrender.com')),
                    actions: [FilledButton(onPressed: () => Navigator.pop(c, t.text), child: const Text('Save'))],
                  ),
                );
                if (v != null) {
                  await saveApiUrl(v);
                  setState(() {});
                }
              },
            ),
            const SizedBox(height: 16),
            const Text('Login karke aap Terms aur Privacy Policy se mutafiq hain.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}
