import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_model.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';

class CreateAnnouncementPage extends StatefulWidget {
  const CreateAnnouncementPage({
    super.key,
    this.announcement,
  });

  final AnnouncementModel? announcement;

  @override
  State<CreateAnnouncementPage> createState() =>
      _CreateAnnouncementPageState();
}

class _CreateAnnouncementPageState extends State<CreateAnnouncementPage> {

  // ==========================================
  // VARIABLES
  // ==========================================
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late String _selectedStatus;

  bool get _isEditing => widget.announcement != null;
  bool get _isPublished => widget.announcement?.isPublished ?? false;


  // ==========================================
  // INITIALIZE FORM
  // ==========================================
  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.announcement?.title ?? '',
    );
    _contentController = TextEditingController(
      text: widget.announcement?.content ?? '',
    );
    _selectedStatus = widget.announcement?.status ?? 'published';
  }


  // ==========================================
  // DISPOSE CONTROLLERS
  // ==========================================
  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }


  // ==========================================
  // SUBMIT ANNOUNCEMENT
  // ==========================================
  Future<void> _submitAnnouncement() async {

    // Validate required fields
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();
    final provider = context.read<MaintenanceProvider>();

    if (provider.isSavingAnnouncement ||
        provider.isLoadingAnnouncements) {
      return;
    }
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    bool success;
    // Update existing announcement
    if (_isEditing) {
      success = await provider.updateAnnouncement(
        widget.announcement!.id,
        title,
        content,
        _selectedStatus,
      );
    }
    // Create new announcement
    else {
      success = await provider.addAnnouncement(
        title,
        content,
        _selectedStatus,
      );
    }
    if (!mounted) return;
    // Successful operation
    if (success) {
      String message;
      if (_isEditing) {
        message = 'Announcement updated successfully.';
      } else if (_selectedStatus == 'draft') {
        message = 'Draft saved successfully.';
      } else {
        message = 'Announcement published successfully.';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      Navigator.pop(context, true);
    }
    // Failed operation
    else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            provider.announcementError ??
                'Could not save announcement.',
          ),
        ),
      );
    }
  }

  // ==========================================
  // MAIN UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MaintenanceProvider>();
    final busy = provider.isSavingAnnouncement || provider.isLoadingAnnouncements;
    return Scaffold(
      backgroundColor: XiuTaColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior:
          ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back Button and Logo
                _buildHeader(busy),
                const SizedBox(height: 18),
                // Page Title
                Text(
                  _isEditing
                      ? 'Edit Announcement'
                      : 'Create Announcement',
                  style: const TextStyle(
                    color: XiuTaColors.ink,
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),
                // Announcement Form
                _buildForm(busy),
                const SizedBox(height: 24),
                // Submit Button
                _buildSubmitButton(busy),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }


  // ==========================================
  // HEADER
  // ==========================================
  Widget _buildHeader(bool busy) {
    return Row(
      children: [
        // Back Button
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: XiuTaColors.border,
            ),
          ),
          child: IconButton(
            onPressed: busy
                ? null
                : () => Navigator.pop(context),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              size: 18,
              color: XiuTaColors.ink,
            ),
          ),
        ),
        // XiuTa Logo
        const Expanded(
          child: Center(
            child: XiuTaPageLogo(),
          ),
        ),
        // Balance the header layout
        const SizedBox(width: 48),
      ],
    );
  }


  // ==========================================
  // ANNOUNCEMENT FORM
  // ==========================================
  Widget _buildForm(bool busy) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          _buildFieldLabel(
            Icons.description_outlined,
            'Title',
          ),
          const SizedBox(height: 10),
          _buildTitleField(busy),
          const SizedBox(height: 20),
          // Content
          _buildFieldLabel(
            Icons.edit_outlined,
            'Content',
          ),
          const SizedBox(height: 10),
          _buildContentField(busy),
          const SizedBox(height: 20),
          // Option
          _buildFieldLabel(
            Icons.calendar_today_outlined,
            'Option',
          ),
          const SizedBox(height: 10),
          _buildOption(
            label: 'Public Announcement',
            value: 'published',
            enabled: !busy,
          ),
          const SizedBox(height: 8),
          _buildOption(
            label: 'Save as Draft',
            value: 'draft',
            enabled: !busy && !_isPublished,
          ),
          // Published announcements cannot become drafts
          if (_isPublished) ...[
            const SizedBox(height: 10),
            const Text(
              'Published announcements cannot '
                  'be changed back to drafts.',
              style: TextStyle(
                color: XiuTaColors.secondaryInk,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }


  // ==========================================
  // FIELD LABEL
  // ==========================================
  Widget _buildFieldLabel(
      IconData icon,
      String label,
      ) {
    return Row(
      children: [
        Icon(
          icon,
          color: XiuTaColors.primary,
          size: 23,
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              color: XiuTaColors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 3),
        const Text(
          '*',
          style: TextStyle(
            color: XiuTaColors.primaryStrong,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TITLE TEXT FIELD
  // ==========================================
  Widget _buildTitleField(bool busy) {
    return TextFormField(
      controller: _titleController,
      enabled: !busy,
      maxLength: 100,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      style: const TextStyle(
        color: XiuTaColors.ink,
        fontSize: 14,
      ),
      decoration: _inputDecoration(
        'Enter announcement title',
      ).copyWith(
        counterText: '',
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) {
          return 'Please enter a title.';
        }
        if (text.length > 100) {
          return 'Title cannot exceed 100 characters.';
        }
        return null;
      },
    );
  }


  // ==========================================
  // CONTENT TEXT FIELD
  // ==========================================
  Widget _buildContentField(bool busy) {
    return TextFormField(
      controller: _contentController,
      enabled: !busy,
      maxLength: 500,
      minLines: 6,
      maxLines: 8,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      textAlignVertical: TextAlignVertical.top,
      style: const TextStyle(
        color: XiuTaColors.ink,
        fontSize: 14,
      ),
      decoration: _inputDecoration(
        'Enter announcement details...',
      ).copyWith(
        counterStyle: const TextStyle(
          color: XiuTaColors.secondaryInk,
          fontSize: 12,
        ),
      ),

      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) {
          return 'Please enter announcement content.';
        }
        if (text.length > 500) {
          return 'Content cannot exceed 500 characters.';
        }
        return null;
      },
    );
  }


  // ==========================================
  // COMMON INPUT DECORATION
  // ==========================================
  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: XiuTaColors.secondaryInk,
        fontSize: 13,
      ),
      filled: true,
      fillColor: XiuTaColors.background,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: XiuTaColors.border,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: XiuTaColors.border,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: XiuTaColors.primary,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: XiuTaColors.rejected,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: XiuTaColors.rejected,
          width: 1.5,
        ),
      ),
    );
  }


  // ==========================================
  // ANNOUNCEMENT OPTION
  // ==========================================
  Widget _buildOption({
    required String label,
    required String value,
    required bool enabled,
  }) {
    final selected = _selectedStatus == value;
    return Semantics(
      selected: selected,
      enabled: enabled,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled
            ? () {
          setState(() {
            _selectedStatus = value;
          });
        }
            : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: selected
                ? XiuTaColors.pinkCard
                : XiuTaColors.background,

            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? XiuTaColors.primary
                  : XiuTaColors.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected
                    ? XiuTaColors.primary
                    : XiuTaColors.secondaryInk,
                size: 23,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: enabled || selected
                        ? XiuTaColors.ink
                        : XiuTaColors.secondaryInk,
                    fontSize: 14,
                    fontWeight: selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // SUBMIT BUTTON
  // ==========================================
  Widget _buildSubmitButton(bool busy) {
    String label;
    IconData icon;
    if (_isEditing) {
      label = 'Save Changes';
      icon = Icons.save_outlined;
    } else if (_selectedStatus == 'draft') {
      label = 'Save as Draft';
      icon = Icons.save_outlined;
    } else {
      label = 'Create Announcement';
      icon = Icons.send_outlined;
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: busy
            ? null
            : _submitAnnouncement,
        icon: busy
            ? const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Icon(icon, size: 21),
        label: Text(
          busy ? 'Saving...' : label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: XiuTaColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
    );
  }
}