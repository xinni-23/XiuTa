import 'dart:async';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/accounts/account_service.dart';
import 'package:mad_assignment_xiuta/database_service.dart';
import 'package:mad_assignment_xiuta/draft_model.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

enum DraftEditorResult { saved, submitted, submittedOffline }

// The optional destination tells StudentShell which tab the user tapped.
typedef DraftEditorExit = ({
DraftEditorResult? result,
int? destination,
});

class DraftEditor extends StatefulWidget {
  const DraftEditor({
    super.key,
    required this.store,
    this.service,
    this.draft,
    this.bottomNavigationBarBuilder,
  });

  final DatabaseService store;
  final AccountService? service;
  final Draft? draft;
  final Widget Function(ValueChanged<int> onSelected)? bottomNavigationBarBuilder;

  @override
  State<DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<DraftEditor> {
  late String _building = widget.draft?.building ?? '';
  late String _room = widget.draft?.room ?? '';
  late String _category = widget.draft?.category ?? '';
  late final _description = TextEditingController(
    text: widget.draft?.description,
  );
  final List<Uint8List> _photos = [];
  bool _saving = false;
  bool _picking = false;
  bool _loadingPhotos = false;
  bool _photoLoadFailed = false;
  bool _photosChanged = false;
  bool get _busy => _saving || _picking || _loadingPhotos || _photoLoadFailed;

  Future<void> _loadDraftPhotos() async {
    final id = widget.draft?.id;
    if (id == null) return;
    setState(() => _loadingPhotos = true);
    try {
      final rows = await widget.store.read('draft_photos', where: 'draft_id = ?', whereArgs: [id], orderBy: 'created_at, id');
      if (mounted) setState(() => _photos.addAll(rows.map((r) => DraftPhoto.fromMap(r).photoBytes)));
    } catch (_) {
      if (mounted) setState(() => _photoLoadFailed = true);
    } finally {
      if (mounted) setState(() => _loadingPhotos = false);
    }
  }

  Future<void> _choosePhoto(ImageSource source) async {
    if (_busy || _photos.length >= 3) return;
    setState(() => _picking = true);
    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (source == ImageSource.camera) {
        final file = await picker.pickImage(source: source, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
        files = file == null ? [] : [file];
      } else {
        files = await picker.pickMultiImage(maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
      }
      for (final file in files) {
        if (!mounted || _photos.length >= 3) break;
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        if (bytes.length < 3 || bytes.length > 5 * 1024 * 1024 || bytes[0] != 255 || bytes[1] != 216 || bytes[2] != 255) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose JPEG photos up to 5 MB each.')));
          continue;
        }
        setState(() { _photos.add(bytes); _photosChanged = true; });
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the photo picker.')));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  bool _saved = false;
  bool _loadingOptions = true;
  String? _optionsError;
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _roomCategories = [];

  late final MaintenanceRepository _repository =
  MaintenanceRepository(widget.store.ownerId);

  bool _refreshingOptions = false;
  bool _usingSavedOptions = false;
  bool? _lastOffline;

  bool get _hasOptions =>
      _locations.isNotEmpty && _rooms.isNotEmpty &&
          _categories.isNotEmpty && _roomCategories.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadOptions();
    _loadDraftPhotos();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final offline = OfflineStatus.of(context);
    final reconnected = _lastOffline == true && !offline;
    _lastOffline = offline;
    if (reconnected && !_saving) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_saving) unawaited(_loadOptions());
      });
    }
  }

  Future<void> _loadOptions() async {
    if (_refreshingOptions) return;
    setState(() {
      _refreshingOptions = true;
      // Never hide or clear already available choices during a refresh.
      _loadingOptions = !_hasOptions;
      _optionsError = null;
    });
    bool hasLocalData = _hasOptions;

    try {
      // Read local SQLite data first
      if (!hasLocalData) {
        try {
          final locations = await _repository.getLocalLocations();
          final rooms = await _repository.getLocalRooms();
          final categories = await _repository.getLocalCategories();
          final assignments = await _repository.getLocalRoomCategories();

          if (!mounted) return;
          if (locations.isNotEmpty &&
              rooms.isNotEmpty &&
              categories.isNotEmpty &&
              assignments.isNotEmpty) {
            setState(() {
              _locations = locations
                  .where((item) => item.isActive)
                  .map((item) => item.toMap())
                  .toList();
              _rooms = rooms
                  .where((item) => item.isActive)
                  .map((item) => item.toMap())
                  .toList();
              _categories = categories
                  .where((item) => item.isActive)
                  .map((item) => item.toMap())
                  .toList();
              _roomCategories = assignments
                  .map((item) => item.toMap())
                  .toList();
              _loadingOptions = false;
              _usingSavedOptions = true;
            });
            hasLocalData = _hasOptions;
          }
        } catch (e) {
          debugPrint('Local facility error: $e');
        }
      }
      // Support previous JSON cache
      if (!hasLocalData && mounted) {
        hasLocalData = await _loadCachedOptions();
      }
      if (!mounted) return;

      // Retrieve latest Supabase data
      if (widget.service != null &&
          !OfflineStatus.of(context, listen: false)) {
        try {
          final locations = await _repository.getRemoteLocations();
          final rooms = await _repository.getRemoteRooms();
          final categories = await _repository.getRemoteCategories();
          final assignments = await _repository.getRemoteRoomCategories();
          if (!mounted) return;

          // Display latest remote data
          setState(() {
            _locations = locations
                .where((item) => item.isActive)
                .map((item) => item.toMap())
                .toList();
            _rooms = rooms
                .where((item) => item.isActive)
                .map((item) => item.toMap())
                .toList();
            _categories = categories
                .where((item) => item.isActive)
                .map((item) => item.toMap())
                .toList();
            _roomCategories = assignments
                .map((item) => item.toMap())
                .toList();
            _loadingOptions = false;
            _optionsError = null;
            _usingSavedOptions = false;
          });
          hasLocalData = _hasOptions;

          // Update all four SQLite tables
          try {
            await _repository.saveFacilityCache(
              locations,
              rooms,
              categories,
              assignments,
            );
          } catch (e) {
            debugPrint('Facility cache error: $e');
          }
        } catch (e) {
          debugPrint('Remote facility error: $e');
          // A failed network refresh must not discard the available choices.
          if (mounted) setState(() => _usingSavedOptions = _hasOptions);
        }
      } else if (mounted && _hasOptions) {
        setState(() => _usingSavedOptions = true);
      }
      // No remote or local data available
      if (!hasLocalData && mounted) {
        setState(() {
          _optionsError =
          'No available venue, class or category data. Connect and refresh.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loadingOptions = false;
          _refreshingOptions = false;
        });
      }
    }
  }

  Future<bool> _loadCachedOptions() async {
    try {
      final cached = await widget.store.readCachedJson('facility_options');
      if (cached is! Map || !mounted) return false;
      final locations = cached['locations'];
      final rooms = cached['rooms'];
      final categories = cached['categories'];
      final roomCategories = cached['room_categories'];
      if (locations is! List || rooms is! List || categories is! List || roomCategories is! List) {
        return false;
      }
      setState(() {
        _locations = locations
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _rooms = rooms
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _categories = categories
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _roomCategories = roomCategories
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _loadingOptions = false;
        _optionsError = null;
        _usingSavedOptions = true;
      });
      return _hasOptions;
    } catch (_) {
      return false;
    }
  }

  String? get _selectedLocationId => _locations
      .where((row) => row['name'] == _building)
      .map((row) => row['id'] as String)
      .firstOrNull;

  String? get _selectedRoomId => _rooms
      .where(
        (row) =>
    row['name'] == _room && row['location_id'] == _selectedLocationId,
  )
      .map((row) => row['id'] as String)
      .firstOrNull;

  String? get _selectedCategoryId {
    if (!_categoryNames.contains(_category)) {
      return null;
    }
    return _categories
        .where((row) => row['name'] == _category)
        .map((row) => row['id'] as String)
        .firstOrNull;
  }

  List<String> get _venueNames =>
      _locations.map((row) => row['name'] as String).toList();
  List<String> get _roomNames => _rooms
      .where((row) => row['location_id'] == _selectedLocationId)
      .map((row) => row['name'] as String)
      .toList();
  List<String> get _categoryNames {
    final roomId = _selectedRoomId;
    if (roomId == null) return [];
    final assignedCategoryIds = _roomCategories
        .where((row) => row['room_id'] == roomId)
        .map((row) => row['category_id'] as String)
        .toSet();
    return _categories
        .where((row) => assignedCategoryIds.contains(row['id']),)
        .map((row) => row['name'] as String)
        .toList();
  }

  bool get _dirty =>
      !_saved &&
          (_building != (widget.draft?.building ?? '') ||
              _room != (widget.draft?.room ?? '') ||
              _category != (widget.draft?.category ?? '') ||
              _description.text != (widget.draft?.description ?? '') || _photosChanged);

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  bool _validate() {
    String? error;
    if (_selectedLocationId == null) {
      error = 'Please select a valid venue.';
    } else if (_selectedRoomId == null) {
      error = 'Please select a valid class.';
    } else if (_selectedCategoryId == null) {
      error = 'Please select a valid category for this class.';
    } else if (_description.text.trim().length < 10) {
      error = 'Please enter at least 10 characters.';
    } else if (_description.text.trim().length > 500) {
      error = 'Description cannot exceed 500 characters.';
    }
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return false;
    }
    return true;
  }

  bool get _hasContent =>
      _building.isNotEmpty ||
          _room.isNotEmpty ||
          _category.isNotEmpty ||
          _description.text.trim().isNotEmpty ||
          _photos.isNotEmpty;

  Future<void> _leaveForDestination(int index) async {
    if (_saving || _picking || _loadingPhotos) return;

    // Tapping Add Report again on a new report must not reset the form.
    if (index == 2 && widget.draft == null) return;

    final needsSaving = widget.draft == null ? _hasContent : _dirty;
    if (needsSaving) {
      if (_photoLoadFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load saved photos. Reopen this draft before editing.')),
        );
        return;
      }
      await _save(destination: index);
    } else {
      // Nothing to save. Do not create an empty or duplicate draft.
      _saving = true;
      Navigator.pop<DraftEditorExit>(
        context,
        (result: null, destination: index),
      );
    }
  }

  Future<void> _save({int? destination}) async {
    if (_busy) return;
    setState(() => _saving = true);
    try {
      final data = <String, Object?>{
        'building': _building,
        'room': _room,
        'category': _category,
        'description': _description.text.trim(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      };
      final db = await widget.store.database;
      await db.transaction((txn) async {
        final owner = widget.store.ownerId;
        final existing = widget.draft?.id;
        final int id;
        if (existing == null) {
          id = await txn.insert('report_drafts', {...data, 'owner_id': owner});
        } else {
          id = existing;
          final count = await txn.update('report_drafts', data, where: 'owner_id = ? AND id = ?', whereArgs: [owner, id]);
          if (count != 1) throw StateError('Draft not found');
        }
        await txn.delete('draft_photos', where: 'owner_id = ? AND draft_id = ?', whereArgs: [owner, id]);
        for (final bytes in _photos) {
          await txn.insert('draft_photos', {'owner_id': owner, ...DraftPhoto(id: _newRequestId(), draftId: id, photoBytes: bytes, createdAt: DateTime.now().toUtc().toIso8601String()).toMap()});
        }
      });
      if (!mounted) return;
      _saved = true;
      Navigator.pop<DraftEditorExit>(
        context,
        (result: DraftEditorResult.saved, destination: destination),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save this draft.',
          ),
        ),
      );
    }
  }

  String _newRequestId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _submit() async {
    if (_busy || _loadingOptions || !_validate()) return;
    final service = widget.service;
    final locationId = _selectedLocationId;
    final roomId = _selectedRoomId;
    final categoryId = _selectedCategoryId;
    if (service == null ||
        locationId == null ||
        roomId == null ||
        categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select valid venue, class, and category options.'),
        ),
      );
      return;
    }
    if (service.auth.currentUser?.id != widget.store.ownerId ||
        service.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in again.')),
      );
      return;
    }

    setState(() => _saving = true);

    // Check all users' active reports before submitting online.
    // If the connection is lost, the queued report will be checked on sync.
    if (!OfflineStatus.of(context, listen: false)) {
      try {
        await service.checkReportDuplicate(
          locationId: locationId,
          roomId: roomId,
          categoryId: categoryId,
          allowOffline: true,
        );
      } on DuplicateReportException catch (error) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
        return;
      } catch (_) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not check for duplicate reports. Please try again.')),
        );
        return;
      }
    }
    if (!mounted) return;
    if (service.auth.currentUser?.id != widget.store.ownerId) {
      setState(() => _saving = false);
      return;
    }

    // Always queue the report and photos in one SQLite transaction first.
    final report = OfflineReport(
      requestId: _newRequestId(),
      locationId: locationId,
      roomId: roomId,
      categoryId: categoryId,
      locationName: _building,
      roomName: _room,
      categoryName: _category,
      description: _description.text.trim(),
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    try {
      final db = await widget.store.database;
      await db.transaction((txn) async {
        final owner = widget.store.ownerId;
        final duplicate = await txn.query(
          'pending_reports',
          columns: ['request_id'],
          where: 'owner_id = ? AND location_id = ? AND room_id = ? AND category_id = ?',
          whereArgs: [owner, locationId, roomId, categoryId],
          limit: 1,
        );
        if (duplicate.isNotEmpty) {
          throw const DuplicateReportException(
            'You already have a report for this venue, class and category waiting to sync.',
          );
        }
        await txn.insert('pending_reports', {'owner_id': owner, ...report.toMap()});
        for (final bytes in _photos) {
          await txn.insert('pending_report_photos', {'owner_id': owner, ...PendingReportPhoto(id: _newRequestId(), requestId: report.requestId, photoBytes: bytes, createdAt: DateTime.now().toUtc().toIso8601String()).toMap()});
        }
        final draftId = widget.draft?.id;
        if (draftId != null) {
          await txn.delete('draft_photos', where: 'owner_id = ? AND draft_id = ?', whereArgs: [owner, draftId]);
          await txn.delete('report_drafts', where: 'owner_id = ? AND id = ?', whereArgs: [owner, draftId]);
        }
      });
    } on DuplicateReportException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save this report on the device.')));
      return;
    }
    // The student shell must sync the complete queue, including photos.
    if (!mounted) return;
    _saved = true;
    Navigator.pop<DraftEditorExit>(
      context,
      (result: DraftEditorResult.submittedOffline, destination: null),
    );
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context);
  }

  Widget _picker(
      String label,
      String value,
      Iterable<String> options,
      ValueChanged<String> update,
      ) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: XiuTaColors.ink,
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: XiuTaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: XiuTaColors.border),
        ),
        contentPadding: const EdgeInsets.fromLTRB(12, 9, 12, 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: options.contains(value) ? value : null,
          hint: Text('Select $label'),
          items: [
            for (final option in options)
              DropdownMenuItem(value: option, child: Text(option)),
          ],
          onChanged: _saving || options.isEmpty
              ? null
              : (selected) {
            if (selected != null) setState(() => update(selected));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offline = OfflineStatus.of(context);
    final submitOffline = offline ||
        (_usingSavedOptions && !_refreshingOptions);
    return PopScope(
      canPop: !_dirty && !_saving && !_picking && !_loadingPhotos,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving && !_picking && !_loadingPhotos) _confirmDiscard();
      },
      child: Scaffold(
        backgroundColor: XiuTaColors.background,
        bottomNavigationBar:
        widget.bottomNavigationBarBuilder?.call(_leaveForDestination),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back_ios_new, size: 19),
                    tooltip: 'Back',
                  ),
                  Expanded(child: const Center(child: XiuTaPageLogo())),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.draft == null ? 'Add New Report' : 'Edit Draft',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: XiuTaColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                widget.draft == null
                    ? 'Tell us about the facility issue.'
                    : 'Update your report and submit when ready.',
                style: const TextStyle(
                  fontSize: 12,
                  color: XiuTaColors.secondaryInk,
                ),
              ),
              const SizedBox(height: 12),
              if (offline || (_usingSavedOptions && !_refreshingOptions)) ...[
                OfflineNotice(
                  _hasOptions
                      ? 'Use saved venue, class and category options. Your report '
                      'will be saved on this device and synced when online.'
                      : 'Facility options must be loaded online at least once.',
                ),
                const SizedBox(height: 10),
              ],
              if (_loadingOptions)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_optionsError != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _optionsError!,
                        style: const TextStyle(color: XiuTaColors.rejected),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadOptions,
                      child: const Text('Retry'),
                    ),
                  ],
                )
              else ...[
                  _picker(
                    'Choose Venue *',
                    _building,
                    _venueNames,
                        (value) {
                      _building = value;
                      _room = '';
                      _category = '';
                    },
                  ),
                  const SizedBox(height: 8),
                  _picker(
                    'Choose Class *',
                    _room,
                    _roomNames,
                        (value) {
                      _room = value;
                      _category = '';
                    },
                  ),
                  const SizedBox(height: 8),
                  _picker(
                    'Report Category *',
                    _category,
                    _categoryNames,
                        (value) => _category = value,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _description,
                    decoration: InputDecoration(
                      labelText: 'Description *',
                      hintText: 'Describe the facility issue...',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: XiuTaColors.border),
                      ),
                    ),
                    enabled: !_saving,
                    minLines: 3,
                    maxLines: 4,
                    maxLength: 200,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              const SizedBox(height: 2),
              const Text(
                'Add Photo (Optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: XiuTaColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              if (_loadingPhotos) const LinearProgressIndicator(),
              if (_photoLoadFailed) const Text('Could not load saved photos. Reopen this draft.'),
              Text('${_photos.length}/3 photos'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (int i = 0; i < _photos.length; i++)
                  SizedBox(width: 96, child: Column(children: [
                    InkWell(onTap: _busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(backgroundColor: Colors.black, appBar: AppBar(title: Text('Photo ${i + 1}')), body: Center(child: Image.memory(_photos[i], fit: BoxFit.contain))))), child: Image.memory(_photos[i], height: 80, width: 96, fit: BoxFit.cover)),
                    TextButton(onPressed: _busy ? null : () => setState(() { _photos.removeAt(i); _photosChanged = true; }), child: const Text('Remove')),
                  ])),
              ]),
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: _busy || _photos.length >= 3 ? null : () => _choosePhoto(ImageSource.camera), icon: const Icon(Icons.camera_alt), label: const Text('Camera'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: _busy || _photos.length >= 3 ? null : () => _choosePhoto(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Gallery'))),
              ]),
              const Text('Up to 3 JPEG photos, 5 MB each.'),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(_saving ? 'Saving…' : 'Save Draft'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: XiuTaColors.primaryStrong,
                        side: const BorderSide(color: XiuTaColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                      _busy || _loadingOptions || _optionsError != null
                          ? null
                          : _submit,
                      icon: const Icon(Icons.send_outlined, size: 16),
                      label: Text(submitOffline ? 'Submit Offline' : 'Submit Report'),
                      style: FilledButton.styleFrom(
                        backgroundColor: XiuTaColors.primary,
                        disabledBackgroundColor: XiuTaColors.primary.withValues(
                          alpha: .55,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}