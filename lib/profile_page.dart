
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'accounts/account_service.dart';
import 'accounts/account_widgets.dart';

Future<void> openChangePassword(
    BuildContext context,
    AccountService service,
    ) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ChangePassword(service: service),
      ),
    );

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.service,
    required this.profile,
  });

  final AccountService service;
  final AccountProfile profile;

  @override
  State<EditProfilePage> createState() => _EditProfileState();
}

class _EditProfileState extends State<EditProfilePage> {
  final _form = GlobalKey<FormState>();

  late final _phone = TextEditingController(
    text: widget.profile.field('phone'),
  );

  late final _address = TextEditingController(
    text: widget.profile.field('address'),
  );

  late DateTime? _birthDate = DateTime.tryParse(
    widget.profile.field('date_of_birth'),
  );

  late final _birthDateController = TextEditingController(
    text: displayBirthDate(
      widget.profile.field('date_of_birth'),
    ),
  );

  bool _busy = false;
  String? _error;

  Uint8List? _photoBytes;
  String? _photoMime;
  String? _photoExtension;

  @override
  void dispose() {
    _phone.dispose();
    _address.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  Future<void> _chooseBirthDate() async {
    final currentYear = DateTime.now().year;

    final firstDate = DateTime(currentYear - 60, 1, 1);
    final lastDate = DateTime(currentYear - 17, 12, 31);

    var initialDate = _birthDate ?? lastDate;

    if (initialDate.isBefore(firstDate)) {
      initialDate = firstDate;
    }

    if (initialDate.isAfter(lastDate)) {
      initialDate = lastDate;
    }

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Select Date of Birth',
    );

    if (!mounted || selectedDate == null) return;

    setState(() {
      _birthDate = selectedDate;
      _birthDateController.text = displayBirthDate(
        selectedDate.toIso8601String(),
      );
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;

    final Map<String, dynamic> fields = {
      'date_of_birth':
      _birthDate?.toIso8601String().split('T').first,
      'phone': _phone.text.trim().isEmpty
          ? null
          : _phone.text.trim(),
      'address': _address.text.trim().isEmpty
          ? null
          : _address.text.trim(),
    };

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      String? avatarPath;

      if (_photoBytes != null) {
        avatarPath =
        '${widget.profile.id}/avatar.$_photoExtension';

        await widget.service.supabase.storage
            .from('profile-photos')
            .uploadBinary(
          avatarPath,
          _photoBytes!,
          fileOptions: FileOptions(
            contentType: _photoMime!,
            upsert: true,
          ),
        );

        fields['avatar_path'] = avatarPath;
      }

      await widget.service.updateOwnProfile(
        widget.profile.id,
        fields,
      );

      if (mounted) {
        Navigator.pop(
          context,
          AccountProfile({
            ...widget.profile.values,
            ...fields,
          }),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = accountError(
            error,
            'Could not save your profile.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _choosePhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
        maxHeight: 1200,
      );

      if (!mounted || file == null) return;

      final mime =
          file.mimeType?.toLowerCase() ?? 'image/jpeg';

      const extensions = {
        'image/jpeg': 'jpg',
        'image/png': 'png',
        'image/webp': 'webp',
      };

      final extension = extensions[mime];

      if (extension == null) {
        setState(() {
          _error = 'Choose a JPEG, PNG, or WebP photo.';
        });
        return;
      }

      final bytes = await file.readAsBytes();

      if (!mounted) return;

      if (bytes.length > 5 * 1024 * 1024) {
        setState(() {
          _error = 'Choose a photo smaller than 5 MB.';
        });
        return;
      }

      setState(() {
        _photoBytes = bytes;
        _photoMime = mime;
        _photoExtension = extension;
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = accountError(
            error,
            'Could not open your photos.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Edit Profile',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment:
          CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Center(
              child: Column(
                children: [
                  ProfilePhoto(
                    service: widget.service,
                    path: widget.profile.avatarPath,
                    size: 112,
                    bytes: _photoBytes,
                  ),
                  TextButton.icon(
                    onPressed:
                    _busy ? null : _choosePhoto,
                    icon: const Icon(
                      Icons.photo_camera_outlined,
                    ),
                    label: const Text(
                      'Choose profile photo',
                    ),
                  ),
                  Text(
                    'Photo uploads when you save changes (max 5 MB).',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _birthDateController,
              readOnly: true,
              enabled: !_busy,
              onTap: _busy ? null : _chooseBirthDate,
              decoration: InputDecoration(
                labelText: 'Date of Birth',
                hintText: 'Select Date of Birth',
                prefixIcon: const Icon(
                  Icons.calendar_today_outlined,
                ),
                suffixIcon: _birthDate == null
                    ? null
                    : IconButton(
                  tooltip: 'Clear Date of Birth',
                  onPressed: _busy
                      ? null
                      : () {
                    setState(() {
                      _birthDate = null;
                      _birthDateController
                          .clear();
                    });
                  },
                  icon: const Icon(Icons.clear),
                ),
              ),
            ),
            TextFormField(
              controller: _phone,
              enabled: !_busy,
              maxLength: 32,
              keyboardType: TextInputType.phone,
              validator: phoneNumber,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: 'Enter phone number',
                prefixIcon: Icon(Icons.phone_outlined),
                counterText: '',
              ),
            ),
            TextFormField(
              controller: _address,
              enabled: !_busy,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: 'Enter your address',
                prefixIcon: Icon(
                  Icons.location_on_outlined,
                ),
                counterText: '',
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  color: Colors.red,
                  fontSize: 13,
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor:
                  const Color(0xFFEA5D9A),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                    BorderRadius.circular(16),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text(
                  'Save Changes',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({
    super.key,
    required this.service,
    required this.path,
    required this.size,
    this.bytes,
  });

  final AccountService service;
  final String path;
  final double size;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final image = bytes;

    if (image != null) {
      return CircleAvatar(
        radius: size / 2,
        backgroundImage: MemoryImage(image),
      );
    }

    if (path.isEmpty) {
      return CircleAvatar(
        radius: size / 2,
        child: Icon(
          Icons.person_outline,
          size: size * 0.55,
        ),
      );
    }

    return FutureBuilder<String>(
      future: service.supabase.storage
          .from('profile-photos')
          .createSignedUrl(path, 3600),
      builder: (context, snapshot) => CircleAvatar(
        radius: size / 2,
        backgroundImage: snapshot.hasData
            ? NetworkImage(snapshot.data!)
            : null,
        child: snapshot.hasData
            ? null
            : Icon(
          Icons.person_outline,
          size: size * 0.55,
        ),
      ),
    );
  }
}

class _ChangePassword extends StatefulWidget {
  const _ChangePassword({
    required this.service,
  });

  final AccountService service;

  @override
  State<_ChangePassword> createState() =>
      _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _form = GlobalKey<FormState>();

  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.service.changePassword(
        _current.text,
        _password.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated.'),
        ),
      );

      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        final wrongCurrentPassword =
            error is AuthException &&
                (error.code == 'invalid_credentials' ||
                    (error.code == null &&
                        error.message.toLowerCase() ==
                            'invalid login credentials'));

        setState(() {
          _error = wrongCurrentPassword
              ? 'Please enter correct current password.'
              : accountError(
            error,
            'Could not update your password.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(
    title: 'Change password',
    children: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment:
          CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            PasswordField(
              controller: _current,
              label: 'Current password',
              validator: requiredText,
            ),
            PasswordField(
              controller: _password,
              label: 'New password',
              validator: newPassword,
            ),
            PasswordField(
              controller: _confirm,
              label: 'Confirm new password',
              validator: (value) =>
              value == _password.text
                  ? null
                  : 'Passwords do not match.',
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(
                _busy
                    ? 'Updating...'
                    : 'Update password',
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
