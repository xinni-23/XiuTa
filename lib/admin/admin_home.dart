import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_service.dart';
import 'package:mad_assignment_xiuta/admin/admin_reports.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_details.dart';
import 'package:mad_assignment_xiuta/admin/admin_facility_management.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';
import 'package:mad_assignment_xiuta/admin/announcements.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/accounts/admin_accounts.dart';
import 'package:mad_assignment_xiuta/admin/admin_profile.dart';

class AdminHomePage extends StatelessWidget {
  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;
  final VoidCallback onRefreshAccount;
  const AdminHomePage({
    super.key,
    required this.service,
    required this.profile,
    required this.onSignOut,
    required this.onRefreshAccount,
  });

  @override
  Widget build(BuildContext context) {
    final userId = service.auth.currentUser?.id;

    if (userId == null || userId != profile.id) {
      return const Scaffold(
        body: Center(
          child: Text('Please sign in again.'),
        ),
      );
    }
    return MultiProvider(
      key: ValueKey(userId),
      providers: [
        ChangeNotifierProvider(
          create: (_) => AdminReportProvider(
            AdminReportRepository(userId),
          )..loadReports(),
        ),
        ChangeNotifierProvider(
          create: (_) => MaintenanceProvider(
            MaintenanceRepository(userId),
            offlineStatus: context.read<OfflineStatus?>(),
          )..loadFacilities(),
        ),
      ],
      child: _AdminNavigation(
        service: service,
        profile: profile,
        onSignOut: onSignOut,
        onRefreshAccount: onRefreshAccount,
      ),
    );
  }
}

class _AdminNavigation extends StatefulWidget {
  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;
  final VoidCallback onRefreshAccount;
  const _AdminNavigation({
    required this.service,
    required this.profile,
    required this.onSignOut,
    required this.onRefreshAccount,
  });

  @override
  State<_AdminNavigation> createState() =>
      _AdminNavigationState();
}

class _AdminNavigationState extends State<_AdminNavigation> {

  int _index = 0;
  bool? _lastOffline;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final offline = OfflineStatus.of(context);
    final changed = _lastOffline != null && _lastOffline != offline;
    _lastOffline = offline;
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(context.read<AdminReportProvider>().loadReports());
        final maintenance = context.read<MaintenanceProvider>();
        unawaited(maintenance.loadFacilities());
        unawaited(maintenance.loadAnnouncements());
      });
    }
  }

  // Open admin profile
  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminProfilePage(
          profile: widget.profile,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  // Change selected page
  void _selectPage(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _index = index;
    });
    // The pages stay alive in an IndexedStack. Reload reports when returning
    // from Facility Management so their linked names are not stale.
    if (index == 0 || index == 1) {
      unawaited(context.read<AdminReportProvider>().loadReports());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AdminDashboardPage(
        adminName: widget.profile.name,
        onProfile: _openProfile,
        onReports: () => _selectPage(1),
      ),
      AdminReportsPage(
        onProfile: _openProfile,
      ),
      FacilityManagementPage(
        onProfile: _openProfile,
      ),
      AdminAccountsPage(
        service: widget.service,
        onProfile: _openProfile,
        offline: widget.profile.isCached,
      ),
      AnnouncementsPage(
        onProfile: _openProfile,
      ),
    ];
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (widget.profile.isCached && !OfflineStatus.of(context))
              Container(
                color: XiuTaColors.pinkPale,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Reconnect to verify your account.',
                          style: TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: widget.onRefreshAccount,
                      child: const Text('Reconnect'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: pages,
              ),
            ),
          ],
        ),
      ),
      // Bottom navigation for portrait and landscape
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle:
          WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);

            return TextStyle(
              fontSize: 11,
              fontWeight: selected
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: selected
                  ? XiuTaColors.primaryStrong
                  : XiuTaColors.secondaryInk,
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              size: 23,
              color: selected
                  ? XiuTaColors.primaryStrong
                  : XiuTaColors.secondaryInk,
            );
          }),
        ),
        child: NavigationBar(
          height: 65,
          elevation: 0,
          backgroundColor: Colors.white,
          indicatorColor: XiuTaColors.pinkPale,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: _index,
          onDestinationSelected: _selectPage,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment),
              label: 'Reports',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Manage',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'Users',
            ),
            NavigationDestination(
              icon: Icon(Icons.campaign_outlined),
              selectedIcon: Icon(Icons.campaign),
              label: 'Notices',
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// ADMIN DASHBOARD PAGE
// ==========================================
class AdminDashboardPage extends StatelessWidget {
  final String adminName;
  final VoidCallback onProfile;
  final VoidCallback onReports;

  const AdminDashboardPage({
    super.key,
    required this.adminName,
    required this.onProfile,
    required this.onReports,
  });

  // Open report details
  void _openReport(
      BuildContext context,
      AdminReportProvider provider,
      String id,
      ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: AdminReportDetailsPage(
            reportId: id,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminReportProvider>(
      builder: (context, reports, child) {
        return RefreshIndicator(
          onRefresh: reports.loadReports,
          // ListView supports portrait and landscape scrolling
          child: ListView(
            physics:
            const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              18, 8, 18, 20,
            ),
            children: [
              // ==========================================
              // HEADER
              // ==========================================
              SizedBox(
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Center(
                      child: XiuTaPageLogo(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: onProfile,
                        tooltip: 'Admin profile',
                        icon: const Icon(
                          Icons.account_circle_outlined,
                          color: XiuTaColors.primaryStrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Hello, ${adminName.trim().isEmpty
                    ? 'Admin'
                    : adminName.trim()}!',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: XiuTaColors.ink,
                ),
              ),
              const Text(
                'Here is your campus maintenance overview.',
              ),
              const SizedBox(height: 16),

              // ==========================================
              // LOADING AND ERROR MESSAGE
              // ==========================================
              if (reports.isLoading)
                const LinearProgressIndicator(),
              if (reports.errorMessage != null ||
                  reports.isOffline)
                _Panel(
                  child: Text(
                    reports.errorMessage ??
                        'Showing cached reports.',
                  ),
                ),
              if (reports.cacheWarning != null)
                _Panel(
                  child: Text(reports.cacheWarning!),
                ),

              // ==========================================
              // REPORT SUMMARY
              // ==========================================
              const _SectionTitle('Report summary'),
              const SizedBox(height: 8),
              if (reports.reports.isEmpty &&
                  (reports.isLoading ||
                      reports.isOffline ||
                      reports.errorMessage != null))
                const _Panel(
                  child: Text(
                    'Report statistics are not available yet.',
                  ),
                )
              else ...[
                // Total reports
                _Panel(
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Total reports',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${reports.totalReports}',
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: XiuTaColors.primaryStrong,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Responsive report statistics
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 650
                        ? 4
                        : constraints.maxWidth >= 280
                        ? 2
                        : 1;
                    final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final status in _statuses)
                          SizedBox(
                            width: width,
                            child: _StatCard(
                              status: status,
                              count: reports.countStatus(
                                status,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],

              // ==========================================
              // REPORT OVERVIEW
              // ==========================================
              const SizedBox(height: 20),
              const _SectionTitle('Report overview'),
              const SizedBox(height: 8),
              _Overview(provider: reports),

              // ==========================================
              // RECENT REPORTS
              // ==========================================
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: _SectionTitle(
                      'Recent reports',
                    ),
                  ),
                  TextButton(
                    onPressed: onReports,
                    child: const Text('View all'),
                  ),
                ],
              ),
              if (reports.recentReports.isEmpty)
                _Panel(
                  child: Text(
                    reports.isLoading
                        ? 'Loading reports...'
                        : reports.isOffline ||
                        reports.errorMessage != null
                        ? 'No available reports.'
                        : 'No reports yet.',
                  ),
                ),
              for (final report in reports.recentReports) ...[
                _Panel(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.assignment_outlined,
                      color: _statusColor(report.status),
                    ),
                    title: Text(
                      report.reportCode,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${reports.getCategoryName(report.categoryId)}\n'
                          '${reports.getLocationName(report.locationId)}\n'
                          '${_statusLabel(report.status)}',
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                    ),
                    onTap: () => _openReport(
                      context,
                      reports,
                      report.id,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ==========================================
// REPORT STATUS
// ==========================================
const _statuses = [
  'pending',
  'in_progress',
  'completed',
  'rejected',
];

String _statusLabel(String status) {
  switch (status) {
    case 'pending':
      return 'Pending';
    case 'in_progress':
      return 'In Progress';
    case 'completed':
      return 'Completed';
    case 'rejected':
      return 'Rejected';
    default:
      return status;
  }
}

Color _statusColor(String status) {
  switch (status) {
    case 'pending':
      return XiuTaColors.pending;
    case 'in_progress':
      return XiuTaColors.inProgress;
    case 'completed':
      return XiuTaColors.completed;
    case 'rejected':
      return XiuTaColors.rejected;
    default:
      return XiuTaColors.secondaryInk;
  }
}

// ==========================================
// SECTION TITLE
// ==========================================
class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: XiuTaColors.ink,
      ),
    );
  }
}

// ==========================================
// COMMON PANEL
// ==========================================
class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: child,
    );
  }
}

// ==========================================
// REPORT STATISTICS CARD
// ==========================================
class _StatCard extends StatelessWidget {
  final String status;
  final int count;

  const _StatCard({
    required this.status,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.circle,
            size: 12,
            color: _statusColor(status),
          ),
          const SizedBox(height: 6),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            _statusLabel(status),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// REPORT OVERVIEW CHART
// ==========================================
class _Overview extends StatelessWidget {
  final AdminReportProvider provider;
  const _Overview({
    required this.provider,
  });

  @override
  Widget build(BuildContext context) {
    final counts = _statuses.map(provider.countStatus).toList();
    final total = provider.totalReports;

    return _Panel(
      child: Column(
        children: [
          // Donut chart
          Semantics(
            label:
            'Report status distribution. Total $total reports.',
            child: SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _DonutPainter(counts),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$total',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text('Reports'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Chart legend
          for (var i = 0; i < _statuses.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 4,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 12,
                    color: _statusColor(_statuses[i]),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _statusLabel(_statuses[i]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${counts[i]} '
                          '(${total == 0
                          ? 0
                          : (counts[i] * 100 / total).round()}%)',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ==========================================
// DONUT CHART PAINTER
// ==========================================
class _DonutPainter extends CustomPainter {
  final List<int> counts;
  _DonutPainter(this.counts);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(12);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20;
    final total = counts.fold<int>(
      0, (sum, count) => sum + count,
    );
    paint.color = XiuTaColors.pinkPale;
    canvas.drawOval(rect, paint);
    if (total == 0) return;
    double start = -math.pi / 2;

    for (var i = 0; i < counts.length; i++) {
      final sweep = 2 * math.pi * counts[i] / total;
      paint.color = _statusColor(_statuses[i]);
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(
      covariant _DonutPainter oldDelegate,
      ) {
    for (var i = 0; i < counts.length; i++) {
      if (counts[i] != oldDelegate.counts[i]) {
        return true;
      }
    }
    return false;
  }
}
