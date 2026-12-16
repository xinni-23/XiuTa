import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/admin/facility_alert.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

// Reuse the existing provider when opening a new route.
Future<bool?> _openPage(BuildContext context, Widget page,) {
  final provider = context.read<MaintenanceProvider>();

  return Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (context) {
        return ChangeNotifierProvider<MaintenanceProvider>.value(
          value: provider,
          child: page,
        );
      },
    ),
  );
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

bool _canWrite(MaintenanceProvider provider) =>
    !provider.isLoading && !provider.isSaving && !provider.isOffline;

InputDecoration _field(String label, String hint) => InputDecoration(
  labelText: label,
  hintText: hint,
  filled: true,
  fillColor: Colors.white,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: XiuTaColors.border)
  ),
);

class FacilityDetailsPage extends StatelessWidget {
  final String locationId;
  const FacilityDetailsPage({super.key, required this.locationId});

  Future<void> _changeStatus(BuildContext context, FacilityRoomModel room, bool active) async {
    final provider = context.read<MaintenanceProvider>();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(active ? 'Activate room?' : 'Deactivate room?'),
          content: Text(active
              ? 'The room will be available for new reports if its location is active.'
              : '${room.name} will be hidden from new reports. Existing reports and assignments will be retained.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')
            ),
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(active ? 'Activate' : 'Deactivate')
            ),
          ],
        )
    );
    if (!context.mounted || confirmed != true || !_canWrite(provider)) return;
    final saved = await provider.updateRoomStatus(room.id, active);
    if (!context.mounted) return;
    _message(
        context,
        saved ? 'Room status updated.' : provider.errorMessage ?? 'Unable to update room.'
    );
  }

  Future<void> _edit(BuildContext context, [FacilityRoomModel? room]) async {
    final saved = await _openPage(context, FacilityRoomForm(locationId: locationId, room: room));
    if (context.mounted && saved == true) {
      _message(
          context,
          room == null ? 'Room added. Open its categories to assign issues.' : 'Room updated.'
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final rooms = provider.getRoomsByLocation(locationId);
        final name = provider.getLocationName(locationId);
        final locationActive = provider.locations.any((x) => x.id == locationId && x.isActive);
        final activeCount = rooms.where((x) => x.isActive).length;
        final canWrite = _canWrite(provider) && provider.locations.any((x) => x.id == locationId);
        return Scaffold(
          backgroundColor: XiuTaColors.background,
          body: SafeArea(
              child: RefreshIndicator(
                  onRefresh: provider.loadFacilities,
                  color: XiuTaColors.primaryStrong,
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                      children: [
                        Row(
                            children: [
                              IconButton(
                                  onPressed: () => Navigator.maybePop(context),
                                  icon: const Icon(Icons.arrow_back)
                              ),
                              Expanded(
                                  child: Text(
                                      name,
                                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: XiuTaColors.ink)
                                  )
                              ),
                            ]
                        ),
                        const Divider(color: XiuTaColors.border, height: 1),
                        if (provider.isLoading || provider.isSaving) const LinearProgressIndicator(minHeight: 2, color: XiuTaColors.primaryStrong),
                        if (provider.isOffline || provider.facilityBannerMessage != null)
                          Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                  children: [
                                    Expanded(
                                        child: Text(
                                            provider.isOffline ? 'Offline: showing cached data.' : provider.facilityBannerMessage!,
                                            style: const TextStyle(fontSize: 12)
                                        )
                                    ),
                                    TextButton(
                                        onPressed: provider.isLoading || provider.isSaving ? null : provider.loadFacilities,
                                        child: const Text('Retry')
                                    ),
                                  ]
                              )
                          ),
                        const SizedBox(height: 12),
                        Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: XiuTaColors.pinkPale, borderRadius: BorderRadius.circular(16)),
                            child: Row(
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 36, color: XiuTaColors.primaryStrong),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                            Text('${rooms.length} rooms / areas • $activeCount active'),
                                            if (!locationActive) const Text(
                                                'Location inactive: rooms hidden from new reports.',
                                                style: TextStyle(fontSize: 12)
                                            ),
                                          ]
                                      )
                                  ),
                                ]
                            )
                        ),
                        const SizedBox(height: 20),
                        const Text(
                            'Rooms / Areas',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
                        ),
                        const SizedBox(height: 4),
                        const Text(
                            'Manage rooms and their assigned issue categories.',
                            style: TextStyle(color: XiuTaColors.secondaryInk, fontSize: 12)
                        ),
                        const SizedBox(height: 12),
                        if (rooms.isEmpty) Padding(
                            padding: const EdgeInsets.all(20),
                            child: Center(child: Text(provider.isLoading ? 'Loading rooms...' : 'No rooms / areas available.'))
                        ),
                        for (final room in rooms) _RoomCard(
                          room: room,
                          count: provider.getAssignedCategoryCount(room.id),
                          onEdit: canWrite ? () => _edit(context, room) : null,
                          onStatus: canWrite ? (value) => _changeStatus(context, room, value) : null,
                          onCategories: () => _openPage(context, AssignedCategoriesPage(roomId: room.id)),
                        ),
                        OutlinedButton.icon(
                            onPressed: canWrite ? () => _edit(context) : null,
                            style: OutlinedButton.styleFrom(
                                foregroundColor: XiuTaColors.primaryStrong,
                                side: const BorderSide(color: XiuTaColors.primaryStrong),
                                minimumSize: const Size.fromHeight(48)
                            ),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Area')
                        ),
                      ]
                  )
              )
          ),
        );
      },
    );
  }
}

class _RoomCard extends StatelessWidget {
  final FacilityRoomModel room;
  final int count;
  final VoidCallback? onEdit;
  final ValueChanged<bool>? onStatus;
  final VoidCallback onCategories;
  const _RoomCard(
      {required this.room, required this.count, required this.onEdit, required this.onStatus, required this.onCategories}
      );

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: XiuTaColors.border),
        borderRadius: BorderRadius.circular(12)
    ),
    child: Row(
        children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(room.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                        '$count assigned categories',
                        style: const TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)
                    ),
                  ]
              )
          ),
          IconButton(
              onPressed: onEdit,
              tooltip: 'Edit ${room.name}',
              icon: const Icon(Icons.edit_outlined, color: XiuTaColors.primaryStrong, size: 20)
          ),
          Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    room.isActive ? 'Active' : 'Inactive',
                    style: TextStyle(
                        fontSize: 10,
                        color: room.isActive ? Colors.green.shade700 : XiuTaColors.secondaryInk
                    )
                ),
                SizedBox(
                    height: 38,
                    child: Switch(value: room.isActive, onChanged: onStatus, activeColor: XiuTaColors.primary)
                ),
              ]
          ),
          IconButton(
              onPressed: onCategories,
              tooltip: 'Assigned categories',
              icon: const Icon(Icons.chevron_right)
          ),
        ]
    ),
  );
}

class FacilityRoomForm extends StatefulWidget {
  final String locationId;
  final FacilityRoomModel? room;
  const FacilityRoomForm({super.key, required this.locationId, this.room});

  @override
  State<FacilityRoomForm> createState() => _FacilityRoomFormState();
}

class _FacilityRoomFormState extends State<FacilityRoomForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _code;
  late bool _active;
  bool _submitting = false;
  bool get _isEdit => widget.room != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.room?.name ?? '');
    _code = TextEditingController(text: widget.room?.code ?? '');
    _active = widget.room?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  String? _required(String? value) => value == null || value.trim().isEmpty ? 'This field is required.' : null;

  Future<void> _save() async {
    final provider = context.read<MaintenanceProvider>();
    if (_submitting || !_canWrite(provider) || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final saved = _isEdit
          ? await provider.updateRoom(
          widget.room!.id,
          widget.locationId,
          _name.text.trim(),
          _code.text.trim(),
          isActive: _active
      )
          : await provider.addRoom(widget.locationId, _name.text.trim(), _code.text.trim());
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, true);
      } else {
        final message = provider.errorMessage ?? 'Unable to save room.';
        if (message == duplicateFacilityAreaMessage) {
          await showDuplicateFacilityAlert(
            context,
            title: 'Duplicate area',
            message: message,
          );
        } else {
          _message(context, message);
        }
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final enabled = !_submitting && _canWrite(provider);
        return Scaffold(
          backgroundColor: XiuTaColors.background,
          appBar: AppBar(
              backgroundColor: XiuTaColors.background,
              title: Text(_isEdit ? 'Edit Room / Area' : 'Add Room / Area')
          ),
          body: SafeArea(
              child: Form(
                  key: _formKey,
                  child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Divider(height: 1, color: XiuTaColors.border),
                        const SizedBox(height: 16),
                        InputDecorator(
                            decoration: _field('Facility Location', ''),
                            child: Text(provider.getLocationName(widget.locationId))
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                            controller: _name,
                            enabled: enabled,
                            validator: _required,
                            decoration: _field('Room / Area Name *', 'e.g. Gym 1')
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                            controller: _code,
                            enabled: enabled,
                            validator: _required,
                            decoration: _field('Room / Area Code *', 'e.g. GYM01')
                        ),
                        const SizedBox(height: 18),
                        SwitchListTile(
                            title: const Text('Status'),
                            subtitle: Text(_isEdit ? (_active ? 'Active' : 'Inactive') : 'Active by default'),
                            value: _active,
                            activeColor: XiuTaColors.primary,
                            onChanged: enabled && _isEdit ? (value) => setState(() => _active = value) : null
                        ),
                        if (!_isEdit) const Text(
                            'After adding the room, open Assigned Categories to choose its issue categories.'
                        ),
                        if (provider.isOffline) const Text('Connect to the internet to save changes.'),
                        const SizedBox(height: 16),
                        _SaveButton(
                            enabled: enabled,
                            submitting: _submitting,
                            label: _isEdit ? 'Save Changes' : 'Add Area',
                            onPressed: _save
                        ),
                      ]
                  )
              )
          ),
        );
      },
    );
  }
}

class AssignedCategoriesPage extends StatefulWidget {
  final String roomId;
  const AssignedCategoriesPage({super.key, required this.roomId});

  @override
  State<AssignedCategoriesPage> createState() => _AssignedCategoriesPageState();
}

class _AssignedCategoriesPageState extends State<AssignedCategoriesPage> {
  late Set<String> _selected;
  late Set<String> _original;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _original = context.read<MaintenanceProvider>().getCategoriesByRoom(widget.roomId).map((x) => x.id).toSet();
    _selected = {..._original};
  }

  bool get _changed => _selected.difference(_original).isNotEmpty || _original.difference(_selected).isNotEmpty;

  Future<void> _save() async {
    final provider = context.read<MaintenanceProvider>();
    if (_submitting || !_canWrite(provider) || !_changed) return;
    setState(() => _submitting = true);
    try {
      final saved = await provider.saveRoomCategories(widget.roomId, _selected.toList());
      if (!mounted) return;
      if (saved) {
        _message(context, 'Assigned categories updated.');
        Navigator.pop(context, true);
      } else {
        // The service reloads actual remote assignments after partial failure.
        // Keep the desired selection so the administrator can retry.
        setState(() => _original = provider.getCategoriesByRoom(widget.roomId).map((x) => x.id).toSet());
        _message(
            context,
            provider.errorMessage ?? 'Unable to save assignments. Check the current records and retry.'
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final enabled = !_submitting && _canWrite(provider);
        FacilityRoomModel? room;
        for (final item in provider.rooms) {
          if (item.id == widget.roomId) {
            room = item; break;
          }
        }
        return Scaffold(
          backgroundColor: XiuTaColors.background,
          appBar: AppBar(
              backgroundColor: XiuTaColors.background,
              title: const Text('Assigned Categories')
          ),
          body: SafeArea(
              child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Divider(height: 1, color: XiuTaColors.border),
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: XiuTaColors.pinkPale, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      room == null ? 'Room unavailable' : provider.getLocationName(room.locationId),
                                      style: const TextStyle(fontWeight: FontWeight.bold)
                                  ),
                                  Text(room?.name ?? 'Unknown room'),
                                  const SizedBox(height: 8),
                                  Text('${_selected.length} selected • ${_selected.difference(_original).length} added • ${_original.difference(_selected).length} removed'),
                                ]
                            )
                        )
                    ),
                    const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text('Select the issue categories available for this room. Inactive categories are hidden from new reports.')
                    ),
                    if (provider.isOffline) const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Offline: assignments are read-only.')
                    ),
                    const SizedBox(height: 12),
                    if (provider.categories.isEmpty) const Text('No issue categories available.'),
                    for (final category in provider.categories)
                      Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: XiuTaColors.border),
                              borderRadius: BorderRadius.circular(12)
                          ),
                          child: CheckboxListTile(
                              value: _selected.contains(category.id),
                              activeColor: XiuTaColors.primary,
                              title: Text(category.name),
                              subtitle: category.isActive ? null : const Text('Inactive'),
                              onChanged: enabled && room != null ? (value) => setState(
                                      () {
                                    if (value == true) {
                                      _selected.add(category.id);
                                    } else {
                                      _selected.remove(category.id);
                                    }
                                  }
                              ) : null
                          )
                      ),
                    const SizedBox(height: 12),
                    _SaveButton(
                        enabled: enabled && room != null && _changed,
                        submitting: _submitting,
                        label: 'Save Changes',
                        onPressed: _save
                    ),
                  ]
              )
          ),
        );
      },
    );
  }
}

class _SaveButton extends StatelessWidget {
  final bool enabled;
  final bool submitting;
  final String label;
  final VoidCallback onPressed;
  const _SaveButton(
      {required this.enabled, required this.submitting, required this.label, required this.onPressed}
      );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
    child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: XiuTaColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
          ),
          onPressed: enabled ? onPressed : null,
          child: submitting ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label),
        )
    ),
  );
}
