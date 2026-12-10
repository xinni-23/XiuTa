import 'package:flutter/material.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/profile_page.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';

class AdminProfilePage extends StatefulWidget {
  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;

  const AdminProfilePage({
    super.key,
    required this.service,
    required this.profile,
    required this.onSignOut,
  });

  @override
  State<AdminProfilePage> createState() => _AdminProfilePageState();
}

class _AdminProfilePageState extends State<AdminProfilePage> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut();
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final name = profile.name.trim();

    return Scaffold(
      backgroundColor: XiuTaColors.background,
      appBar: AppBar(
        backgroundColor: XiuTaColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: const XiuTaPageLogo(),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            const Text(
              'Admin Profile',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                color: XiuTaColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your administrator account details.',
              style: TextStyle(color: XiuTaColors.secondaryInk),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [XiuTaColors.pinkPale, Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: XiuTaColors.border),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: XiuTaColors.primary,
                    child: Text(
                      name.isEmpty ? 'A' : name[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Administrator' : name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: XiuTaColors.ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'ADMINISTRATOR',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: XiuTaColors.primaryStrong,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: XiuTaColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Account information',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  _AdminProfileRow(
                    icon: Icons.badge_outlined,
                    label: 'Admin ID',
                    value: profile.institutionId,
                  ),
                  const Divider(height: 20),
                  _AdminProfileRow(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    value: profile.email,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: XiuTaColors.border),
              ),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: XiuTaColors.pinkPale,
                  child: Icon(Icons.lock_outline,
                      color: XiuTaColors.primaryStrong),
                ),
                title: const Text('Change password'),
                subtitle: const Text('Update your account password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _signingOut ? null : () => openChangePassword(context, widget.service),
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: Text(_signingOut ? 'Signing out...' : 'Log out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: XiuTaColors.primaryStrong,
                minimumSize: const Size.fromHeight(48),
                side: const BorderSide(color: XiuTaColors.border),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminProfileRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _AdminProfileRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: XiuTaColors.primaryStrong),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(
                fontSize: 11, color: XiuTaColors.secondaryInk)),
            const SizedBox(height: 2),
            Text(value.isEmpty ? 'Not provided' : value,
                style: const TextStyle(fontSize: 14,
                    fontWeight: FontWeight.w600, color: XiuTaColors.ink)),
          ],
        ),
      ),
    ],
  );
}
