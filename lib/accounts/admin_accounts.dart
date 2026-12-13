import 'package:flutter/material.dart';

import 'package:mad_assignment_xiuta/app_colors.dart';
import 'account_service.dart';
import 'account_widgets.dart';

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({
    super.key,
    required this.service,
    required this.onProfile,
  });
  final AccountService service;
  final VoidCallback onProfile;
  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  final _search = TextEditingController();
  final _accounts = <AccountProfile>[];
  String? _role;
  bool _loading = true;
  bool _hasMore = false;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    final offset = more ? _accounts.length : 0;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _accounts.clear();
        _hasMore = false;
      }
    });
    try {
      final page = await widget.service.accounts(
        _search.text.trim(),
        _role,
        offset,
      );
      if (mounted && request == _request) {
        setState(() {
          _accounts.addAll(page);
          _hasMore = page.length == 30;
        });
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(
          () => _error = accountError(error, 'Could not load accounts.'),
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _open([AccountProfile? account]) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _AccountEditor(service: widget.service, profile: account),
      ),
    );
    if (mounted && updated == true) await _load();
  }

  Future<void> _block(AccountProfile account) async {
    final verb = account.active ? 'Block' : 'Unblock';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$verb ${account.name}?'),
        content: Text(
          account.active
              ? 'This account will lose access to its XiuTa data and actions.'
              : 'This account will regain access to XiuTa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _loading = true);
    try {
      await widget.service.setActive(account.id, !account.active);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            account.active ? 'Account blocked.' : 'Account unblocked.',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accountError(error, 'Could not change account access.'),
            ),
          ),
        );
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: XiuTaColors.background,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
        children: [
          SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Center(child: _UserManagementLogo()),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Admin profile',
                    onPressed: widget.onProfile,
                    icon: const Icon(
                      Icons.account_circle_outlined,
                      color: XiuTaColors.primaryStrong,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'User Management',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh accounts',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(
                  Icons.refresh,
                  color: XiuTaColors.primaryStrong,
                ),
              ),
            ],
          ),
          const Text(
            'Manage all student and staff accounts.',
            style: TextStyle(fontSize: 12, color: XiuTaColors.secondaryInk),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _loading ? null : () => _open(),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Create User'),
            style: FilledButton.styleFrom(backgroundColor: XiuTaColors.primary),
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _search,
            enabled: !_loading,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              hintText: 'Search by name, User ID or Email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Search accounts',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(Icons.search),
              ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String?>(
            segments: const [
              ButtonSegment<String?>(value: null, label: Text('All')),
              ButtonSegment<String?>(value: 'student', label: Text('Student')),
              ButtonSegment<String?>(value: 'staff', label: Text('Staff')),
            ],
            selected: {_role},
            onSelectionChanged: _loading
                ? null
                : (value) {
                    setState(() => _role = value.first);
                    _load();
                  },
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
          if (_error != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: XiuTaColors.rejected),
              ),
            ),
            OutlinedButton(
              onPressed: () => _load(),
              child: const Text('Retry'),
            ),
          ],
          if (!_loading && _error == null && _accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 26),
              child: Center(
                child: Text(
                  'No accounts match your search.',
                  style: TextStyle(color: XiuTaColors.secondaryInk),
                ),
              ),
            ),
          for (final account in _accounts)
            Card(
              margin: const EdgeInsets.only(top: 8),
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: XiuTaColors.border),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: XiuTaColors.pinkPale,
                  child: Icon(
                    account.active ? Icons.person_outline : Icons.block,
                    color: account.active
                        ? XiuTaColors.primary
                        : XiuTaColors.rejected,
                  ),
                ),
                title: Text(
                  account.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: XiuTaColors.ink,
                  ),
                ),
                subtitle: Text(
                  '${account.institutionId}\n${account.email}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
                isThreeLine: true,
                onTap: _loading ? null : () => _open(account),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: XiuTaColors.pinkCard,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        account.role == 'student' ? 'Student' : 'Staff',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: XiuTaColors.primaryStrong,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      enabled: !_loading,
                      tooltip: 'Actions for ${account.name}',
                      onSelected: (action) {
                        if (action == 'edit') {
                          _open(account);
                        } else {
                          _block(account);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('View or edit'),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Text(account.active ? 'Block' : 'Unblock'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (_hasMore && !_loading && _error == null)
            OutlinedButton(
              onPressed: () => _load(more: true),
              child: const Text('Load more'),
            ),
        ],
      ),
    ),
  );
}

class _UserManagementLogo extends StatelessWidget {
  const _UserManagementLogo();
  @override
  Widget build(BuildContext context) => const XiuTaPageLogo();
}


class _AccountEditor extends StatefulWidget {
  const _AccountEditor({
    required this.service,
    this.profile,
  });

  final AccountService service;
  final AccountProfile? profile;

  @override
  State<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<_AccountEditor> {
  final _form = GlobalKey<FormState>();

  late String _role = widget.profile?.role ?? 'student';

  late final _name = TextEditingController(
    text: widget.profile?.name,
  );

  late final _email = TextEditingController(
    text: widget.profile?.email,
  );

  late final _phone = TextEditingController(
    text: widget.profile?.field('phone'),
  );

  List<Map<String, dynamic>> _faculties = [];
  List<Map<String, dynamic>> _programmes = [];

  String? _facultyId;
  String? _programmeId;
  String? _error;

  bool _busy = false;
  bool _loadingFaculties = true;
  bool _loadingProgrammes = false;

  int _programmeRequest = 0;

  bool get _creating => widget.profile == null;

  @override
  void initState() {
    super.initState();
    _loadFaculties();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _loadFaculties() async {
    setState(() {
      _loadingFaculties = true;
      _error = null;
    });

    try {
      final faculties = await widget.service.getFaculties();

      if (!mounted) return;

      String? selectedFaculty;

      for (final faculty in faculties) {
        if (faculty['name'] == widget.profile?.field('faculty')) {
          selectedFaculty = faculty['id'] as String;
          break;
        }
      }

      setState(() {
        _faculties = faculties;
        _facultyId = selectedFaculty;
      });

      if (_facultyId != null && _role == 'student') {
        await _loadProgrammes(
          _facultyId!,
          restoreSelection: true,
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = accountError(
            error,
            'Could not load faculties.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loadingFaculties = false);
      }
    }
  }

  Future<void> _loadProgrammes(
      String facultyId, {
        bool restoreSelection = false,
      }) async {
    final request = ++_programmeRequest;

    setState(() {
      _loadingProgrammes = true;
      _programmes = [];
      _programmeId = null;
      _error = null;
    });

    try {
      final programmes = await widget.service.getProgrammes(
        facultyId,
      );

      if (!mounted || request != _programmeRequest) return;

      String? selectedProgramme;

      if (restoreSelection) {
        for (final programme in programmes) {
          if (programme['name'] ==
              widget.profile?.field('programme')) {
            selectedProgramme = programme['id'] as String;
            break;
          }
        }
      }

      setState(() {
        _programmes = programmes;
        _programmeId = selectedProgramme;
      });
    } catch (error) {
      if (mounted && request == _programmeRequest) {
        setState(() {
          _error = accountError(
            error,
            'Could not load programmes.',
          );
        });
      }
    } finally {
      if (mounted && request == _programmeRequest) {
        setState(() => _loadingProgrammes = false);
      }
    }
  }

  void _changeRole(String? role) {
    if (role == null) return;

    ++_programmeRequest;

    setState(() {
      _role = role;
      _programmeId = null;
      _programmes = [];
      _loadingProgrammes = false;
    });

    if (_role == 'student' && _facultyId != null) {
      _loadProgrammes(_facultyId!);
    }
  }

  void _changeFaculty(String? facultyId) {
    ++_programmeRequest;

    setState(() {
      _facultyId = facultyId;
      _programmeId = null;
      _programmes = [];
      _loadingProgrammes = false;
    });

    if (facultyId != null && _role == 'student') {
      _loadProgrammes(facultyId);
    }
  }

  String _selectedName(
      List<Map<String, dynamic>> items,
      String? id,
      ) {
    for (final item in items) {
      if (item['id'] == id) {
        return item['name'] as String;
      }
    }

    return '';
  }

  Future<void> _save() async {
    if (_busy || _loadingFaculties || _loadingProgrammes) {
      return;
    }

    if (!_form.currentState!.validate()) return;

    final fields = {
      'full_name': _name.text.trim(),
      'faculty': _selectedName(_faculties, _facultyId),
      'programme': _role == 'student'
          ? _selectedName(_programmes, _programmeId)
          : '',
      'phone': _phone.text.trim(),
    };

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_creating) {
        final userId = await widget.service.invite({
          ...fields,
          'role': _role,
          'email': _email.text.trim().toLowerCase(),
        });

        if (!mounted) return;

        await _showSuccess(userId);
      } else {
        await widget.service.updateAccount(
          widget.profile!.id,
          fields,
        );

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account updated successfully.'),
          ),
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      debugPrint('Create account error: $error');

      if (mounted) {
        setState(() {
          _error = error.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _showSuccess(String userId) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        title: const Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: XiuTaColors.pinkPale,
              child: Icon(
                Icons.check_circle_outline,
                size: 42,
                color: XiuTaColors.primaryStrong,
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Account Created!',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Generated User ID'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: XiuTaColors.pinkPale,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                userId,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: XiuTaColors.primaryStrong,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'An activation code has been sent to '
                  '${_email.text.trim()}.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'The user must activate the account '
                  'and create a password before logging in.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: XiuTaColors.secondaryInk,
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
      String label,
      TextEditingController controller,
      IconData icon,
      int limit, {
        bool locked = false,
        TextInputType? keyboard,
        FormFieldValidator<String>? validator,
      }) {
    return TextFormField(
      controller: controller,
      readOnly: locked,
      enabled: !_busy,
      maxLength: limit,
      keyboardType: keyboard,
      validator: locked ? null : validator ?? requiredText,
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        prefixIcon: Icon(
          icon,
          color: XiuTaColors.primaryStrong,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: XiuTaColors.ink,
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: XiuTaColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: children,
      ),
    );
  }

  Widget _idCard() {
    final year = DateTime.now().toUtc()
        .add(const Duration(hours: 8))
        .year
        .toString()
        .substring(2);

    final format = _role == 'student'
        ? 'S${year}XXXXX'
        : 'TXXXXX';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: XiuTaColors.pinkPale,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.badge_outlined,
            color: XiuTaColors.primaryStrong,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'User ID',
                  style: TextStyle(
                    color: XiuTaColors.secondaryInk,
                    fontSize: 12,
                  ),
                ),
                Text(
                  _creating
                      ? format
                      : widget.profile!.institutionId,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: XiuTaColors.primaryStrong,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AccountPage(
      title: _creating ? 'Create User' : 'Account Details',
      children: [
        if (_creating)
          const Text(
            'Create a new student or staff account.',
            style: TextStyle(
              color: XiuTaColors.secondaryInk,
            ),
          ),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _card([
                _sectionTitle('Account Information'),
                if (_creating)
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Account Role',
                      prefixIcon: Icon(Icons.people_outline),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'student',
                        child: Text('Student'),
                      ),
                      DropdownMenuItem(
                        value: 'staff',
                        child: Text('Staff'),
                      ),
                    ],
                    onChanged: _busy ? null : _changeRole,
                  )
                else
                  Text(
                    'Role: ${_role.toUpperCase()}',
                  ),
                if (!_creating) _idCard(),
              ]),
              _card([
                _sectionTitle('Personal Information'),
                _field(
                  'Full Name',
                  _name,
                  Icons.person_outline,
                  120,
                ),
                _field(
                  'Email Address',
                  _email,
                  Icons.email_outlined,
                  254,
                  locked: !_creating,
                  keyboard: TextInputType.emailAddress,
                  validator: universityEmail,
                ),
                _field(
                  'Phone Number (Optional)',
                  _phone,
                  Icons.phone_outlined,
                  32,
                  keyboard: TextInputType.phone,
                  validator: phoneNumber,
                ),
              ]),
              _card([
                _sectionTitle('Academic Information'),
                if (_loadingFaculties)
                  const LinearProgressIndicator(),
                DropdownButtonFormField<String>(
                  key: ValueKey('faculty_$_facultyId'),
                  initialValue: _facultyId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Faculty',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  hint: const Text('Select Faculty'),
                  items: _faculties.map((faculty) {
                    return DropdownMenuItem<String>(
                      value: faculty['id'] as String,
                      child: Text(
                        faculty['name'] as String,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  validator: (value) =>
                  value == null ? 'Please select a faculty.' : null,
                  onChanged: _busy || _loadingFaculties
                      ? null
                      : _changeFaculty,
                ),
                if (!_loadingFaculties && _faculties.isEmpty)
                  TextButton.icon(
                    onPressed: _busy ? null : _loadFaculties,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reload Faculties'),
                  ),
                if (_role == 'student') ...[
                  if (_loadingProgrammes)
                    const LinearProgressIndicator(),
                  DropdownButtonFormField<String>(
                    key: ValueKey(
                      'programme_${_facultyId}_$_programmeId',
                    ),
                    initialValue: _programmeId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Programme',
                      prefixIcon: Icon(Icons.menu_book_outlined),
                    ),
                    hint: Text(
                      _facultyId == null
                          ? 'Select Faculty First'
                          : 'Select Programme',
                    ),
                    items: _programmes.map((programme) {
                      return DropdownMenuItem<String>(
                        value: programme['id'] as String,
                        child: Text(
                          programme['name'] as String,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    validator: (value) => value == null
                        ? 'Please select a programme.'
                        : null,
                    onChanged: _busy ||
                        _loadingProgrammes ||
                        _facultyId == null
                        ? null
                        : (value) {
                      setState(() {
                        _programmeId = value;
                      });
                    },
                  ),
                  if (_facultyId != null &&
                      !_loadingProgrammes &&
                      _programmes.isEmpty)
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _loadProgrammes(_facultyId!),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reload Programmes'),
                    ),
                ],
              ]),
              if (_creating)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: XiuTaColors.pinkPale,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.mark_email_unread_outlined,
                        color: XiuTaColors.primaryStrong,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'A 6-digit activation code will be '
                              'sent to the registered email. '
                              'The user will create their own password.',
                          style: TextStyle(
                            fontSize: 12,
                            color: XiuTaColors.secondaryInk,
                          ),
                        ),
                      ),
                    ],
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
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: XiuTaColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: _busy ||
                      _loadingFaculties ||
                      _loadingProgrammes
                      ? null
                      : _save,
                  icon: _busy
                      ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                      : Icon(
                    _creating
                        ? Icons.person_add_alt
                        : Icons.save_outlined,
                  ),
                  label: Text(
                    _busy
                        ? 'Please wait...'
                        : _creating
                        ? 'Create Account & Send OTP'
                        : 'Save Changes',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
