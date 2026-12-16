import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';
import 'package:mad_assignment_xiuta/admin/create_announcement.dart';

class AnnouncementsPage extends StatefulWidget {
  final VoidCallback onProfile;

  const AnnouncementsPage({
    super.key,
    required this.onProfile,
  });

  @override
  State<AnnouncementsPage> createState() =>
      _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {

  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MaintenanceProvider>()
            .loadAnnouncements();
      }
    });
  }

  // ==========================================
  // OPEN CREATE / EDIT ANNOUNCEMENT PAGE
  // ==========================================
  Future<void> _openAnnouncementEditor([
    AnnouncementModel? announcement,
  ]) async {
    final provider = context.read<MaintenanceProvider>();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: CreateAnnouncementPage(
            announcement: announcement,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // PUBLISH DRAFT
  // ==========================================
  Future<void> _publishAnnouncement(
      AnnouncementModel announcement,
      ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publish Announcement?'),
        content: const Text(
          'This announcement will be sent to all '
              'active students and staff.',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final provider = context.read<MaintenanceProvider>();
    final success = await provider.publishAnnouncement(
      announcement.id,
    );
    if (!mounted) return;
    _showMessage(
      success
          ? 'Announcement published successfully.'
          : provider.announcementError ??
          'Could not publish announcement.',
    );
  }

  // ==========================================
  // DELETE ANNOUNCEMENT
  // ==========================================
  Future<void> _deleteAnnouncement(
      AnnouncementModel announcement,
      ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Announcement?'),
        content: Text(
          'Are you sure you want to delete '
              '"${announcement.title}"?'
              '${announcement.isPublished
              ? '\n\nPreviously sent notifications will remain.'
              : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: XiuTaColors.rejected,
            ),
            onPressed: () =>
                Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final provider = context.read<MaintenanceProvider>();
    final success = await provider.deleteAnnouncement(
      announcement.id,
    );
    if (!mounted) return;
    _showMessage(
      success
          ? 'Announcement deleted successfully.'
          : provider.announcementError ??
          'Could not delete announcement.',
    );
  }

  // ==========================================
  // SNACKBAR MESSAGE
  // ==========================================
  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ==========================================
  // FORMAT ANNOUNCEMENT DATE
  // ==========================================
  String _formatDate(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return 'Unknown date';
    return MaterialLocalizations.of(context)
        .formatMediumDate(date);
  }

  // ==========================================
  // MAIN UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MaintenanceProvider>();
    final items = provider.filterAnnouncements(
      _selectedFilter,
    );
    final busy = provider.isLoadingAnnouncements || provider.isSavingAnnouncement;
    final canWrite = !busy && !provider.isAnnouncementCache && !provider.readOnly;
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Scrollable page content
            Expanded(
              child: RefreshIndicator(
                color: XiuTaColors.primary,
                onRefresh: provider.loadAnnouncements,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    18, 8, 18, 12,
                  ),
                  children: [
                    // Logo and Profile Button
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
                    const SizedBox(height: 12),
                    // Page Title
                    const Text(
                      'Announcements',
                      style: TextStyle(
                        color: XiuTaColors.ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Published and Draft Summary
                    _buildSummary(provider),
                    const SizedBox(height: 12),
                    // All / Published / Draft Filter
                    _buildFilter(),
                    const SizedBox(height: 8),
                    // Cache and Error Message
                    if (provider.announcementError != null)
                      _buildMessage(
                        provider.announcementError!,
                      )
                    else if (provider.isAnnouncementCache)
                      _buildMessage(
                        'Showing locally saved announcements.',
                      ),
                    // Loading Indicator
                    if (busy)
                      const LinearProgressIndicator(
                        color: XiuTaColors.primary,
                      ),
                    const SizedBox(height: 6),
                    // Announcement List
                    if (items.isEmpty)
                      _buildEmptyState(provider)
                    else
                      for (final announcement in items)
                        _buildAnnouncementCard(
                          announcement,
                          !canWrite,
                        ),
                  ],
                ),
              ),
            ),
            // Fixed Bottom Button
            Padding(
              padding: const EdgeInsets.fromLTRB(
                16, 8, 16, 12,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: !canWrite
                      ? null
                      : () => _openAnnouncementEditor(),
                  icon: const Icon(
                    Icons.add,
                    size: 20,
                  ),
                  label: const Text(
                    'Create Announcement',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: XiuTaColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                      BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SUMMARY CARD
  // ==========================================
  Widget _buildSummary(MaintenanceProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildSummaryItem(
              icon: Icons.campaign_outlined,
              label: 'Published',
              count: provider.publishedCount,
            ),
          ),
          Container(
            height: 40,
            width: 1,
            color: XiuTaColors.border,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildSummaryItem(
              icon: Icons.description_outlined,
              label: 'Draft',
              count: provider.draftCount,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem({
    required IconData icon,
    required String label,
    required int count,
  }) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: const BoxDecoration(
            color: XiuTaColors.pinkCard,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            color: XiuTaColors.primary,
            size: 23,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: XiuTaColors.secondaryInk,
                  fontSize: 12,
                ),
              ),
              Text(
                count.toString(),
                style: const TextStyle(
                  color: XiuTaColors.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // FILTER BUTTONS
  // ==========================================
  Widget _buildFilter() {
    final filters = ['All', 'Published', 'Draft'];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: Row(
        children: filters.map((filter) {
          final selected = _selectedFilter == filter;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                setState(() {
                  _selectedFilter = filter;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? XiuTaColors.pinkCard
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  border: Border(
                    bottom: BorderSide(
                      color: selected
                          ? XiuTaColors.primary
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  filter,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected
                        ? XiuTaColors.primaryStrong
                        : XiuTaColors.secondaryInk,
                    fontSize: 12,
                    fontWeight: selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ==========================================
  // ANNOUNCEMENT CARD
  // ==========================================
  Widget _buildAnnouncementCard(
      AnnouncementModel announcement,
      bool busy,
      ) {
    final statusColor = announcement.isPublished
        ? XiuTaColors.completed
        : XiuTaColors.pending;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title and Popup Menu
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  announcement.title,
                  style: const TextStyle(
                    color: XiuTaColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                enabled: !busy,
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.more_vert,
                  color: XiuTaColors.secondaryInk,
                ),
                onSelected: (value) {
                  if (value == 'edit') {
                    _openAnnouncementEditor(announcement);
                  } else if (value == 'publish') {
                    _publishAnnouncement(announcement);
                  } else if (value == 'delete') {
                    _deleteAnnouncement(announcement);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Edit'),
                      ],
                    ),
                  ),
                  if (announcement.isDraft)
                    const PopupMenuItem(
                      value: 'publish',
                      child: Row(
                        children: [
                          Icon(Icons.send_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Publish'),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: XiuTaColors.rejected,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Delete',
                          style: TextStyle(
                            color: XiuTaColors.rejected,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Announcement Content
          Text(
            announcement.content,
            style: const TextStyle(
              color: XiuTaColors.secondaryInk,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(
            color: XiuTaColors.border,
            height: 1,
          ),
          const SizedBox(height: 10),
          // Date and Status
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 15,
                color: XiuTaColors.secondaryInk,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _formatDate(
                    announcement.publishedAt ??
                        announcement.createdAt,
                  ),
                  style: const TextStyle(
                    color: XiuTaColors.secondaryInk,
                    fontSize: 11,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  announcement.isPublished
                      ? 'Published'
                      : 'Draft',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CACHE / ERROR MESSAGE
  // ==========================================
  Widget _buildMessage(String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: XiuTaColors.pinkCard,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            color: XiuTaColors.primaryStrong,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: XiuTaColors.secondaryInk,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // EMPTY STATE
  // ==========================================
  Widget _buildEmptyState(
      MaintenanceProvider provider,
      ) {
    String message = 'No announcements yet.';
    if (_selectedFilter == 'Published') {
      message = 'No published announcements.';
    } else if (_selectedFilter == 'Draft') {
      message = 'No announcement drafts.';
    }
    if (provider.announcementError != null) {
      message = 'No available announcements. Pull to retry.';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 60,
        horizontal: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (provider.isLoadingAnnouncements)
            const CircularProgressIndicator(
              color: XiuTaColors.primary,
            )
          else ...[
            const Icon(
              Icons.campaign_outlined,
              size: 55,
              color: XiuTaColors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: XiuTaColors.secondaryInk,
                fontSize: 14,
              ),
            ),
          ],
        ],
      ),
    );
  }
}