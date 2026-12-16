import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/report_feedback.dart';
import 'package:mad_assignment_xiuta/report_progress.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_service.dart';
import 'package:mad_assignment_xiuta/admin/admin_update_status.dart';

class AdminReportDetailsPage extends StatefulWidget {
  final String reportId;

  const AdminReportDetailsPage({super.key, required this.reportId});

  @override
  State<AdminReportDetailsPage> createState() => _AdminReportDetailsPageState();
}

class _AdminReportDetailsPageState extends State<AdminReportDetailsPage> {
  int _section = 0;
  int _feedbackRevision = 0;

  @override
  void initState() {
    super.initState();
    // Refresh the shared report snapshot when opening an existing report.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AdminReportProvider>().loadReports();
    });
  }

  Future<void> _openUpdate(AdminReportProvider provider) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider<AdminReportProvider>.value(
          value: provider,
          child: AdminUpdateStatusPage(reportId: widget.reportId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      appBar: AppBar(
        backgroundColor: XiuTaColors.background,
        foregroundColor: XiuTaColors.ink,
        title: const Text('Report Details'),
      ),
      body: Consumer<AdminReportProvider>(
        builder: (context, provider, child) {
          final report = provider.getReport(widget.reportId);

          if (report == null) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    if (provider.isLoading)
                      const CircularProgressIndicator()
                    else ...[
                      const Text('Report is unavailable.'),
                      TextButton(
                        onPressed: provider.loadReports,
                        child: const Text('Try again'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final history = provider.getHistory(report.id);
          final canUpdate = !provider.isOffline &&
              !provider.isLoading &&
              !provider.isSaving &&
              provider.allowedStatuses(report.status).isNotEmpty;

          return RefreshIndicator(
            onRefresh: () async {
              await provider.loadReports();
              if (mounted) setState(() => _feedbackRevision++);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              children: [
                _ReportSummary(report: report),
                if (provider.isOffline)
                  const _Notice('Showing saved data. Refresh online to update.'),
                if (provider.errorMessage != null)
                  _Notice(provider.errorMessage!),
                if (provider.cacheWarning != null)
                  _Notice(provider.cacheWarning!),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 520;
                    final content = _buildSection(provider, report, history);
                    final navigation = _SectionNavigation(
                      selected: _section,
                      vertical: wide,
                      onSelected: (index) => setState(() => _section = index),
                    );

                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 132, child: navigation),
                          const SizedBox(width: 12),
                          Expanded(child: content),
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [navigation, const SizedBox(height: 12), content],
                    );
                  },
                ),
                if (report.status == 'completed') ...[
                  const SizedBox(height: 16),
                  ReportFeedback(
                    key: ValueKey((report.id, _feedbackRevision)),
                    client: provider.repository.supabase,
                    reportId: report.id,
                    readOnly: true,
                  ),
                ],
                if (_section == 2) ...[
                  const SizedBox(height: 20),
                  if (provider.allowedStatuses(report.status).isNotEmpty)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: XiuTaColors.primary,
                        padding: const EdgeInsets.all(16),
                      ),
                      onPressed: canUpdate ? () => _openUpdate(provider) : null,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Update Status'),
                    )
                  else
                    const _Notice(
                      'This report is closed. No further status changes are allowed.',
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSection(
      AdminReportProvider provider,
      ReportModel report,
      List<ReportHistoryModel> history,
      ) {
    switch (_section) {
      case 1:
        return _ProgressSection(report: report, history: history);
      case 2:
        return _UpdatesSection(report: report, history: history, provider: provider);
      default:
        return _DetailsSection(report: report, provider: provider);
    }
  }
}

class _SectionNavigation extends StatelessWidget {
  final int selected;
  final bool vertical;
  final ValueChanged<int> onSelected;

  const _SectionNavigation({required this.selected, required this.vertical,
    required this.onSelected});

  @override
  Widget build(BuildContext context) {
    const labels = ['Details', 'Progress', 'Updates'];
    const icons = [Icons.info_outline, Icons.timeline, Icons.history];
    final items = List.generate(labels.length, (index) {
      final active = selected == index;
      return Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: active ? XiuTaColors.pinkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelected(index),
            child: Semantics(
              selected: active,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Column(
                  children: [
                    Icon(icons[index], color: XiuTaColors.primaryStrong),
                    const SizedBox(height: 4),
                    Text(labels[index], textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, fontWeight: active
                            ? FontWeight.w700 : FontWeight.w400)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });

    return vertical
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)
        : Row(children: items.map((item) => Expanded(child: item)).toList());
  }
}

class _ReportSummary extends StatelessWidget {
  final ReportModel report;
  const _ReportSummary({required this.report});

  @override
  Widget build(BuildContext context) {
    return _Panel(
      children: [
        const Text('REPORT TICKET', style: TextStyle(fontSize: 12,
            color: XiuTaColors.secondaryInk, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(report.reportCode, style: const TextStyle(fontSize: 23,
                fontWeight: FontWeight.w800, color: XiuTaColors.primaryStrong)),
            _StatusLabel(status: report.status),
          ],
        ),
        const SizedBox(height: 10),
        Text('Submitted: ${_formatDate(context, report.createdAt)}'),
        Text('Last updated: ${_formatDate(context, report.updatedAt)}'),
        if (report.completedAt != null)
          Text('Completed: ${_formatDate(context, report.completedAt!)}'),
      ],
    );
  }
}

class _DetailsSection extends StatelessWidget {
  final ReportModel report;
  final AdminReportProvider provider;
  const _DetailsSection({required this.report, required this.provider});

  @override
  Widget build(BuildContext context) {
    final profile = provider.getProfile(report.reporterId);
    final paths = provider.getPhotoPaths(report.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Panel(children: [
          const _Heading('Issue information'),
          _Info(Icons.build_outlined, 'Category', provider.getCategoryName(report.categoryId)),
          _Info(Icons.location_on_outlined, 'Location', provider.getLocationName(report.locationId)),
          _Info(Icons.meeting_room_outlined, 'Room / Area', provider.getRoomName(report.roomId)),
          const Divider(),
          const _Heading('Description'),
          SelectableText(report.description),
        ]),
        const SizedBox(height: 12),
        _Panel(children: [
          const _Heading('Reported by'),
          _Info(Icons.person_outline, 'Name', profile?['full_name']?.toString() ?? 'Unavailable'),
          _Info(Icons.badge_outlined, 'Institutional ID', profile?['institutional_id']?.toString() ?? 'Unavailable'),
          _Info(Icons.school_outlined, 'Role', profile?['role']?.toString() ?? 'Unavailable'),
        ]),
        const SizedBox(height: 12),
        _Panel(children: [
          _Heading('Attached photos (${paths.length})'),
          if (paths.isEmpty)
            const Text('No photo attached.')
          else
            _PhotoGallery(key: ValueKey(paths.join('|')), paths: paths,
                provider: provider, offline: provider.isOffline),
        ]),
      ],
    );
  }
}

class _PhotoGallery extends StatefulWidget {
  final List<String> paths;
  final AdminReportProvider provider;
  final bool offline;
  const _PhotoGallery({super.key, required this.paths, required this.provider, required this.offline});
  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  Future<List<String?>>? _urls;

  Future<List<String?>> _load() => Future.wait(widget.paths.map((path) async {
    try { return await widget.provider.getPhotoUrl(path); }
    catch (_) { return null; }
  }));

  @override
  void initState() {
    super.initState();
    if (!widget.offline) _urls = _load();
  }

  @override
  void didUpdateWidget(covariant _PhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offline && !widget.offline) _urls = _load();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.offline) return const Text('Photos require an internet connection.');
    return FutureBuilder<List<String?>>(
      future: _urls,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final urls = snapshot.data ?? <String?>[];
        final available = urls.whereType<String>().toList();
        return Column(children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150, crossAxisSpacing: 8, mainAxisSpacing: 8),
            itemCount: urls.length,
            itemBuilder: (context, index) {
              final url = urls[index];
              if (url == null) return const Center(child: Icon(Icons.broken_image_outlined));
              return ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () => Navigator.push<void>(context, MaterialPageRoute(
                      builder: (_) => _ReportPhotoViewer(urls: available, initialIndex: available.indexOf(url)))),
                  child: Image.network(url, fit: BoxFit.cover,
                      errorBuilder: (_, error, stack) => const Icon(Icons.broken_image_outlined)),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          const Text('Tap a photo to enlarge'),
        ]);
      },
    );
  }
}

class _ProgressSection extends StatelessWidget {
  final ReportModel report;
  final List<ReportHistoryModel> history;
  const _ProgressSection({required this.report, required this.history});

  @override
  Widget build(BuildContext context) {
    final updates = reportProgressUpdates(history, (entry) => entry.newStatus);
    return _Panel(children: [
      const _Heading('Report timeline'),
      _TimelineEntry(status: 'pending', date: report.createdAt,
          description: 'Report submitted', last: updates.isEmpty),
      for (int i = 0; i < updates.length; i++)
        _TimelineEntry(status: updates[i].newStatus, date: updates[i].createdAt,
            description: updates[i].remark?.trim().isNotEmpty == true
                ? updates[i].remark!.trim()
                : 'Status changed from ${_statusText(updates[i].oldStatus)}',
            last: i == updates.length - 1),
      const Divider(),
      const Text('Current status'),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerLeft, child: _StatusLabel(status: report.status)),
      if ((updates.isEmpty ? 'pending' : updates.last.newStatus) != report.status)
        const _Notice('Some history records are unavailable.'),
    ]);
  }
}

class _TimelineEntry extends StatelessWidget {
  final String status;
  final String date;
  final String description;
  final bool last;
  const _TimelineEntry({required this.status, required this.date,
    required this.description, required this.last});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(children: [
        Icon(Icons.circle, color: _statusColor(status), size: 18),
        if (!last) Container(width: 2, height: 36, color: XiuTaColors.border),
      ]),
      const SizedBox(width: 12),
      Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_statusText(status), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(description),
          Text(_formatDate(context, date), style: const TextStyle(fontSize: 12,
              color: XiuTaColors.secondaryInk)),
        ]),
      )),
    ]);
  }
}

class _UpdatesSection extends StatelessWidget {
  final ReportModel report;
  final List<ReportHistoryModel> history;
  final AdminReportProvider provider;
  const _UpdatesSection({required this.report, required this.history, required this.provider});

  @override
  Widget build(BuildContext context) {
    final remark = report.adminRemark;
    final reason = report.rejectionReason;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Panel(children: [
        const _Heading('Latest remarks'),
        if (remark != null && remark.trim().isNotEmpty && remark != reason)
          SelectableText(remark)
        else if (reason == null || reason.trim().isEmpty)
          const Text('No admin remarks yet.'),
        if (reason != null && reason.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('Rejection reason', style: TextStyle(fontWeight: FontWeight.w700,
              color: XiuTaColors.rejected)),
          SelectableText(reason),
        ],
      ]),
      const SizedBox(height: 12),
      _Panel(children: [
        const _Heading('Status change history'),
        if (history.isEmpty) const Text('No status updates recorded.'),
        for (final entry in history.reversed) ...[
          const Divider(),
          Text('${_statusText(entry.oldStatus)} → ${_statusText(entry.newStatus)}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(_formatDate(context, entry.createdAt)),
          Text('Updated by: ${provider.getProfile(entry.changedBy)?['full_name'] ?? 'Administrator'}'),
          const SizedBox(height: 4),
          Text(entry.remark?.trim().isNotEmpty == true ? entry.remark! : 'No remarks'),
        ],
      ]),
    ]);
  }
}

class _Panel extends StatelessWidget {
  final List<Widget> children;
  const _Panel({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(16), border: Border.all(color: XiuTaColors.border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
        color: XiuTaColors.ink)),
  );
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _Info(this.icon, this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: XiuTaColors.primaryStrong, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ])),
    ]),
  );
}

class _Notice extends StatelessWidget {
  final String message;
  const _Notice(this.message);
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: XiuTaColors.pinkPale, borderRadius: BorderRadius.circular(10)),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.info_outline, color: XiuTaColors.primaryStrong, size: 20),
      const SizedBox(width: 8), Expanded(child: Text(message)),
    ]),
  );
}

class _StatusLabel extends StatelessWidget {
  final String status;
  const _StatusLabel({required this.status});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: _statusColor(status).withAlpha(35),
        borderRadius: BorderRadius.circular(20)),
    child: Text(_statusText(status), style: const TextStyle(fontWeight: FontWeight.w600,
        color: XiuTaColors.ink)),
  );
}

String _statusText(String status) {
  switch (status) {
    case 'pending': return 'Pending';
    case 'in_progress': return 'In Progress';
    case 'completed': return 'Completed';
    case 'rejected': return 'Rejected';
    default: return 'Unknown';
  }
}

Color _statusColor(String status) {
  switch (status) {
    case 'pending': return XiuTaColors.pending;
    case 'in_progress': return XiuTaColors.inProgress;
    case 'completed': return XiuTaColors.completed;
    case 'rejected': return XiuTaColors.rejected;
    default: return XiuTaColors.secondaryInk;
  }
}

String _formatDate(BuildContext context, String value) {
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return 'Unavailable';
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class _ReportPhotoViewer extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;

  const _ReportPhotoViewer({
    required this.urls,
    this.initialIndex = 0,
  });

  @override
  State<_ReportPhotoViewer> createState() => _ReportPhotoViewerState();
}

class _ReportPhotoViewerState extends State<_ReportPhotoViewer> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.urls.isEmpty ? 0 :
    widget.initialIndex.clamp(0, widget.urls.length - 1).toInt();
  }

  void _move(int index) {
    if (index < 0 || index >= widget.urls.length) return;
    setState(() {
      _index = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.urls.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(count == 0 ? 'Photo' : '${_index + 1} / $count'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: count == 0
                  ? const Center(child: Text('No photos',
                  style: TextStyle(color: Colors.white)))
                  : Center(
                child: Image.network(
                  widget.urls[_index],
                  key: ValueKey(widget.urls[_index]),
                  fit: BoxFit.contain,
                  errorBuilder: (_, error, stack) => const Text(
                    'Unable to load photo. Reopen the report to retry.',
                    style: TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child : const Center(child: CircularProgressIndicator()),
                ),
              ),
            ),
            if (count > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(onPressed: _index > 0 ? () => _move(_index - 1) : null,
                      color: Colors.white, tooltip: 'Previous photo',
                      icon: const Icon(Icons.chevron_left)),
                  Text('${_index + 1} / $count', style: const TextStyle(color: Colors.white)),
                  IconButton(onPressed: _index < count - 1 ? () => _move(_index + 1) : null,
                      color: Colors.white, tooltip: 'Next photo',
                      icon: const Icon(Icons.chevron_right)),
                ],
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
