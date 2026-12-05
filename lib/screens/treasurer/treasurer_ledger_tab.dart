import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/models/church_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/treasurer/ledger_history_screen.dart';
import 'package:pastor_report/services/church_service.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

/// Bottom-nav "Ledger" tab for church treasurers — loads the treasurer's
/// assigned church, then embeds [LedgerHistoryScreen] directly (it already
/// has its own Scaffold/AppBar/FAB), the same way ProfileScreen is embedded
/// as a tab rather than pushed.
class TreasurerLedgerTab extends StatefulWidget {
  const TreasurerLedgerTab({super.key});

  @override
  State<TreasurerLedgerTab> createState() => _TreasurerLedgerTabState();
}

class _TreasurerLedgerTabState extends State<TreasurerLedgerTab> {
  final ChurchService _churchService = ChurchService();
  Church? _church;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = Provider.of<AuthProvider>(context, listen: false).user;
      if (user?.churchId == null || user!.churchId!.isEmpty) {
        setState(() {
          _loading = false;
          _error =
              'No church assigned to your account. Please contact your administrator.';
        });
        return;
      }
      final church = await _churchService.getChurchById(user.churchId!);
      if (!mounted) return;
      setState(() {
        _church = church;
        _loading = false;
        _error = church == null
            ? 'Church not found. Please contact your administrator.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Error loading church: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const NavigationPageSurface(
        pattern: LineBackgroundPattern.ledger,
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    if (_error != null || _church == null) {
      return NavigationPageSurface(
        pattern: LineBackgroundPattern.ledger,
        child: Scaffold(
          appBar: AppBar(title: const Text('Ledger')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _error ?? 'Unable to load church.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          ),
        ),
      );
    }
    return LedgerHistoryScreen(church: _church!);
  }
}
