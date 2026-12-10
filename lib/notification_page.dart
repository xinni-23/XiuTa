import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

class NotificationPage extends StatefulWidget {
  const NotificationPage({super.key});

  @override
  State<NotificationPage> createState() =>
      _NotificationPageState();
}

class _NotificationPageState extends State<NotificationPage> {
  // ==========================================
  // VARIABLES
  // ==========================================
  String _selectedFilter = 'All';

  final List<String> _filters = [
    'All',
    'Unread',
    'Announcements',
    'Report Updates',
  ];

  // ==========================================
  // INITIALIZE PAGE
  // ==========================================
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MaintenanceProvider>()
            .loadNotifications();
      }
    });
  }

  // ==========================================
  // SHOW SNACKBAR MESSAGE
  // ==========================================
  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ==========================================
  // MARK ALL NOTIFICATIONS AS READ
  // ==========================================
  Future<void> _markAllAsRead() async {
    final provider = context.read<MaintenanceProvider>();

    if (provider.unreadCount == 0 ||
        provider.isUpdatingNotification ||
        provider.isLoadingNotifications) {
      return;
    }

    final success = await provider.markAllNotificationsAsRead();

    if (!mounted) return;
    _showMessage(
      success
          ? 'All notifications marked as read.'
          : provider.notificationError ??
          'Could not update notifications.',
    );
  }

  // ==========================================
  // OPEN NOTIFICATION DETAILS
  // ==========================================
  Future<void> _openNotification(
      NotificationModel notification,
      ) async {
    final provider = context.read<MaintenanceProvider>();
    // Mark unread notification as read
    if (!notification.isRead &&
        !provider.isLoadingNotifications &&
        !provider.isUpdatingNotification) {
      final success = await provider.markNotificationAsRead(
        notification.id,
      );
      if (!mounted) return;
      if (!success) {
        _showMessage(
          provider.notificationError ??
              'Could not mark notification as read.',
        );
      }
    }
    if (!mounted) return;
    // Display details even when offline
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Icon(
              _notificationIcon(notification),
              color: XiuTaColors.primary,
              size: 26,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Notification Details',
                style: TextStyle(
                  color: XiuTaColors.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _notificationType(notification),
                style: const TextStyle(
                  color: XiuTaColors.primaryStrong,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                notification.title,
                style: const TextStyle(
                  color: XiuTaColors.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                notification.body,
                style: const TextStyle(
                  color: XiuTaColors.secondaryInk,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(
                color: XiuTaColors.border,
              ),
              const SizedBox(height: 8),
              Text(
                _formatDate(notification.createdAt),
                style: const TextStyle(
                  color: XiuTaColors.secondaryInk,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext),
            child: const Text(
              'Close',
              style: TextStyle(
                color: XiuTaColors.primaryStrong,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // NOTIFICATION ICON
  // ==========================================
  IconData _notificationIcon(
      NotificationModel notification,
      ) {
    if (notification.isAnnouncement) {
      return Icons.campaign_outlined;
    }
    if (notification.isNewReport) {
      return Icons.assignment_outlined;
    }
    if (notification.isReportUpdate) {
      return Icons.assignment_turned_in_outlined;
    }
    return Icons.notifications_outlined;
  }

  // ==========================================
  // NOTIFICATION TYPE LABEL
  // ==========================================
  String _notificationType(
      NotificationModel notification,
      ) {
    if (notification.isAnnouncement) {
      return 'Announcement';
    }
    if (notification.isNewReport) {
      return 'New Report';
    }
    if (notification.isReportUpdate) {
      return 'Report Update';
    }
    return 'Notification';
  }

  // ==========================================
  // FORMAT NOTIFICATION DATE
  // ==========================================
  String _formatDate(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) {
      return 'Unknown date';
    }
    final difference = DateTime.now().difference(date);
    if (difference.isNegative ||
        difference.inMinutes < 1) {
      return 'Just now';
    }
    if (difference.inMinutes < 60) {
      final minutes = difference.inMinutes;
      return minutes == 1
          ? '1 minute ago'
          : '$minutes minutes ago';
    }
    if (difference.inHours < 24) {
      final hours = difference.inHours;
      return hours == 1
          ? '1 hour ago'
          : '$hours hours ago';
    }
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatMediumDate(date);
  }

  // ==========================================
  // MAIN UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MaintenanceProvider>();
    final notifications = provider.filterNotifications(
      _selectedFilter,
    );
    final busy = provider.isLoadingNotifications || provider.isUpdatingNotification;
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: XiuTaColors.primary,
          onRefresh: provider.loadNotifications,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              16, 8, 16, 16,
            ),
            children: [
              // Back Button and Logo
              _buildHeader(),
              const SizedBox(height: 18),
              // Page Title
              const Text(
                'Notifications',
                style: TextStyle(
                  color: XiuTaColors.ink,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              // Unread Count and Mark All as Read
              _buildUnreadSummary(provider, busy),
              const SizedBox(height: 10),
              // Filter Buttons
              _buildFilters(),
              const SizedBox(height: 12),
              // Offline Cache or Error Message
              if (provider.notificationError != null)
                _buildMessage(
                  provider.notificationError!,
                )
              else if (provider.isNotificationCache)
                _buildMessage(
                  'Showing locally saved notifications.',
                ),
              // Loading Indicator
              if (busy)
                const LinearProgressIndicator(
                  color: XiuTaColors.primary,
                ),
              const SizedBox(height: 8),
              // Notification List
              if (notifications.isEmpty)
                _buildEmptyState(provider)
              else
                for (final notification in notifications)
                  _buildNotificationCard(notification),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // PAGE HEADER
  // ==========================================
  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: XiuTaColors.border,
            ),
          ),
          child: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              size: 18,
              color: XiuTaColors.ink,
            ),
          ),
        ),
        const Expanded(
          child: Center(
            child: XiuTaPageLogo(),
          ),
        ),
        const SizedBox(width: 48),
      ],
    );
  }

  // ==========================================
  // UNREAD SUMMARY
  // ==========================================
  Widget _buildUnreadSummary(
      MaintenanceProvider provider,
      bool busy,
      ) {
    final count = provider.unreadCount;
    return Row(
      children: [
        Expanded(
          child: Text(
            count == 1
                ? '1 unread notification'
                : '$count unread notifications',
            style: const TextStyle(
              color: XiuTaColors.secondaryInk,
              fontSize: 13,
            ),
          ),
        ),
        TextButton(
          onPressed: count == 0 || busy
              ? null
              : _markAllAsRead,
          child: Text(
            'Mark all as read',
            style: TextStyle(
              color: count == 0 || busy
                  ? XiuTaColors.secondaryInk
                  : XiuTaColors.primaryStrong,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // FILTER BUTTONS
  // ==========================================
  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _filters.map((filter) {
          final selected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter),
              selected: selected,
              showCheckmark: false,
              selectedColor: XiuTaColors.pinkCard,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected
                    ? XiuTaColors.primaryStrong
                    : XiuTaColors.secondaryInk,
                fontSize: 12,
                fontWeight: selected
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: selected
                      ? XiuTaColors.primary
                      : XiuTaColors.border,
                ),
              ),
              onSelected: (_) {
                setState(() {
                  _selectedFilter = filter;
                });
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // ==========================================
  // NOTIFICATION CARD
  // ==========================================
  Widget _buildNotificationCard(
      NotificationModel notification,
      ) {
    final unread = !notification.isRead;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: unread
            ? XiuTaColors.pinkCard
            : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(
            color: XiuTaColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openNotification(notification),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                // Notification Icon
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: XiuTaColors.primary
                        .withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _notificationIcon(notification),
                    color: XiuTaColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                // Notification Information
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [
                      // Notification Type
                      Text(
                        _notificationType(notification),
                        style: const TextStyle(
                          color: XiuTaColors.primaryStrong,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Notification Title
                      Text(
                        notification.title,
                        style: TextStyle(
                          color: XiuTaColors.ink,
                          fontSize: 15,
                          fontWeight: unread
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      // Notification Body
                      Text(
                        notification.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: XiuTaColors.secondaryInk,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Notification Time
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            size: 13,
                            color: XiuTaColors.secondaryInk,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _formatDate(
                                notification.createdAt,
                              ),
                              style: const TextStyle(
                                color:
                                XiuTaColors.secondaryInk,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Unread Indicator
                if (unread) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 9,
                    height: 9,
                    margin: const EdgeInsets.only(top: 5),
                    decoration: const BoxDecoration(
                      color: XiuTaColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // OFFLINE / ERROR MESSAGE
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
    String title = 'No notifications yet';
    String message = 'New notifications will appear here.';
    if (_selectedFilter == 'Unread') {
      title = "You're all caught up!";
      message = 'No unread notifications.';
    } else if (_selectedFilter == 'Announcements') {
      title = 'No announcements';
      message = 'Public announcements will appear here.';
    } else if (_selectedFilter == 'Report Updates') {
      title = 'No report updates';
      message = 'Your report progress will appear here.';
    }
    if (provider.notificationError != null) {
      title = 'No available notifications';
      message = 'Pull down to refresh and try again.';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 60,
        horizontal: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (provider.isLoadingNotifications)
            const CircularProgressIndicator(
              color: XiuTaColors.primary,
            )
          else ...[
            const Icon(
              Icons.notifications_none_outlined,
              color: XiuTaColors.primary,
              size: 65,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: XiuTaColors.ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: XiuTaColors.secondaryInk,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
}