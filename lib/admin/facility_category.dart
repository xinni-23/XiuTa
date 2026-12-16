import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/admin/facility_alert.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

class FacilityCategoryPage extends StatelessWidget {
  final bool scrollWithParent;
  const FacilityCategoryPage({super.key, this.scrollWithParent = false});

  Future<void> _openForm(
      BuildContext context,
      [FacilityCategoryModel? category]
      ) async {
    final provider = context.read<MaintenanceProvider>();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: provider,
            child: FacilityCategoryForm(category: category),
          )
      ),
    );
    if (!context.mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(category == null ? 'Category added.' : 'Category updated.'),
        )
    );
  }

  Future<void> _changeStatus(
      BuildContext context,
      FacilityCategoryModel category,
      bool active
      ) async {
    final provider = context.read<MaintenanceProvider>();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(active ? 'Activate category?' : 'Deactivate category?'),
          content: Text(active
              ? '${category.name} will be available for new reports in active rooms where it is assigned.'
              : '${category.name} will be unavailable for new reports. Existing reports and room assignments will be retained.'),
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
    final saved = await provider.updateCategoryStatus(category.id, active);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved
        ? 'Category status updated.' : provider.errorMessage ?? 'Unable to update status.')));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MaintenanceProvider>(
      builder: (context, provider, child) {
        final busy = provider.isLoading || provider.isSaving;
        final canWrite = !busy && !provider.isOffline;
        final list = ListView.separated(
          key: const PageStorageKey('facility_categories_list'),
          shrinkWrap: scrollWithParent,
          physics: scrollWithParent ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          itemCount: provider.categories.isEmpty ? 1 : provider.categories.length,
          separatorBuilder: (context, index) => const SizedBox.shrink(),
          itemBuilder: (context, index) {
            if (provider.categories.isEmpty) {
              return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                      child: Text(
                          provider.isLoading ? 'Loading categories...' : 'No facility categories available.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: XiuTaColors.secondaryInk)
                      )
                  )
              );
            }
            final category = provider.categories[index];
            return _CategoryCard(
                category: category,
                onEdit: canWrite ? () => _openForm(context, category) : null,
                onStatusChanged: canWrite ? (value) => _changeStatus(context, category, value) : null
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
                                      child: const Icon(Icons.category_outlined, color: XiuTaColors.primaryStrong)
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                      child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                'Issue Categories',
                                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: XiuTaColors.ink)
                                            ),
                                            SizedBox(height: 4),
                                            Text(
                                                'Manage facility issue categories.',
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
                                  label: const Text('Add Category'),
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

class _CategoryCard extends StatelessWidget {
  final FacilityCategoryModel category;
  final VoidCallback? onEdit;
  final ValueChanged<bool>? onStatusChanged;

  const _CategoryCard(
      {
        required this.category,
        required this.onEdit,
        required this.onStatusChanged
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
                          category.name,
                          style: const TextStyle(fontWeight: FontWeight.w600, color: XiuTaColors.ink)
                      ),
                      const SizedBox(height: 4),
                      Text(
                          category.description?.trim().isNotEmpty == true ? category.description! : 'No description',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk)
                      ),
                    ]
                )
            ),
            IconButton(
                tooltip: 'Edit ${category.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20, color: XiuTaColors.primaryStrong)
            ),
            Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      category.isActive ? 'Active' : 'Inactive',
                      style: TextStyle(
                          fontSize: 10,
                          color: category.isActive ? Colors.green.shade700 : XiuTaColors.secondaryInk
                      )
                  ),
                  SizedBox(
                      height: 38,
                      child: Switch(
                          value: category.isActive,
                          activeColor: XiuTaColors.primary,
                          onChanged: onStatusChanged
                      )
                  ),
                ]
            ),
          ]
      ),
    );
  }
}

class FacilityCategoryForm extends StatefulWidget {
  final FacilityCategoryModel? category;
  const FacilityCategoryForm({super.key, this.category});

  @override
  State<FacilityCategoryForm> createState() => _FacilityCategoryFormState();
}

class _FacilityCategoryFormState extends State<FacilityCategoryForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late bool _isActive;
  bool _submitting = false;
  bool get _isEdit => widget.category != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
    _descriptionController = TextEditingController(text: widget.category?.description ?? '');
    _isActive = widget.category?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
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
    final description = _descriptionController.text.trim();
    try {
      final saved = _isEdit
          ? await provider.updateCategory(
          widget.category!.id,
          name,
          description.isEmpty ? null : description,
          isActive: _isActive
      )
          : await provider.addCategory(name, description.isEmpty ? null : description);
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, true);
      } else {
        final message = provider.errorMessage ?? 'Unable to save category.';
        if (message == duplicateFacilityCategoryMessage) {
          await showDuplicateFacilityAlert(
            context,
            title: 'Duplicate category',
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
              title: Text(_isEdit ? 'Edit Category' : 'Add Category')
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
                            decoration: _decoration('Category Name *', 'e.g. Lighting')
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
                                    : Text(_isEdit ? 'Save Changes' : 'Add Category'),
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
