import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/profile_page.dart';
import 'package:mad_assignment_xiuta/report_feedback.dart';
import 'package:mad_assignment_xiuta/report_progress.dart';
import 'package:mad_assignment_xiuta/draft_editor.dart';
import 'package:mad_assignment_xiuta/draft_model.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/notification_page.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({
    super.key,
    required this.service,
    required this.profile,
    required this.onSignOut,
  });

  final AccountService service;
  final AccountProfile profile;
  final Future<void> Function() onSignOut;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> with WidgetsBindingObserver {
  late AccountProfile _profile = widget.profile;
  late DatabaseService _databaseService;
  late Future<List<Map<String, dynamic>>> _reports;
  late Future<List<Draft>> _drafts;
  late MaintenanceProvider _notificationProvider;
  int _selectedIndex = 0;
  int _reportLoadVersion = 0;
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _syncingReports = false;
  bool _syncAgain = false;
  bool _editingQueuedReport = false;
  bool _reportRefreshFailed = false;
  bool _hasSavedReports = false;

  String? _reportCacheMessage(BuildContext context) {
    if (!_reportRefreshFailed) return null;
    if (!_hasSavedReports) {
      return 'No saved submitted reports. Connect to the Internet to refresh.';
    }
    // The shared banner already reports offline mode.
    if (OfflineStatus.of(context)) return null;
    return 'Unable to refresh. Showing saved reports.';
  }

  @override
  void initState() {
    super.initState();
    _databaseService = DatabaseService(
      ownerId: widget.profile.id,
    );
    // Initialize notification provider
    _notificationProvider = MaintenanceProvider(
      MaintenanceRepository(widget.profile.id),
    );
    // Load local and remote notifications
    unawaited(_notificationProvider.loadNotifications());
    _reports = _loadReports();
    _drafts = _loadDrafts();
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((results) {
      if (!mounted) return;
      if (results.any((r) => r != ConnectivityResult.none)) {
        unawaited(_syncPendingReports());
        // Refresh notifications when Internet reconnects.
        unawaited(_notificationProvider.loadNotifications());
      } else {
        setState(() => _reportRefreshFailed = true);
      }
    }, onError: (Object _) {});
    unawaited(_syncPendingReports());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncPendingReports());
      // Refresh notifications when returning to the app
      unawaited(_notificationProvider.loadNotifications());
    }
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _profile = widget.profile;
    if (oldWidget.profile.id != widget.profile.id) {
      _databaseService = DatabaseService(
        ownerId: widget.profile.id,
      );
      _notificationProvider.dispose();
      _reportRefreshFailed = false;
      _hasSavedReports = false;
      _notificationProvider = MaintenanceProvider(
        MaintenanceRepository(widget.profile.id),
      );
      unawaited(_notificationProvider.loadNotifications());
      _drafts = _loadDrafts();
      _reports = _loadReports();
    }
  }

  Future<List<Draft>> _loadDrafts() async {
    final rows = await _databaseService.read('report_drafts', orderBy: 'updated_at DESC, id DESC');
    return rows.map(Draft.fromMap).toList();
  }

  Future<List<OfflineReport>> _loadQueuedReports(DatabaseService store) async {
    final rows = await store.read('pending_reports', orderBy: 'created_at DESC');
    return rows.map(OfflineReport.fromMap).toList();
  }


  Future<List<Map<String, dynamic>>> _loadReports() async {
    final store = _databaseService;
    final version = ++_reportLoadVersion;
    List<Map<String, dynamic>> reports = [];
    bool hasCache = false;

    // Read submitted reports from SQLite first
    try {
      final cached =
      await store.readCachedJson('submitted_reports');

      if (cached is List) {
        hasCache = true;
        reports = cached
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      }
    } catch (error) {
      debugPrint('LOCAL REPORT LOAD FAILED: $error');
    }

    if (mounted &&
        version == _reportLoadVersion &&
        _databaseService.ownerId == store.ownerId) {
      setState(() => _hasSavedReports = hasCache);
    }

    // Combine submitted reports and queued reports
    final merged = await _mergePendingReports(
      reports,
      store,
    );
    // Refresh Supabase data in the background
    if (mounted && version == _reportLoadVersion) {
      unawaited(_refreshRemoteReports(store, version));
    }
    return merged;
  }

  Future<void> _refreshRemoteReports(
      DatabaseService store,
      int version,
      ) async {
    try {
      final connectivity =
      await _connectivity.checkConnectivity();

      if (connectivity.every(
            (result) => result == ConnectivityResult.none,
      )) {
        if (mounted && version == _reportLoadVersion &&
            _databaseService.ownerId == store.ownerId) {
          setState(() => _reportRefreshFailed = true);
        }
        return;
      }

      if (widget.service.auth.currentUser?.id !=
          store.ownerId) {
        return;
      }

      final rows = await widget.service.supabase
          .from('facility_reports')
          .select(
        'id, client_request_id, report_code, '
            'description, photo_path, status, created_at, updated_at, '
            '${AccountService.reportFacilityColumns}',
      )
          .eq('reporter_id', store.ownerId)
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 10));

      final reports =
      List<Map<String, dynamic>>.from(rows);

      if (!mounted ||
          version != _reportLoadVersion ||
          _databaseService.ownerId != store.ownerId) {
        return;
      }

      // Update SQLite cache
      try {
        await store.cacheJson(
          'submitted_reports',
          reports,
        );
      } catch (error) {
        debugPrint('REPORT CACHE ERROR: $error');
      }

      final merged = await _mergePendingReports(
        reports,
        store,
      );

      if (!mounted ||
          version != _reportLoadVersion ||
          _databaseService.ownerId != store.ownerId) {
        return;
      }

      // Display latest report statuses
      setState(() {
        _reports = Future.value(merged);
        _hasSavedReports = true;
        _reportRefreshFailed = false;
      });

      debugPrint(
        'REPORT LOAD SUCCESS: ${reports.length} reports',
      );
    } catch (error) {
      debugPrint('REMOTE REPORT LOAD FAILED: $error');
      if (mounted && version == _reportLoadVersion &&
          _databaseService.ownerId == store.ownerId) {
        setState(() => _reportRefreshFailed = true);
      }
    }
  }

  Future<List<Map<String, dynamic>>> _mergePendingReports(
      List<Map<String, dynamic>> reports,
      DatabaseService store,
      ) async {
    try {
      final pending = await _loadQueuedReports(store);
      final remoteIds = reports
          .map((report) => report['client_request_id'])
          .whereType<String>()
          .toSet();
      final merged = <Map<String, dynamic>>[
        ...reports,
        ...pending
            .where(
              (report) =>
          !remoteIds.contains(report.requestId),
        )
            .map((report) => report.toReportMap()),
      ];
      merged.sort((a, b) {
        final aDate = DateTime.tryParse(
          a['created_at'] as String? ?? '',
        );
        final bDate = DateTime.tryParse(
          b['created_at'] as String? ?? '',
        );
        return (bDate ?? DateTime(0))
            .compareTo(aDate ?? DateTime(0));
      });
      return merged;
    } catch (error) {
      debugPrint('MERGE REPORTS FAILED: $error');
      return reports;
    }
  }

  Future<void> _syncPendingReports({bool showResult = false}) async {
    if (_syncingReports || _editingQueuedReport) {
      if (showResult) {
        _syncAgain = true;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Report saved locally and waiting to sync.')),
          );
        }
      }
      return;
    }
    _syncingReports = true;
    final store = _databaseService;
    int synced = 0;
    int duplicates = 0;
    bool hasPending = false;
    try {
      final connectivity = await _connectivity.checkConnectivity();
      if (connectivity.any((result) => result != ConnectivityResult.none)) {
        final pending = await _loadQueuedReports(store);
        for (final report in pending) {
          if (!mounted || widget.service.auth.currentUser?.id != store.ownerId) break;
          try {
            await widget.service.syncQueuedReport(store, report);
            synced++;
          } on DuplicateReportException {
            try {
              await widget.service.restoreDuplicateReportAsDraft(store, report);
              duplicates++;
            } catch (error) {
              // A failed SQLite transaction keeps the entire queue entry.
              debugPrint('Could not restore duplicate draft: $error');
            }
          } catch (error, stackTrace) {
            debugPrint('SYNC FAILED: ${report.requestId}: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
        }
      }
      hasPending = (await _loadQueuedReports(store)).isNotEmpty;
    } catch (_) {
      // Keep queued reports locally and retry on the next connection/resume.
      hasPending = true;
    } finally {
      if (mounted && _databaseService.ownerId == store.ownerId) {
        setState(() {
          _reports = _loadReports();
          if (duplicates > 0) _drafts = _loadDrafts();
        });
        if (duplicates > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('A matching report is already pending or in progress. '
                  'Your duplicate report was not submitted and has been saved to Drafts.'),
            ),
          );
        } else if (showResult && (hasPending || synced > 0)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(hasPending
                  ? 'Some reports are saved locally and waiting to sync.'
                  : 'Report submitted successfully.'),
            ),
          );
        }
      }
      _syncingReports = false;
      if (_syncAgain && mounted && !_editingQueuedReport) {
        _syncAgain = false;
        unawaited(_syncPendingReports(showResult: true));
      }
    }
  }

  void _reloadReports() {
    setState(() {
      _reports = _loadReports();
    });
    unawaited(_syncPendingReports());
  }

  void _reloadDrafts() {
    setState(() {
      _drafts = _loadDrafts();
    });
  }

  Future<void> _openDraftEditor([Draft? draft]) async {
    final exit = await Navigator.of(context).push<DraftEditorExit>(
      MaterialPageRoute<DraftEditorExit>(
        builder: (_) => DraftEditor(
          store: _databaseService,
          service: widget.service,
          draft: draft,
          bottomNavigationBarBuilder: (onSelected) => _StudentNavigationBar(
            selectedIndex: draft == null ? 2 : 3,
            onSelected: onSelected,
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (exit == null) {
      // Facility options may have refreshed while the editor was open.
      _reloadReports();
      return;
    }

    final result = exit.result;
    final destination = exit.destination;
    if (destination != null) {
      // The editor saves its draft before returning here.
      if (result == DraftEditorResult.saved) {
        // Selecting Drafts reloads the list itself.
        if (destination != 3) _reloadDrafts();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report saved to Drafts.')),
        );
      }
      await _selectDestination(destination);
      return;
    }

    if (result != null) {
      setState(() {
        final wasSubmitted =
            result == DraftEditorResult.submitted ||
                result == DraftEditorResult.submittedOffline;
        _selectedIndex = wasSubmitted ? 1 : 3;
        _drafts = _loadDrafts();
        if (wasSubmitted) _reports = _loadReports();
      });
      if (result == DraftEditorResult.submittedOffline) {
        // The sync function reports the actual outcome, including duplicates.
        await _syncPendingReports(showResult: true);
      }
    }
  }

  Future<void> _deleteDraft(Draft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this draft?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || draft.id == null) return;
    try {
      await _databaseService.delete('report_drafts', 'id = ?', [draft.id!]);
      _reloadDrafts();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete the draft. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _showNotifications() async {
    final provider = _notificationProvider;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: const NotificationPage(),
        ),
      ),
    );
    if (!mounted || provider != _notificationProvider) return;
    await provider.loadNotifications();
  }

  Future<void> _editProfile() async {
    final updated = await Navigator.of(context).push<AccountProfile>(
      MaterialPageRoute(
        builder: (_) =>
            EditProfilePage(service: widget.service, profile: _profile),
      ),
    );
    if (!mounted) return;
    if (updated != null) {
      setState(() => _profile = updated);
      return;
    }
    try {
      final profile = await widget.service.currentProfile();
      if (mounted && profile != null) setState(() => _profile = profile);
    } catch (_) {
      // The profile page itself reports editing errors.
    }
  }

  Future<void> _selectDestination(int index) async {
    if (index == 2) {
      await _openDraftEditor();
      return;
    }
    setState(() => _selectedIndex = index);
    if (index == 0 || index == 1) _reloadReports();
    if (index == 3) _reloadDrafts();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      body: SafeArea(child: _body()),
      bottomNavigationBar: _StudentNavigationBar(
        selectedIndex: _selectedIndex,
        onSelected: _selectDestination,
      ),
    );
  }

  Widget _body() => switch (_selectedIndex) {
    0 => _home(),
    1 => _history(),
    3 => _draftList(),
    4 => _profileTab(),
    _ => _home(),
  };

  Widget _home() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _reports,
    builder: (context, snapshot) {
      final reports = snapshot.data ?? const <Map<String, dynamic>>[];
      final cacheMessage = _reportCacheMessage(context);
      final total = reports.length;
      final inProgress = reports
          .where((r) => r['status'] == 'in_progress')
          .length;
      final complete = reports.where((r) => r['status'] == 'completed').length;

      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
        children: [
          ChangeNotifierProvider.value(
            value: _notificationProvider,
            child: Consumer<MaintenanceProvider>(
              builder: (context, provider, child) {
                return _HomeHeader(
                  onNotifications: _showNotifications,
                  unreadCount: provider.unreadCount,
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Hello, ${_profile.name}! ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: XiuTaColors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            "Let's keep our campus better together!",
            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 14),
          ),
          const SizedBox(height: 18),
          if (cacheMessage != null) ...[
            OfflineNotice(cacheMessage),
            const SizedBox(height: 10),
          ],
          const _WelcomeCard(),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'My Reports',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: XiuTaColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _selectDestination(1),
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'Total Reports',
                  value: total,
                  icon: Icons.assignment_outlined,
                  color: XiuTaColors.primaryStrong,
                  background: XiuTaColors.pinkCard,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  label: 'In Progress',
                  value: inProgress,
                  icon: Icons.build_outlined,
                  color: XiuTaColors.inProgress,
                  background: const Color(0xFFEAF3FC),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryCard(
                  label: 'Complete',
                  value: complete,
                  icon: Icons.verified_outlined,
                  color: XiuTaColors.completed,
                  background: const Color(0xFFECF8F0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (snapshot.connectionState == ConnectionState.waiting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            _NoReports(onAdd: _openDraftEditor)
          else if (reports.isEmpty)
              _NoReports(onAdd: _openDraftEditor)
            else
              for (final report in reports.take(2))
                _ReportTile(
                  report: report,
                  onTap: () => _showReportDetails(report),
                ),
        ],
      );
    },
  );

  Widget _history() => _ReportsPage(
    reports: _reports,
    cacheMessage: _reportCacheMessage(context),
    onRetry: _reloadReports,
    onOpen: _showReportDetails,
  );

  Widget _draftList() => _DraftsPage(
    drafts: _drafts,
    onRefresh: _reloadDrafts,
    onAdd: _openDraftEditor,
    onEdit: _openDraftEditor,
    onDelete: _deleteDraft,
  );

  Widget _profileTab() => _ProfileTab(
    service: widget.service,
    profile: _profile,
    onEditProfile: _editProfile,
    onChangePassword: () => openChangePassword(context, widget.service),
    onSignOut: widget.onSignOut,
  );

  // Save status/name changes without overwriting other, more recently
  // refreshed report fields. Invalidate older in-flight list refreshes.
  Future<void> _reportChanged(
      Map<String, dynamic> report,
      Map<String, dynamic> changes,
      ) async {
    if (!mounted) return;
    final store = _databaseService;
    final version = ++_reportLoadVersion;
    try {
      final cached = await store.readCachedJson('submitted_reports');
      final rows = cached is List
          ? cached.whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];
      final index = rows.indexWhere((row) => row['id'] == report['id']);
      if (index == -1) {
        rows.add(report);
      } else {
        rows[index] = {...rows[index], ...changes};
      }
      if (!mounted || _databaseService.ownerId != store.ownerId) return;
      await store.cacheJson('submitted_reports', rows);
    } catch (error) {
      debugPrint('Could not cache updated report: $error');
    }
    if (mounted && _databaseService.ownerId == store.ownerId) {
      // Keep the confirmed status visible even if SQLite cannot be updated.
      final previous = _reports;
      setState(() {
        _reports = previous.then((rows) {
          final latest = rows.where((row) => row['id'] == report['id']).toList();
          if (latest.isEmpty) return [report, ...rows];
          return rows.map((row) => row['id'] == report['id']
              ? {...row, ...changes} : row).toList();
        });
      });
      if (version == _reportLoadVersion &&
          !OfflineStatus.of(context, listen: false)) {
        unawaited(_refreshRemoteReports(store, version));
      }
    }
  }

  Future<void> _showReportDetails(Map<String, dynamic> report) async {
    if (report['is_offline_pending'] == true) {
      await _editQueuedReport(report);
      return;
    }
    final ownerId = _databaseService.ownerId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (detailsContext) => _ReportDetailsPage(
          service: widget.service,
          report: report,
          onReportChanged: (updated, changes) async {
            if (mounted && _databaseService.ownerId == ownerId) {
              await _reportChanged(updated, changes);
            }
          },
          bottomNavigationBar: _StudentNavigationBar(
            selectedIndex: 1,
            onSelected: (index) {
              Navigator.of(detailsContext).pop();
              if (index == 2) {
                Future<void>.delayed(Duration.zero, () {
                  if (mounted) _openDraftEditor();
                });
              } else {
                _selectDestination(index);
              }
            },
          ),
        ),
      ),
    );
  }

  Future<void> _editQueuedReport(
      Map<String, dynamic> report,
      ) async {
    if (_syncingReports || _editingQueuedReport) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for synchronization.'),
        ),
      );
      return;
    }

    final store = _databaseService;
    final service = widget.service;
    _editingQueuedReport = true;

    try {
      // Find the original local report
      final queued = await _loadQueuedReports(store);
      final matches = queued.where(
            (item) => item.requestId == report['client_request_id'],
      );

      if (matches.isEmpty) {
        throw StateError('Local report not found.');
      }
      final original = matches.first;

      // Make sure the report has not already been submitted
      final existing = await service.supabase
          .from('facility_reports')
          .select('id')
          .eq('reporter_id', store.ownerId)
          .eq('client_request_id', original.requestId)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));

      if (existing != null) {
        throw StateError(
          'This report has already been submitted.',
        );
      }

      // Retrieve active facilities
      final locations = await service.supabase
          .from('facility_locations')
          .select('id, name')
          .eq('is_active', true)
          .order('name')
          .timeout(const Duration(seconds: 10));
      final rooms = await service.supabase
          .from('facility_rooms')
          .select('id, location_id, name')
          .eq('is_active', true)
          .order('name')
          .timeout(const Duration(seconds: 10));
      final categories = await service.supabase
          .from('facility_categories')
          .select('id, name')
          .eq('is_active', true)
          .order('name')
          .timeout(const Duration(seconds: 10));
      final assignments = await service.supabase
          .from('facility_room_categories')
          .select('room_id, category_id')
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      String? locationId = original.locationId;
      String? roomId = original.roomId;
      String? categoryId = original.categoryId;
      final changes = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final availableRooms = rooms.where(
                    (row) => row['location_id'] == locationId,
              ).toList();
              final categoryIds = assignments
                  .where(
                    (row) => row['room_id'] == roomId,
              )
                  .map((row) => row['category_id'])
                  .toSet();

              final availableCategories = categories.where(
                    (row) => categoryIds.contains(row['id']),
              ).toList();

              Widget dropdown(String label, String? selected, List<Map<String, dynamic>> options, ValueChanged<String?> onChanged,) {
                return DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: options.any(
                        (row) => row['id'] == selected,
                  )
                      ? selected
                      : null,
                  decoration: InputDecoration(
                    labelText: label,
                  ),
                  items: options.map((row) {
                    return DropdownMenuItem<String>(
                      value: row['id'] as String,
                      child: Text(row['name'] as String),
                    );
                  }).toList(),
                  onChanged: onChanged,
                );
              }

              return AlertDialog(
                title: const Text('Edit Queued Report'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Update the facility selection '
                            'before submitting your report.',
                      ),
                      const SizedBox(height: 12),
                      Text(original.description),
                      const SizedBox(height: 12),
                      dropdown(
                        'Venue',
                        locationId,
                        locations,
                            (value) {
                          setDialogState(() {
                            locationId = value;
                            roomId = null;
                            categoryId = null;
                          });
                        },
                      ),
                      dropdown(
                        'Class / Room',
                        roomId,
                        availableRooms,
                            (value) {
                          setDialogState(() {
                            roomId = value;
                            categoryId = null;
                          });
                        },
                      ),
                      dropdown(
                        'Category',
                        categoryId,
                        availableCategories,
                            (value) {
                          setDialogState(() {
                            categoryId = value;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Your original description and '
                            'photos will be kept.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () {
                      final validLocation = locations.any(
                            (row) => row['id'] == locationId,
                      );
                      final validRoom = availableRooms.any(
                            (row) => row['id'] == roomId,
                      );
                      final validCategory =
                      availableCategories.any(
                            (row) => row['id'] == categoryId,
                      );
                      if (!validLocation ||
                          !validRoom ||
                          !validCategory) {
                        return;
                      }
                      Navigator.pop(dialogContext, {
                        'location_id': locationId,
                        'room_id': roomId,
                        'category_id': categoryId,
                        'location_name': locations.firstWhere(
                              (row) => row['id'] == locationId,
                        )['name'],
                        'room_name': availableRooms.firstWhere(
                              (row) => row['id'] == roomId,
                        )['name'],
                        'category_name':
                        availableCategories.firstWhere(
                              (row) => row['id'] == categoryId,
                        )['name'],
                      });
                    },
                    child: const Text('Save & Retry'),
                  ),
                ],
              );
            },
          );
        },
      );
      if (!mounted || changes == null) return;
      if (service.auth.currentUser?.id != store.ownerId ||
          _databaseService.ownerId != store.ownerId) {
        return;
      }

      // Do not change a queued report to an already reported combination.
      await service.checkReportDuplicate(
        locationId: changes['location_id'] as String,
        roomId: changes['room_id'] as String,
        categoryId: changes['category_id'] as String,
      );
      final otherQueued = await store.read(
        'pending_reports',
        where: 'request_id <> ? AND location_id = ? AND room_id = ? AND category_id = ?',
        whereArgs: [
          original.requestId,
          changes['location_id'],
          changes['room_id'],
          changes['category_id'],
        ],
      );
      if (otherQueued.isNotEmpty) {
        throw const DuplicateReportException(
          'You already have a matching report waiting to sync.',
        );
      }
      if (!mounted || service.auth.currentUser?.id != store.ownerId) return;

      // Update only the selected facility fields
      final db = await store.database;
      final count = await db.update(
        'pending_reports',
        changes,
        where: 'owner_id = ? AND request_id = ?',
        whereArgs: [
          store.ownerId,
          original.requestId,
        ],
      );
      if (count != 1) {
        throw StateError('Could not update local report.');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report updated. Retrying sync.'),
        ),
      );
    } on DuplicateReportException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (error) {
      debugPrint('EDIT QUEUED REPORT FAILED: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not edit this report. '
                  'Check your Internet connection and refresh.',
            ),
          ),
        );
      }
    } finally {
      _editingQueuedReport = false;
      if (mounted && _databaseService.ownerId == store.ownerId) {
        _reloadReports();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    _notificationProvider.dispose();
    super.dispose();
  }
}

class _ReportDetailsPage extends StatefulWidget {
  const _ReportDetailsPage({
    required this.service,
    required this.report,
    required this.onReportChanged,
    this.bottomNavigationBar,
  });
  final AccountService service;
  final Map<String, dynamic> report;
  final Future<void> Function(
      Map<String, dynamic> report,
      Map<String, dynamic> changes,
      ) onReportChanged;
  final Widget? bottomNavigationBar;

  @override
  State<_ReportDetailsPage> createState() => _ReportDetailsPageState();
}

class _SavedReportHistory {
  const _SavedReportHistory(this.events, {
    required this.available, required this.cached,
  });

  final List<Map<String, dynamic>> events;
  final bool available;
  final bool cached;
}

class _ReportDetailsPageState extends State<_ReportDetailsPage> {
  late final Map<String, dynamic> _report = Map.of(widget.report);
  bool _checkingStatus = false;
  late Future<_SavedReportHistory> _history = _loadHistory();
  late Future<List<String?>> _photoUrls = _loadPhotos();
  bool? _lastOffline;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final offline = OfflineStatus.of(context);
    if (!offline && _lastOffline != false) {
      if (_lastOffline == true) {
        _history = _loadHistory();
        _photoUrls = _loadPhotos();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_refreshStatus());
      });
    }
    _lastOffline = offline;
  }

  Future<void> _applyStatus(Map<String, dynamic> status) async {
    if (!mounted) return;
    final statusChanged = _report['status'] != status['status'];
    final changes = <String, dynamic>{};
    for (final entry in status.entries) {
      final value = entry.value;
      // Compare the linked names, even when the report status is unchanged.
      // A missing/inaccessible relation must not erase a known cached name.
      if (entry.key == 'facility_locations' ||
          entry.key == 'facility_rooms' ||
          entry.key == 'facility_categories') {
        final old = _report[entry.key];
        if (value is Map && value['name'] is String &&
            (old is! Map || old['name'] != value['name'])) {
          changes[entry.key] = value;
        }
      } else if (_report[entry.key] != value) {
        changes[entry.key] = value;
      }
    }
    if (changes.isEmpty) return;
    setState(() {
      _report.addAll(changes);
      if (statusChanged) _history = _loadHistory();
    });
    await widget.onReportChanged(Map<String, dynamic>.of(_report), changes);
  }

  Future<void> _refreshStatus() async {
    if (_checkingStatus ||
        OfflineStatus.of(context, listen: false)) return;
    setState(() => _checkingStatus = true);
    try {
      final latest = await widget.service.getOwnReportStatus(_report['id'] as String);
      if (latest != null && mounted) await _applyStatus(latest);
    } catch (_) {
      // Keep saved report details if the server cannot be reached.
    } finally {
      if (mounted) setState(() => _checkingStatus = false);
    }
  }

  Future<_SavedReportHistory> _loadHistory() async {
    final offline = OfflineStatus.of(context, listen: false);
    final ownerId = widget.service.auth.currentUser?.id;
    final reportId = widget.report['id'] as String;
    if (ownerId == null) {
      return const _SavedReportHistory([], available: false, cached: true);
    }
    final store = DatabaseService(ownerId: ownerId);
    final key = 'report_progress_$reportId';
    List<Map<String, dynamic>>? saved;
    try {
      final cached = await store.readCachedJson(key);
      if (cached is List) {
        saved = cached.whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row)).toList();
      }
    } catch (_) {
      // The report itself may still be available from the report list.
    }

    if (!offline && mounted) {
      try {
        final rows = await widget.service.supabase
            .from('report_status_history')
            .select('old_status,new_status,remark,created_at')
            .eq('report_id', reportId)
            .order('created_at')
            .timeout(const Duration(seconds: 10));
        final events = reportProgressUpdates(
          rows, (row) => row['new_status'] as String?,
        );
        if (widget.service.auth.currentUser?.id != ownerId) {
          return const _SavedReportHistory([], available: false, cached: true);
        }
        try {
          await store.cacheJson(key, events);
        } catch (_) {}
        return _SavedReportHistory(events, available: true, cached: false);
      } catch (error) {
        debugPrint('Report progress refresh failed: $error');
      }
    }
    if (widget.service.auth.currentUser?.id != ownerId) {
      return const _SavedReportHistory([], available: false, cached: true);
    }
    return _SavedReportHistory(
      saved ?? [], available: saved != null, cached: true,
    );
  }

  Future<List<String?>> _loadPhotos() async {
    if (OfflineStatus.of(context, listen: false)) return [];
    final paths = <String>{};

    // Retrieve original single photo
    final legacy = widget.report['photo_path'];

    if (legacy is String && legacy.isNotEmpty) {
      paths.add(legacy);
    }

    // Retrieve multiple photos separately
    try {
      final rows = await widget.service.supabase
          .from('report_photos')
          .select('photo_path, created_at')
          .eq('report_id', widget.report['id'] as String)
          .order('created_at')
          .timeout(const Duration(seconds: 10));
      for (final row in rows) {
        final path = row['photo_path'];

        if (path is String && path.isNotEmpty) {
          paths.add(path);
        }
      }
    } catch (error) {
      debugPrint('REPORT PHOTOS LOAD FAILED: $error');
    }

    // Generate signed URLs
    return Future.wait(
      paths.map((path) async {
        try {
          return await widget.service.supabase.storage
              .from('report-photos')
              .createSignedUrl(path, 3600);
        } catch (error) {
          debugPrint('PHOTO URL ERROR: $error');
          return null;
        }
      }),
    );
  }


  Widget _photoGallery() =>
      OfflineStatus.of(context)
          ? const Text('Photos require an Internet connection.')
          : FutureBuilder<List<String?>>(
        future: _photoUrls,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final urls = snapshot.data ?? [];
          if (urls.isEmpty) return const Text('No photos attached');
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Attached photos (${urls.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800)
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, crossAxisSpacing: 8, mainAxisSpacing: 8),
                  itemCount: urls.length,
                  itemBuilder: (context, index) {
                    final url = urls[index];
                    return ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          onTap: url == null ? null : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => _StudentPhotoViewer(urls: urls, initialIndex: index)
                              )
                          ),
                          child: url == null ? const Icon(Icons.broken_image_outlined) : Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)
                          ),
                        )
                    );
                  },
                ),
                const SizedBox(height: 5),
                const Text('Tap a photo to enlarge'),
              ]
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final offline = OfflineStatus.of(context);
    final location =
        (report['facility_locations'] as Map?)?['name'] as String? ?? '';
    final room = (report['facility_rooms'] as Map?)?['name'] as String? ?? '';
    final category =
        (report['facility_categories'] as Map?)?['name'] as String? ??
            'Facility issue';
    final created = DateTime.tryParse(
      report['created_at'] as String? ?? '',
    )?.toLocal();
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      bottomNavigationBar: widget.bottomNavigationBar,
      appBar: AppBar(
        backgroundColor: XiuTaColors.background,
        centerTitle: true,
        title: const XiuTaPageLogo(),
        actions: [
          IconButton(
            tooltip: 'Refresh report',
            onPressed: offline || _checkingStatus
                ? null
                : _refreshStatus,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const Text(
            'Report Details',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: XiuTaColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'View the full details and progress of your report.',
            style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk),
          ),
          const SizedBox(height: 12),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.home_repair_service_outlined, color: XiuTaColors.primary, size: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  report['report_code'] as String? ?? 'Report',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              _StatusPill(
                                status: report['status'] as String? ?? '',
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            category,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: XiuTaColors.ink,
                            ),
                          ),
                          Text(
                            [
                              location,
                              room,
                            ].where((value) => value.isNotEmpty).join(' · '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: XiuTaColors.secondaryInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Description',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  report['description'] as String? ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(child: _photoGallery()),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Report Information',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                _infoLine('Report ID', report['report_code'] as String? ?? '—'),
                _infoLine(
                  'Submitted',
                  created == null
                      ? '—'
                      : MaterialLocalizations.of(
                    context,
                  ).formatFullDate(created),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          _detailCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Report Progress',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<_SavedReportHistory>(
                  future: _history,
                  builder: (context, snapshot) {
                    final history = snapshot.data;
                    if (history == null &&
                        snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }
                    if (history == null || !history.available) {
                      return Text(
                        'Full progress is unavailable. Last saved status: '
                            '${_statusLabel(report['status'] as String? ?? '')}.',
                      );
                    }
                    final events = history.events;
                    final steps = <Map<String, dynamic>>[
                      {
                        'new_status': 'pending',
                        'created_at': report['created_at'],
                        'remark':
                        'Your report was submitted and is pending review.',
                      },
                      ...events,
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (history.cached && !offline) ...[
                          const OfflineNotice('Showing saved report progress.'),
                          const SizedBox(height: 8),
                        ],
                        for (var index = 0; index < steps.length; index++)
                          _progressLine(
                            context,
                            steps[index],
                            index == steps.length - 1,
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          if (report['status'] == 'completed') ...[
            const SizedBox(height: 12),
            if (offline) ...[
              const OfflineNotice('An Internet connection is needed to submit feedback.'),
              const SizedBox(height: 8),
            ],
            ReportFeedback(
              key: ValueKey(report['id']),
              client: widget.service.supabase,
              reportId: report['id'] as String,
              readOnly: offline,
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailCard({required Widget child}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: child,
  );

  Widget _infoLine(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: XiuTaColors.secondaryInk,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: XiuTaColors.ink,
          ),
        ),
      ],
    ),
  );

  Widget _progressLine(
      BuildContext context,
      Map<String, dynamic> item,
      bool last,
      ) {
    final status = item['new_status'] as String? ?? 'pending';
    final at = DateTime.tryParse(
      item['created_at'] as String? ?? '',
    )?.toLocal();
    final color = status == 'completed'
        ? XiuTaColors.completed
        : status == 'rejected'
        ? XiuTaColors.rejected
        : status == 'in_progress'
        ? XiuTaColors.inProgress
        : XiuTaColors.pending;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Column(
            children: [
              Icon(Icons.check_circle, size: 16, color: color),
              if (!last)
                Container(width: 2, height: 30, color: XiuTaColors.border),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _statusLabel(status),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (at != null)
                  Text(
                    MaterialLocalizations.of(context).formatShortDate(at),
                    style: const TextStyle(
                      fontSize: 10,
                      color: XiuTaColors.secondaryInk,
                    ),
                  ),
                if ((item['remark'] as String? ?? '').isNotEmpty)
                  Text(
                    item['remark'] as String,
                    style: const TextStyle(
                      fontSize: 10,
                      color: XiuTaColors.secondaryInk,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.onNotifications,
    required this.unreadCount,
  });

  final VoidCallback onNotifications;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // XiuTa logo
          const Center(
            child: XiuTaPageLogo(),
          ),
          // Notification bell
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Notifications',
              onPressed: onNotifications,
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                backgroundColor: XiuTaColors.primaryStrong,
                textColor: Colors.white,
                label: Text(
                  unreadCount > 99
                      ? '99+'
                      : '$unreadCount',
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  color: XiuTaColors.pinkBright,
                  size: 25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
    decoration: BoxDecoration(
      color: XiuTaColors.pinkCard,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fix It? Xiu Ta!',
          style: TextStyle(
            color: XiuTaColors.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'XiuTa!',
          style: TextStyle(
            color: XiuTaColors.primary,
            fontSize: 27,
            height: 1.05,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
          ),
        ),
        SizedBox(height: 5),
        Text(
          'A smarter campus,\nfor a better tomorrow.',
          style: TextStyle(
            color: XiuTaColors.secondaryInk,
            fontSize: 12,
            height: 1.3,
          ),
        ),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 65),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 9.5),
              ),
              const SizedBox(height: 2),
              Text(
                '$value',
                style: TextStyle(
                  color: color,
                  fontSize: 18,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, required this.onTap});
  final Map<String, dynamic> report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final code = report['report_code'] as String? ?? 'Report';
    final description = (report['description'] as String? ?? '').trim();
    final status = report['status'] as String? ?? '';
    final date = DateTime.tryParse(report['created_at'] as String? ?? '');
    final location = report['facility_locations'] is Map
        ? (report['facility_locations']['name'] as String? ?? '')
        : '';
    final room = report['facility_rooms'] is Map
        ? (report['facility_rooms']['name'] as String? ?? '')
        : '';
    final category = report['facility_categories'] is Map
        ? (report['facility_categories']['name'] as String? ?? '')
        : '';
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: XiuTaColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: XiuTaColors.pinkPale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.home_repair_service_outlined,
                  color: XiuTaColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _StatusPill(
                          status: report['is_offline_pending'] == true
                              ? 'offline'
                              : status,
                        ),
                        const Spacer(),
                        if (date != null)
                          Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatShortDate(date),
                            style: const TextStyle(
                              fontSize: 10,
                              color: XiuTaColors.secondaryInk,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      category.isNotEmpty
                          ? category
                          : (description.isEmpty ? code : description),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: XiuTaColors.ink,
                      ),
                    ),
                    Text(
                      [location, room]
                          .where((value) => value.isNotEmpty)
                          .join(' · ')
                          .isNotEmpty
                          ? [
                        location,
                        room,
                      ].where((value) => value.isNotEmpty).join(' · ')
                          : code,
                      style: const TextStyle(
                        fontSize: 11,
                        color: XiuTaColors.secondaryInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'completed' => XiuTaColors.completed,
      'in_progress' => XiuTaColors.inProgress,
      'rejected' => XiuTaColors.rejected,
      'offline' => XiuTaColors.primaryStrong,
      _ => XiuTaColors.pending,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'in_progress' => 'In Progress',
  'completed' => 'Complete',
  'rejected' => 'Rejected',
  'pending' => 'Pending',
  'offline' => 'Waiting to sync',
  _ => status.replaceAll('_', ' '),
};

class _NoReports extends StatelessWidget {
  const _NoReports({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Row(
      children: [
        const Icon(Icons.assignment_outlined, color: XiuTaColors.primary),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'No reports yet. Start by reporting a facility issue.',
            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 12),
          ),
        ),
        IconButton(
          tooltip: 'Create a report draft',
          onPressed: onAdd,
          icon: const Icon(Icons.add_circle, color: XiuTaColors.primary),
        ),
      ],
    ),
  );
}

class _ReportsPage extends StatefulWidget {
  const _ReportsPage({
    required this.reports,
    required this.onRetry,
    required this.onOpen,
    this.cacheMessage,
  });
  final Future<List<Map<String, dynamic>>> reports;
  final String? cacheMessage;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  State<_ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<_ReportsPage> {
  final _search = TextEditingController();
  String _status = 'All Reports';
  static const _filters = [
    'All Reports',
    'Pending',
    'In Progress',
    'Completed',
    'Rejected',
    'Waiting to Sync',
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.reports,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Map<String, dynamic>>[];
      final query = _search.text.trim().toLowerCase();
      final filtered = rows.where((row) {
        final status = row['status'] as String? ?? '';
        final isOffline = row['is_offline_pending'] == true;
        final statusMatches =
            _status == 'All Reports' ||
                (_status == 'Waiting to Sync' && isOffline) ||
                (!isOffline &&
                    ((_status == 'Pending' && status == 'pending') ||
                        (_status == 'In Progress' && status == 'in_progress') ||
                        (_status == 'Completed' && status == 'completed') ||
                        (_status == 'Rejected' && status == 'rejected')));
        final searchable = [
          row['report_code'],
          row['description'],
          (row['facility_categories'] as Map?)?['name'],
          (row['facility_locations'] as Map?)?['name'],
          (row['facility_rooms'] as Map?)?['name'],
        ].whereType<Object>().join(' ').toLowerCase();
        return statusMatches && (query.isEmpty || searchable.contains(query));
      }).toList();
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: XiuTaPageLogo()),
                  const SizedBox(height: 4),
                  const Text(
                    'My Reports',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: XiuTaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Track and review all your submitted reports.',
                    style: TextStyle(
                      color: XiuTaColors.secondaryInk,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.cacheMessage != null) ...[
                    OfflineNotice(widget.cacheMessage!),
                    const SizedBox(height: 10),
                  ],
                  Wrap(
                    spacing: 7,
                    children: [
                      for (final filter in _filters)
                        ChoiceChip(
                          label: Text(filter),
                          selected: _status == filter,
                          onSelected: (_) => setState(() => _status = filter),
                          selectedColor: XiuTaColors.primary,
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            fontSize: 11,
                            color: _status == filter
                                ? Colors.white
                                : XiuTaColors.ink,
                          ),
                          side: BorderSide(
                            color: _status == filter
                                ? XiuTaColors.primary
                                : XiuTaColors.border,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search reports...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        tooltip: 'Refresh reports',
                        onPressed: widget.onRetry,
                        icon: const Icon(Icons.filter_list),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('No reports yet.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: widget.onRetry,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else if (filtered.isEmpty)
              SliverFillRemaining(
                child: Center(
                  child: Text(
                    rows.isEmpty
                        ? 'Your reports will appear here.'
                        : 'No reports match these filters.',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => _ReportTile(
                    report: filtered[index],
                    onTap: () => widget.onOpen(filtered[index]),
                  ),
                ),
              ),
        ],
      );
    },
  );
}

class _DraftsPage extends StatefulWidget {
  const _DraftsPage({
    required this.drafts,
    required this.onRefresh,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });
  final Future<List<Draft>> drafts;
  final VoidCallback onRefresh;
  final ValueChanged<Draft?> onAdd;
  final ValueChanged<Draft> onEdit;
  final ValueChanged<Draft> onDelete;

  @override
  State<_DraftsPage> createState() => _DraftsPageState();
}

class _DraftsPageState extends State<_DraftsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.drafts,
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <Draft>[];
      final query = _search.text.trim().toLowerCase();
      final filtered = rows
          .where(
            (draft) =>
            '${draft.description} ${draft.building} ${draft.room} ${draft.category}'
                .toLowerCase()
                .contains(query),
      )
          .toList();
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: XiuTaPageLogo()),
                  const SizedBox(height: 4),
                  const Text(
                    'Drafts',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: XiuTaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Your unsubmitted reports are saved here.',
                    style: TextStyle(
                      color: XiuTaColors.secondaryInk,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search drafts...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (snapshot.hasError)
            SliverFillRemaining(
              child: Center(
                child: FilledButton(
                  onPressed: widget.onRefresh,
                  child: const Text('Retry'),
                ),
              ),
            )
          else if (filtered.isEmpty)
              const SliverFillRemaining(
                child: Center(child: Text('No saved drafts yet.')),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final draft = filtered[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 9),
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: XiuTaColors.border),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onEdit(draft),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: XiuTaColors.pinkPale,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.image_outlined,
                                  color: XiuTaColors.primary,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: XiuTaColors.pinkCard,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Text(
                                            'Draft',
                                            style: TextStyle(
                                              color: XiuTaColors.primaryStrong,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        const Text(
                                          'Not submitted',
                                          style: TextStyle(
                                            color: XiuTaColors.secondaryInk,
                                            fontSize: 9,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      draft.category.isEmpty
                                          ? (draft.description.trim().isEmpty
                                          ? 'Untitled report'
                                          : draft.description)
                                          : draft.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                        color: XiuTaColors.ink,
                                      ),
                                    ),
                                    Text(
                                      [
                                        draft.building,
                                        draft.room,
                                      ].where((v) => v.isNotEmpty).join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: XiuTaColors.secondaryInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Draft actions',
                                onSelected: (value) => value == 'edit'
                                    ? widget.onEdit(draft)
                                    : widget.onDelete(draft),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit Draft'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Remove Draft'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
        ],
      );
    },
  );
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({
    required this.service,
    required this.profile,
    required this.onEditProfile,
    required this.onChangePassword,
    required this.onSignOut,
  });
  final AccountService service;
  final AccountProfile profile;
  final VoidCallback onEditProfile;
  final VoidCallback onChangePassword;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
    children: [
      Center(child: const XiuTaPageLogo()),
      const SizedBox(height: 2),
      Text(
        'Profile',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: XiuTaColors.ink,
        ),
      ),
      const Text(
        'View and manage your account information.',
        style: TextStyle(fontSize: 11, color: XiuTaColors.secondaryInk),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: XiuTaColors.pinkPale,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: XiuTaColors.border),
        ),
        child: Row(
          children: [
            ProfilePhoto(service: service, path: profile.avatarPath, size: 46),
            const SizedBox(width: 11),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  profile.role[0].toUpperCase() + profile.role.substring(1),
                  style: const TextStyle(
                    fontSize: 11,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 9),
      Container(
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: XiuTaColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 5),
              child: Row(
                children: [
                  Icon(
                    Icons.person_outline,
                    color: XiuTaColors.primaryStrong,
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Account Information',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ),
            ),
            _ProfileInfoRow(
              icon: Icons.badge_outlined,
              label: 'User ID',
              value: profile.institutionId,
            ),
            _ProfileInfoRow(
              icon: Icons.mail_outline,
              label: 'Email',
              value: profile.email,
            ),
            const _ProfileInfoRow(
              icon: Icons.location_on_outlined,
              label: 'Campus',
              value: 'Kuala Lumpur Campus',
            ),
            _ProfileInfoRow(
              icon: Icons.school_outlined,
              label: 'Faculty',
              value: profile.field('faculty'),
            ),
            if (profile.role == 'student')
              _ProfileInfoRow(
                icon: Icons.menu_book_outlined,
                label: 'Programme',
                value: profile.field('programme'),
              ),
            _ProfileInfoRow(
              icon: Icons.calendar_month_outlined,
              label: 'Date of Birth',
              value: displayBirthDate(profile.field('date_of_birth')),
            ),
            _ProfileInfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone Number',
              value: profile.field('phone'),
            ),
            _ProfileInfoRow(
              icon: Icons.home_outlined,
              label: 'Address',
              value: profile.field('address'),
              last: true,
            ),
          ],
        ),
      ),
      const SizedBox(height: 9),
      SizedBox(
        height: 40,
        child: FilledButton.icon(
          onPressed: onEditProfile,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Edit Profile'),
        ),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: 36,
        child: OutlinedButton.icon(
          onPressed: onChangePassword,
          icon: const Icon(Icons.lock_outline, size: 15),
          label: const Text('Change Login Password'),
          style: OutlinedButton.styleFrom(
            foregroundColor: XiuTaColors.primaryStrong,
            side: const BorderSide(color: XiuTaColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout, size: 15),
          label: const Text('Logout'),
          style: OutlinedButton.styleFrom(
            foregroundColor: XiuTaColors.primaryStrong,
            side: const BorderSide(color: XiuTaColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    ],
  );
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    margin: EdgeInsets.only(bottom: last ? 0 : 4),
    decoration: BoxDecoration(
      color: XiuTaColors.background,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: XiuTaColors.border),
    ),
    child: Row(
      children: [
        Icon(icon, color: XiuTaColors.secondaryInk, size: 15),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
              Text(
                value.isEmpty ? 'Not provided' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: XiuTaColors.secondaryInk,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StudentNavigationBar extends StatelessWidget {
  const _StudentNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
  });
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.history, Icons.history, 'History'),
    (Icons.add, Icons.add, 'Add Report'),
    (Icons.edit_note_outlined, Icons.edit_note_rounded, 'Draft'),
    (Icons.person_outline, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      height: 66,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: XiuTaColors.border)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < _items.length; index++)
            Expanded(
              child: _NavigationItem(
                index: index,
                selected: selectedIndex == index,
                icon: _items[index].$1,
                selectedIcon: _items[index].$2,
                label: _items[index].$3,
                onTap: () => onSelected(index),
              ),
            ),
        ],
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.index,
    required this.selected,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.onTap,
  });
  final int index;
  final bool selected;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isAdd = index == 2;
    final color = selected ? XiuTaColors.primary : XiuTaColors.secondaryInk;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isAdd)
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: XiuTaColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.white, size: 27),
                )
              else
                Icon(selected ? selectedIcon : icon, size: 22, color: color),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: isAdd ? XiuTaColors.ink : color,
                  fontSize: 9.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudentPhotoViewer extends StatefulWidget {
  const _StudentPhotoViewer({required this.urls, required this.initialIndex});
  final List<String?> urls;
  final int initialIndex;
  @override
  State<_StudentPhotoViewer> createState() => _StudentPhotoViewerState();
}

class _StudentPhotoViewerState extends State<_StudentPhotoViewer> {
  late int _index = widget.initialIndex;
  @override
  Widget build(BuildContext context) {
    final url = widget.urls[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('${_index + 1} / ${widget.urls.length}'),
          centerTitle: true
      ),
      body: SafeArea(
          child: Column(
              children: [
                Expanded(
                    child: Center(
                        child: url == null ? const Text('Photo unavailable', style: TextStyle(color: Colors.white)) : Image.network(
                            url,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Text('Photo unavailable', style: TextStyle(color: Colors.white))
                        )
                    )
                ),
                Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                          color: Colors.white,
                          disabledColor: Colors.grey,
                          onPressed: _index > 0 ? () => setState(() => _index--) : null,
                          icon: const Icon(Icons.chevron_left)
                      ),
                      IconButton(
                          color: Colors.white,
                          disabledColor: Colors.grey,
                          onPressed: _index + 1 < widget.urls.length ? () => setState(() => _index++) : null,
                          icon: const Icon(Icons.chevron_right)
                      ),
                    ]
                ),
              ]
          )
      ),
    );
  }
}
