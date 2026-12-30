import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/photo_crop_rotate_dialog.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';

class MemberFormScreen extends ConsumerStatefulWidget {
  final Member? existingMember;

  const MemberFormScreen({super.key, this.existingMember});

  @override
  ConsumerState<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends ConsumerState<MemberFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _notesCtrl;
  final _passwordCtrl = TextEditingController();
  bool _passwordManuallyEdited = false;
  String? _gender;
  late String _vibhag;

  Uint8List? _pickedPhotoBytes;
  bool _isSaving = false;
  String? _errorText;

  bool get _isEditing => widget.existingMember != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existingMember?.fullName ?? '');
    _mobileCtrl =
        TextEditingController(text: widget.existingMember?.mobileNumber ?? '');
    _emailCtrl = TextEditingController(text: widget.existingMember?.email ?? '');
    _addressCtrl =
        TextEditingController(text: widget.existingMember?.address ?? '');
    _dobCtrl =
        TextEditingController(text: widget.existingMember?.dateOfBirth ?? '');
    _notesCtrl = TextEditingController(text: widget.existingMember?.notes ?? '');
    final g = widget.existingMember?.gender;
    if (g == 'Male' || g == 'Female' || g == 'Other') {
      _gender = g;
    }
    _vibhag = widget.existingMember?.vibhag ?? ref.read(activeVibhagProvider);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _dobCtrl.dispose();
    _notesCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 90,
    );
    if (xFile != null && mounted) {
      final rawBytes = await xFile.readAsBytes();
      if (!mounted) return;
      final isGu = AppLocalizations.of(context)?.localeName == 'gu';
      final adjusted = await ProfilePhotoProcessor.prepare(
        context,
        rawBytes,
        isGu: isGu,
      );
      if (adjusted != null && mounted) {
        setState(() => _pickedPhotoBytes = adjusted);
      }
    }
  }

  Future<void> _pickDob() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_dobCtrl.text) ?? DateTime(1998, 1, 1),
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      _dobCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final l10n = AppLocalizations.of(context)!;
    final repo = ref.read(memberRepositoryProvider);
    final existingMembers = ref.read(membersStreamProvider).valueOrNull ?? [];

    final normMobile = repo.normalizeMobile(_mobileCtrl.text);
    final normEmail = _emailCtrl.text.trim().toLowerCase();

    final duplicateMobile = existingMembers.any(
      (m) => m.mobileNumber == normMobile && m.id != widget.existingMember?.id,
    );
    if (duplicateMobile) {
      setState(() => _errorText = l10n.duplicateMobileError);
      return;
    }
    final duplicateEmail = existingMembers.any(
      (m) => m.email.toLowerCase() == normEmail && m.id != widget.existingMember?.id,
    );
    if (duplicateEmail) {
      setState(() => _errorText = l10n.duplicateEmailError);
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      if (_isEditing) {
        await repo.updateMember(
          existing: widget.existingMember!,
          fullName: _nameCtrl.text,
          mobileNumber: normMobile,
          email: normEmail,
          notes: _notesCtrl.text,
          address: _addressCtrl.text,
          dateOfBirth: _dobCtrl.text,
          gender: _gender,
          vibhag: _vibhag,
          newPhotoBytes: _pickedPhotoBytes,
        );
      } else {
        await repo.createMember(
          fullName: _nameCtrl.text,
          mobileNumber: normMobile,
          email: normEmail,
          initialPassword: _passwordCtrl.text.trim(),
          notes: _notesCtrl.text,
          address: _addressCtrl.text,
          dateOfBirth: _dobCtrl.text,
          gender: _gender,
          vibhag: _vibhag,
          photoBytes: _pickedPhotoBytes,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.memberSaved)),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = e.toString());
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMainAdmin = ref.watch(currentAppUserProvider).valueOrNull?.isMainAdmin == true;

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: _isEditing ? l10n.editMember : l10n.addMember,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.accentGold,
                                    width: 2,
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 46,
                                  backgroundColor: AppColors.borderSoft,
                                  child: _pickedPhotoBytes != null
                                      ? ClipOval(
                                          child: Image.memory(
                                            _pickedPhotoBytes!,
                                            width: 92,
                                            height: 92,
                                            fit: BoxFit.cover,
                                            alignment: const Alignment(0, -0.78),
                                          ),
                                        )
                                      : (widget.existingMember?.displayPhotoUrl !=
                                              null)
                                          ? ClipOval(
                                              child: Image.network(
                                                widget.existingMember!
                                                    .displayPhotoUrl!,
                                                width: 92,
                                                height: 92,
                                                fit: BoxFit.cover,
                                                alignment:
                                                    const Alignment(0, -0.78),
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                  Icons.person,
                                                  size: 46,
                                                  color:
                                                      AppColors.primaryMaroon,
                                                ),
                                              ),
                                            )
                                          : const Icon(
                                              Icons.person,
                                              size: 46,
                                              color: AppColors.primaryMaroon,
                                            ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextButton.icon(
                                    onPressed: () =>
                                        _pickImage(ImageSource.camera),
                                    icon: const Icon(Icons.camera_alt_outlined,
                                        size: 18),
                                    label: Text(l10n.camera),
                                  ),
                                  TextButton.icon(
                                    onPressed: () =>
                                        _pickImage(ImageSource.gallery),
                                    icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 18),
                                    label: Text(l10n.gallery),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_errorText != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.errorRed.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _errorText!,
                              style: const TextStyle(color: AppColors.errorRed),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _nameCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.fullName,
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? l10n.fieldRequired
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          onChanged: (val) {
                            if (!_isEditing && !_passwordManuallyEdited) {
                              final digits = val.replaceAll(RegExp(r'[^0-9]'), '');
                              if (digits.length >= 6) {
                                _passwordCtrl.text =
                                    digits.substring(digits.length - 6);
                              }
                            }
                          },
                          decoration: InputDecoration(
                            labelText: l10n.mobileNumber,
                            prefixIcon: const Icon(Icons.phone_outlined),
                          ),
                          validator: (v) => (v == null ||
                                  v
                                          .replaceAll(RegExp(r'[^0-9]'), '')
                                          .length <
                                      10)
                              ? l10n.invalidIdentifier
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            labelText: l10n.emailLabel,
                            prefixIcon: const Icon(Icons.email_outlined),
                          ),
                          validator: (v) => (v == null ||
                                  !v.contains('@') ||
                                  !v.contains('.'))
                              ? l10n.invalidEmail
                              : null,
                        ),
                        if (!_isEditing) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _passwordCtrl,
                            onChanged: (_) => _passwordManuallyEdited = true,
                            decoration: InputDecoration(
                              labelText: l10n.initialPasswordLabel,
                              hintText: l10n.localeName == 'gu'
                                  ? 'મોબાઈલના છેલ્લા 6 અંક આપમેળે સેટ થશે'
                                  : 'Auto-filled from last 6 digits of mobile',
                              prefixIcon: const Icon(Icons.lock_outline),
                            ),
                            validator: (v) => (v == null || v.trim().length < 6)
                                ? l10n.fieldRequired
                                : null,
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _addressCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.addressLabel,
                            prefixIcon: const Icon(Icons.location_on_outlined),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _dobCtrl,
                                readOnly: true,
                                onTap: _pickDob,
                                decoration: InputDecoration(
                                  labelText: l10n.dobLabel,
                                  prefixIcon: const Icon(Icons.cake_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: _gender,
                                decoration:
                                    InputDecoration(labelText: l10n.genderLabel),
                                items: [
                                  DropdownMenuItem(
                                      value: 'Male',
                                      child: Text(l10n.localeName == 'gu'
                                          ? 'પુરુષ'
                                          : 'Male')),
                                  DropdownMenuItem(
                                      value: 'Female',
                                      child: Text(l10n.localeName == 'gu'
                                          ? 'સ્ત્રી'
                                          : 'Female')),
                                  DropdownMenuItem(
                                      value: 'Other',
                                      child: Text(l10n.localeName == 'gu'
                                          ? 'અન્ય'
                                          : 'Other')),
                                ],
                                onChanged: (v) => setState(() => _gender = v),
                              ),
                            ),
                          ],
                        ),
                        if (isMainAdmin) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: _vibhag,
                            decoration: const InputDecoration(
                              labelText: 'વિભાગ (Vibhag)',
                              prefixIcon: Icon(Icons.account_tree_outlined),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'A', child: Text('વિભાગ A (Vibhag A)')),
                              DropdownMenuItem(value: 'B', child: Text('વિભાગ B (Vibhag B)')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _vibhag = v);
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _notesCtrl,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: l10n.notesLabel,
                            prefixIcon: const Icon(Icons.notes_outlined),
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(l10n.save),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
