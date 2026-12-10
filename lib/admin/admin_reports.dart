import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_service.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_details.dart';

class AdminReportsPage extends StatefulWidget {
  final VoidCallback onProfile;

  const AdminReportsPage({super.key, required this.onProfile});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String _status = 'all';
  bool _newestFirst = true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _search = '';
      _status = 'all';
      _newestFirst = true;
    });
  }

  void _openReport(AdminReportProvider provider, String reportId) {
    FocusScope.of(context).unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider<AdminReportProvider>.value(
          value: provider,
          child: AdminReportDetailsPage(reportId: reportId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminReportProvider>(
      builder: (context, provider, child) {
        final reports = provider.filterReports(
          search: _search,
          status: _status,
          newestFirst: _newestFirst,
        );

        return ColoredBox(
          color: XiuTaColors.background,
          child: RefreshIndicator(
            color: XiuTaColors.primaryStrong,
            onRefresh: provider.loadReports,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeader(provider),
                ),
                if (provider.isLoading || provider.isSaving)
                  const SliverToBoxAdapter(
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: XiuTaColors.primary,
                    ),
                  ),
                if (provider.isOffline || provider.errorMessage != null)
                  SliverToBoxAdapter(
                    child: _ReportNotice(
                      icon: provider.isOffline ? Icons.cloud_off_outlined : Icons.info_outline,
                      message: provider.errorMessage ?? 'Showing saved reports. Refresh when online.',
                    ),
                  ),
                if (provider.cacheWarning != null)
                  SliverToBoxAdapter(
                    child: _ReportNotice(
                      icon: Icons.storage_outlined,
                      message: provider.cacheWarning!,
                    ),
                  ),
                SliverToBoxAdapter(
                  child: _buildListHeading(reports.length),
                ),
                if (reports.isEmpty)
                  SliverToBoxAdapter(
                    child: _buildEmptyState(provider),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                            (context, index) {
                          final report = reports[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _ReportCard(
                              report: report,
                              category: provider.getCategoryName(report.categoryId),
                              location: provider.getLocationName(report.locationId),
                              room: provider.getRoomName(report.roomId),
                              onTap: () => _openReport(provider, report.id),
                            ),
                          );
                        },
                        childCount: reports.length,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(AdminReportProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Center(child: XiuTaPageLogo()),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    onPressed: widget.onProfile,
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
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Reports',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
              ),
              IconButton(
                onPressed: provider.isLoading || provider.isSaving
                    ? null
                    : provider.loadReports,
                tooltip: 'Refresh reports',
                icon: const Icon(Icons.refresh, color: XiuTaColors.primaryStrong),
              ),
            ],
          ),
          const Text(
            'Review and track campus maintenance reports.',
            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _search = value),
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            decoration: _decoration('Search reports').copyWith(
              hintText: 'Report ID, category, location...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _search = '');
                },
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _status,
            isExpanded: true,
            decoration: _decoration('Status').copyWith(
              prefixIcon: const Icon(Icons.filter_alt_outlined),
            ),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All Statuses')),
              DropdownMenuItem(value: 'pending', child: Text('Pending')),
              DropdownMenuItem(value: 'in_progress', child: Text('In Progress')),
              DropdownMenuItem(value: 'completed', child: Text('Completed')),
              DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _status = value);
            },
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      prefixIconColor: XiuTaColors.primaryStrong,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: XiuTaColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: XiuTaColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: XiuTaColors.primary, width: 1.5),
      ),
    );
  }

  Widget _buildListHeading(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            '$count ${count == 1 ? 'report' : 'reports'}',
            style: const TextStyle(
              color: XiuTaColors.secondaryInk,
              fontWeight: FontWeight.w600,
            ),
          ),
          PopupMenuButton<bool>(
            tooltip: 'Sort reports',
            initialValue: _newestFirst,
            onSelected: (value) => setState(() => _newestFirst = value),
            itemBuilder: (_) => const [
              PopupMenuItem(value: true, child: Text('Newest First')),
              PopupMenuItem(value: false, child: Text('Oldest First')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sort, size: 18, color: XiuTaColors.primaryStrong),
                  const SizedBox(width: 6),
                  Text(_newestFirst ? 'Newest First' : 'Oldest First'),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AdminReportProvider provider) {
    final filtered = _search.trim().isNotEmpty || _status != 'all';
    final loading = provider.isLoading;
    final unavailable = provider.isOffline || provider.errorMessage != null;

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          if (loading)
            const CircularProgressIndicator(color: XiuTaColors.primary)
          else
            Icon(
              unavailable ? Icons.cloud_off_outlined : Icons.assignment_outlined,
              size: 52,
              color: XiuTaColors.primaryStrong,
            ),
          const SizedBox(height: 16),
          Text(
            loading ? 'Loading reports...' : unavailable ? 'No available reports' : filtered ? 'No matching reports' : 'No reports yet',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (!loading) ...[
            const SizedBox(height: 8),
            Text(
              unavailable ? 'Refresh to retrieve the latest reports.' : filtered ? 'Try another search or status.' : 'Submitted maintenance reports will appear here.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: XiuTaColors.secondaryInk),
            ),
            if (filtered)
              TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
            if (unavailable)
              TextButton(onPressed: provider.loadReports, child: const Text('Try again')),
          ],
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final ReportModel report;
  final String category;
  final String location;
  final String room;
  final VoidCallback onTap;

  const _ReportCard({
    required this.report,
    required this.category,
    required this.location,
    required this.room,
    required this.onTap,
  });

  Color get _statusColor {
    switch (report.status) {
      case 'pending': return XiuTaColors.pending;
      case 'in_progress': return XiuTaColors.inProgress;
      case 'completed': return XiuTaColors.completed;
      case 'rejected': return XiuTaColors.rejected;
      default: return XiuTaColors.secondaryInk;
    }
  }

  String get _statusLabel {
    switch (report.status) {
      case 'pending': return 'Pending';
      case 'in_progress': return 'In Progress';
      case 'completed': return 'Completed';
      case 'rejected': return 'Rejected';
      default: return 'Unknown';
    }
  }

  String _formatDate(BuildContext context) {
    final date = DateTime.tryParse(report.createdAt)?.toLocal();
    if (date == null) return 'Date unavailable';
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: XiuTaColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: _statusColor, width: 5)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(report.reportCode, style: const TextStyle(fontWeight: FontWeight.w700, color: XiuTaColors.primaryStrong)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _statusColor.withOpacity(0.13),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(_statusLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: XiuTaColors.ink)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(category, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: XiuTaColors.ink)),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 17, color: XiuTaColors.secondaryInk),
                        const SizedBox(width: 5),
                        Expanded(child: Text('$location - $room', style: const TextStyle(fontSize: 13, color: XiuTaColors.secondaryInk))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(report.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: XiuTaColors.ink)),
                    const SizedBox(height: 10),
                    Text(_formatDate(context), style: const TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, color: XiuTaColors.primaryStrong),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportNotice extends StatelessWidget {
  final IconData icon;
  final String message;

  const _ReportNotice({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: XiuTaColors.pinkPale,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: XiuTaColors.primaryStrong),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(color: XiuTaColors.ink))),
        ],
      ),
    );
  }
}
