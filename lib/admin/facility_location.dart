import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/admin/facility_alert.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';
import 'package:mad_assignment_xiuta/admin/facility_details.dart';

class FacilityLocationPage extends StatelessWidget {
  final bool scrollWithParent;
  const FacilityLocationPage({super.key, this.scrollWithParent = false});

  Future<void> _openForm(
      BuildContext context,
      [FacilityLocationModel? location]
      ) async {
    final provider = context.read<MaintenanceProvider>();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: provider,
            child: FacilityLocationForm(location: location),
          )
      ),
    );
    if (!context.mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(location == null ? 'Location added.' : 'Location updated.'),
        )
    );
  }

  void _openDetails(BuildContext context, String locationId) {
    final provider = context.read<MaintenanceProvider>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) {
          return ChangeNotifierProvider<MaintenanceProvider>.value(
            value: provider,
            child: FacilityDetailsPage(
              locationId: locationId,
            ),
          );
        },
      ),
    );
  }

  Future<void> _changeStatus(
      BuildContext context,
      FacilityLocationModel location,
      bool active
      ) async {
    final provider = context.read<MaintenanceProvider>();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(active ? 'Activate location?' : 'Deactivate location?'),
          content: Text(active
              ? 'Active rooms and assigned active categories in ${location.name} will become available for new reports.'
              : '${location.name} and its rooms will be unavailable for new reports. Existing reports and room statuses will be retained.'),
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
    if (!context.mounted || confirmed != true) return;
    final saved = await provider.updateLocationStatus(location.id, active);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved
        ? 'Location status updated.' : provider.errorMessage ?? 'Unable to update status.')));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final busy = provider.isLoading || provider.isSaving;
        final canWrite = !busy && !provider.isOffline;
        final list = ListView.separated(
          key: const PageStorageKey('facility_locations_list'),
          shrinkWrap: scrollWithParent,
          physics: scrollWithParent ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          itemCount: provider.locations.isEmpty ? 1 : provider.locations.length,
          separatorBuilder: (context, index) => const SizedBox.shrink(),
          itemBuilder: (context, index) {
            if (provider.locations.isEmpty) {
              return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                      child: Text(
                          provider.isLoading ? 'Loading locations...' : 'No facility locations available.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: XiuTaColors.secondaryInk)
                      )
                  )
              );
            }
            final location = provider.locations[index];
            return _LocationCard(
                location: location,
                roomCount: provider.getRoomsByLocation(location.id).length,
                onEdit: canWrite ? () => _openForm(context, location) : null,
                onStatusChanged: canWrite ? (value) => _changeStatus(context, location, value) : null,
                onDetails: () => _openDetails(context, location.id)
            );
          },
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: Container(
            decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: XiuTaColors.border),
                borderRadius: BorderRadius.circular(18)
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          children: [
                            Row(
                                children: [
                                  Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                          color: XiuTaColors.pinkPale,
                                          borderRadius: BorderRadius.circular(12)
                                      ),
                                      child: const Icon(Icons.location_on_outlined, color: XiuTaColors.primaryStrong)
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                      child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                'Facility Locations',
                                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: XiuTaColors.ink)
                                            ),
                                            SizedBox(height: 4),
                                            Text(
                                                'Manage campus blocks, rooms and areas.',
                                                style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)
                                            ),
                                          ]
                                      )
                                  ),
                                ]
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: XiuTaColors.primary,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
                                  ),
                                  onPressed: canWrite ? () => _openForm(context) : null,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Location'),
                                )
                            ),
                          ]
                      )
                  ),
                  if (scrollWithParent)
                    list
                  else
                    Expanded(
                        child: RefreshIndicator(
                          color: XiuTaColors.primaryStrong,
                          onRefresh: provider.loadFacilities,
                          child: list,
                        )
                    ),
                ]
            ),
          ),
        );
      },
    );
  }
}

class _LocationCard extends StatelessWidget {
  final FacilityLocationModel location;
  final int roomCount;
  final VoidCallback? onEdit;
  final ValueChanged<bool>? onStatusChanged;
  final VoidCallback onDetails;

  const _LocationCard(
      {
        required this.location,
        required this.roomCount,
        required this.onEdit,
        required this.onStatusChanged,
        required this.onDetails
      }
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
          border: Border.all(color: XiuTaColors.border),
          borderRadius: BorderRadius.circular(12)
      ),
      child: Row(
          children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          location.name,
                          style: const TextStyle(fontWeight: FontWeight.w600, color: XiuTaColors.ink)
                      ),
                      const SizedBox(height: 4),
                      Text(
                          '$roomCount rooms / areas',
                          style: const TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)
                      ),
                    ]
                )
            ),
            IconButton(
                tooltip: 'Edit ${location.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20, color: XiuTaColors.primaryStrong)
            ),
            Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      location.isActive ? 'Active' : 'Inactive',
                      style: TextStyle(
                          fontSize: 10,
                          color: location.isActive ? Colors.green.shade700 : XiuTaColors.secondaryInk
                      )
                  ),
                  SizedBox(
                      height: 38,
                      child: Switch(
                          value: location.isActive,
                          activeColor: XiuTaColors.primary,
                          onChanged: onStatusChanged
                      )
                  ),
                ]
            ),
            IconButton(
                tooltip: 'View rooms in ${location.name}',
                onPressed: onDetails,
                icon: const Icon(Icons.chevron_right, color: XiuTaColors.secondaryInk)
            ),
          ]
      ),
    );
  }
}

class FacilityLocationForm extends StatefulWidget {
  final FacilityLocationModel? location;
  const FacilityLocationForm({super.key, this.location});

  @override
  State<FacilityLocationForm> createState() => _FacilityLocationFormState();
}

class _FacilityLocationFormState extends State<FacilityLocationForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _descriptionController;
  late bool _isActive;
  bool _submitting = false;
  bool get _isEdit => widget.location != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.location?.name ?? '');
    _codeController = TextEditingController(text: widget.location?.code ?? '');
    _descriptionController = TextEditingController(text: widget.location?.description ?? '');
    _isActive = widget.location?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String? _required(String? value) => value == null || value.trim().isEmpty ? 'This field is required.' : null;

  Future<void> _save() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    final provider = context.read<MaintenanceProvider>();
    if (provider.isLoading || provider.isSaving || provider.isOffline) return;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final name = _nameController.text.trim();
    final code = _codeController.text.trim();
    final description = _descriptionController.text.trim();
    try {
      final saved = _isEdit
          ? await provider.updateLocation(
          widget.location!.id,
          name,
          code,
          description.isEmpty ? null : description,
          isActive: _isActive
      )
          : await provider.addLocation(name, code, description.isEmpty ? null : description);
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, true);
      } else {
        final message = provider.errorMessage ?? 'Unable to save location.';
        if (message == duplicateFacilityLocationMessage) {
          await showDuplicateFacilityAlert(
            context,
            title: 'Duplicate location',
            message: message,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _decoration(String label, String hint) => InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: XiuTaColors.border)
    ),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: XiuTaColors.primaryStrong)
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final busy = _submitting || provider.isSaving ||
            provider.isLoading || provider.isOffline;
        return Scaffold(
          backgroundColor: XiuTaColors.background,
          appBar: AppBar(
              backgroundColor: XiuTaColors.background,
              title: Text(_isEdit ? 'Edit Location' : 'Add Location')
          ),
          body: SafeArea(
              child: Form(
                  key: _formKey,
                  child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Divider(height: 1, color: XiuTaColors.border),
                        const SizedBox(height: 16),
                        TextFormField(
                            controller: _nameController,
                            enabled: !busy,
                            validator: _required,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: _decoration('Location Name *', 'e.g. Sport Facilities')
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                            controller: _codeController,
                            enabled: !busy,
                            validator: _required,
                            textInputAction: TextInputAction.next,
                            decoration: _decoration('Location Code *', 'e.g. SPORT')
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                            controller: _descriptionController,
                            enabled: !busy,
                            maxLines: 4,
                            decoration: _decoration('Description', 'Optional description')
                        ),
                        const SizedBox(height: 18),
                        Container(
                            decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: XiuTaColors.border)
                            ),
                            child: SwitchListTile(
                              title: const Text('Status'),
                              subtitle: Text(_isEdit ? (_isActive ? 'Active' : 'Inactive') : 'Active by default'),
                              value: _isActive,
                              activeColor: XiuTaColors.primary,
                              onChanged: _isEdit && !busy ? (value) => setState(() => _isActive = value) : null,
                            )
                        ),
                        if (provider.isOffline) const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text('Connect to the internet to save changes.')
                        ),
                        const SizedBox(height: 16),
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: XiuTaColors.primary,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(50),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                                ),
                                onPressed: busy ? null : _save,
                                child: _submitting ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Text(_isEdit ? 'Save Changes' : 'Add Location'),
                              ),
                            )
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

