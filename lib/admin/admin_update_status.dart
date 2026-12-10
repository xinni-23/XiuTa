import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/admin_report_service.dart';

class AdminUpdateStatusPage extends StatefulWidget {
  final String reportId;

  const AdminUpdateStatusPage({super.key, required this.reportId});

  @override
  State<AdminUpdateStatusPage> createState() => _AdminUpdateStatusPageState();
}

class _AdminUpdateStatusPageState extends State<AdminUpdateStatusPage> {
  final _formKey = GlobalKey<FormState>();
  final _remarkController = TextEditingController();

  String? _initialStatus;
  String? _nextStatus;
  bool _submitting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _initialStatus ??= context.read<AdminReportProvider>()
        .getReport(widget.reportId)?.status;
  }

  @override
  void dispose() {
    _remarkController.dispose();
    super.dispose();
  }

  bool _canEdit(AdminReportProvider provider, ReportModel report) {
    return !_submitting && !provider.isSaving && !provider.isLoading &&
        !provider.isOffline && report.status == _initialStatus &&
        provider.allowedStatuses(report.status).isNotEmpty;
  }

  Future<void> _save(AdminReportProvider provider, ReportModel report) async {
    if (!_canEdit(provider, report)) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final nextStatus = _nextStatus;
    if (nextStatus == null) return;
    final remark = _remarkController.text.trim();
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(nextStatus == 'rejected' ? 'Reject report?' : 'Confirm update'),
          content: Text(
            'Change ${report.reportCode} from ${_statusText(report.status)} '
                'to ${_statusText(nextStatus)}?'
                '${nextStatus == 'rejected' || nextStatus == 'completed' ? '\n\nThis will close the report.' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: XiuTaColors.primaryStrong),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;

      final success = await provider.updateStatus(
        reportId: widget.reportId,
        expectedStatus: report.status,
        nextStatus: nextStatus,
        remark: remark,
      );

      if (!mounted) return;

      final message = success
          ? (provider.isOffline
          ? 'Status saved. Refresh reports to see the latest data.'
          : 'Report status updated successfully.')
          : (provider.errorMessage ?? 'Unable to update report. Please try again.');

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      if (success) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to confirm update. Refresh the report before retrying.')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        backgroundColor: XiuTaColors.background,
        appBar: AppBar(
          backgroundColor: XiuTaColors.background,
          foregroundColor: XiuTaColors.ink,
          title: const Text('Update Status'),
        ),
        body: Consumer<AdminReportProvider>(
          builder: (context, provider, child) {
            final report = provider.getReport(widget.reportId);

            if (report == null) {
              return Center(
                child: provider.isLoading
                    ? const CircularProgressIndicator()
                    : const Text('Report is unavailable.'),
              );
            }

            final allowed = provider.allowedStatuses(report.status);
            final canEdit = _canEdit(provider, report);
            final stale = report.status != _initialStatus;
            final rejecting = _nextStatus == 'rejected';

            return SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                  children: [
                    _ReportSummary(report: report, category: provider.getCategoryName(report.categoryId)),
                    const SizedBox(height: 20),
                    if (stale || provider.isOffline || allowed.isEmpty) ...[
                      _Notice(message: stale
                          ? 'The report status has changed. Return to Report Details and reopen this page.'
                          : provider.isOffline
                          ? 'Status updates require an internet connection. Return and refresh the report.'
                          : 'This report is closed. No further status changes are allowed.'),
                      const SizedBox(height: 16),
                    ],
                    const Text('Select new status', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: XiuTaColors.ink)),
                    const SizedBox(height: 6),
                    const Text('Choose the next step for this maintenance report.', style: TextStyle(color: XiuTaColors.secondaryInk)),
                    const SizedBox(height: 12),
                    FormField<String>(
                      validator: (_) => allowed.contains(_nextStatus) ? null : 'Please select a new status.',
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final status in allowed) ...[
                            _StatusOption(
                              status: status,
                              selected: _nextStatus == status,
                              enabled: canEdit,
                              onSelected: () {
                                setState(() => _nextStatus = status);
                                field.didChange(status);
                              },
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (field.hasError)
                            Text(field.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(rejecting ? 'Rejection reason *' : 'Admin remark (optional)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: XiuTaColors.ink)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _remarkController,
                      enabled: canEdit,
                      minLines: 3,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: rejecting ? 'Explain why this report is rejected...' : 'Enter maintenance progress or remarks...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: XiuTaColors.border)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: XiuTaColors.primary)),
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (_nextStatus == 'rejected' && text.isEmpty) return 'Please enter a rejection reason.';
                        if (text.runes.length > 500) return 'Maximum 500 characters.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text('Maximum 500 characters. Remarks are visible to the reporter.', style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: XiuTaColors.primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 15)),
                      onPressed: canEdit ? () => _save(provider, report) : null,
                      child: provider.isSaving
                          ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Saving...')])
                          : const Text('Save Update'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: XiuTaColors.primaryStrong, side: const BorderSide(color: XiuTaColors.border), padding: const EdgeInsets.symmetric(vertical: 15)),
                      onPressed: _submitting || provider.isSaving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ReportSummary extends StatelessWidget {
  final ReportModel report;
  final String category;

  const _ReportSummary({required this.report, required this.category});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: XiuTaColors.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('REPORT TICKET', style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)),
          const SizedBox(height: 6),
          Text(report.reportCode, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: XiuTaColors.primaryStrong)),
          Text(category, style: const TextStyle(color: XiuTaColors.ink)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Current status:'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: _statusColor(report.status).withOpacity(0.14), borderRadius: BorderRadius.circular(20)),
                child: Text(_statusText(report.status), style: const TextStyle(fontWeight: FontWeight.w700, color: XiuTaColors.ink)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusOption extends StatelessWidget {
  final String status;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelected;

  const _StatusOption({required this.status, required this.selected, required this.enabled, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Material(
      color: selected ? XiuTaColors.pinkPale : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: selected ? XiuTaColors.primary : XiuTaColors.border)),
      child: Semantics(
        checked: selected,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onSelected : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: enabled ? XiuTaColors.primaryStrong : Colors.grey),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_statusText(status), style: const TextStyle(fontWeight: FontWeight.w700, color: XiuTaColors.ink)),
                  const SizedBox(height: 4),
                  Text(_statusDescription(status), style: const TextStyle(fontSize: 13, color: XiuTaColors.secondaryInk)),
                ])),
                const SizedBox(width: 8),
                Icon(Icons.circle, size: 12, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String message;
  const _Notice({required this.message});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: XiuTaColors.pinkPale, borderRadius: BorderRadius.circular(12)),
    child: Text(message, style: const TextStyle(color: XiuTaColors.ink)),
  );
}

String _statusText(String status) {
  switch (status) {
    case 'pending': return 'Pending';
    case 'in_progress': return 'In Progress';
    case 'completed': return 'Completed';
    case 'rejected': return 'Rejected';
    default: return status;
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

String _statusDescription(String status) {
  switch (status) {
    case 'in_progress': return 'Accept the report and begin maintenance.';
    case 'completed': return 'Confirm that maintenance is finished.';
    case 'rejected': return 'Close the report with a reason.';
    default: return '';
  }
}
