import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/models.dart';
import '../data/native.dart';
import '../data/repo.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

/// Create or edit a person. Pops with the person's id.
class PersonEditScreen extends StatefulWidget {
  final Person? person;
  const PersonEditScreen({super.key, this.person});

  @override
  State<PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends State<PersonEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _relation;
  late final TextEditingController _phone;
  late final TextEditingController _upi;
  late final TextEditingController _aliases;
  String? _photo;
  int? _recoverFrom;
  Person? _recoverPerson;

  @override
  void initState() {
    super.initState();
    final x = widget.person;
    _name = TextEditingController(text: x?.name ?? '');
    _relation = TextEditingController(text: x?.relation ?? '');
    _phone = TextEditingController(text: x?.phone ?? '');
    _upi = TextEditingController(text: x?.upiIds.join(', ') ?? '');
    _aliases = TextEditingController(text: x?.aliases.map((a) => a.toUpperCase()).join(', ') ?? '');
    _photo = x?.photoPath;
    _recoverFrom = x?.recoverFromId;
    if (_recoverFrom != null) {
      Repo.i.person(_recoverFrom).then((v) {
        if (mounted) setState(() => _recoverPerson = v);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _relation.dispose();
    _phone.dispose();
    _upi.dispose();
    _aliases.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (f == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'photos'));
    if (!folder.existsSync()) folder.createSync(recursive: true);
    final dest = p.join(folder.path, 'p_${DateTime.now().millisecondsSinceEpoch}${p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path)}');
    await File(f.path).copy(dest);
    setState(() => _photo = dest);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, 'Enter a name');
      return;
    }
    final base = widget.person;
    final upis = _upi.text.split(RegExp(r'[,\s]+')).map((s) => s.trim().toLowerCase()).where((s) => s.contains('@')).toList();
    final person = Person(
      id: base?.id,
      name: name,
      photoPath: _photo,
      relation: _relation.text.trim().isEmpty ? null : _relation.text.trim(),
      phone: _phone.text.trim().isEmpty
          ? null
          : _phone.text.split(RegExp(r'[,;/]')).map((x) => x.trim()).where((x) => x.isNotEmpty).join(', '),
      upiIds: upis,
      aliases: _aliases.text.split(',').map((a) => a.trim().toLowerCase()).where((a) => a.length >= 2).toList(),
      isMe: base?.isMe ?? false,
      isHousehold: base?.isHousehold ?? false,
      recoverFromId: _recoverFrom == base?.id ? null : _recoverFrom,
    );
    final id = await Repo.i.savePerson(person);
    if (mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.person != null;
    final preview = Person(id: widget.person?.id ?? 1, name: _name.text.isEmpty ? '?' : _name.text, photoPath: _photo);
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(editing ? 'Edit person' : 'New person'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () => _photoSheet(context),
                    child: Stack(children: [
                      Avatar(person: preview, size: 96),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: C.white, border: Border.all(color: C.ground, width: 2)),
                          child: const Icon(Icons.photo_camera_outlined, size: 16, color: Colors.black),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    onPressed: () async {
                      final c = await Native.pickContact();
                      if (c == null) return;
                      setState(() {
                        if (c['name']!.isNotEmpty) _name.text = c['name']!;
                        final ph = c['phone']!.replaceAll(RegExp(r'[^0-9+]'), '');
                        if (ph.isNotEmpty && !_phone.text.contains(ph)) {
                          _phone.text = _phone.text.trim().isEmpty ? ph : '${_phone.text.trim()}, $ph';
                        }
                      });
                    },
                    icon: const Icon(Icons.contacts_outlined, color: C.text, size: 18),
                    label: const Text('Pick from contacts', style: TextStyle(color: C.text, fontFamily: T.family)),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  style: T.body,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: fieldDecoration('Name'),
                ),
                const SizedBox(height: 10),
                TextField(controller: _relation, style: T.body, textCapitalization: TextCapitalization.words, decoration: fieldDecoration('Relation', hint: 'Dad, Brother, Friend…')),
                const SizedBox(height: 10),
                TextField(controller: _phone, style: T.body, keyboardType: TextInputType.phone, decoration: fieldDecoration('Phone numbers', hint: '98xxxxxxxx, 70xxxxxxxx')),
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text('Separate several with commas. The first one is used for WhatsApp reminders.', style: T.small),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _upi,
                  style: T.body,
                  keyboardType: TextInputType.emailAddress,
                  decoration: fieldDecoration('UPI IDs', hint: 'name@okaxis, 98xxxxxxxx@ybl'),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text('Payments to or from these UPI IDs are matched to this person automatically.', style: T.small),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _aliases,
                  style: T.body,
                  textCapitalization: TextCapitalization.characters,
                  decoration: fieldDecoration('Also shows up in bank SMS as', hint: 'RAHUL K, RAHUL KUMAR'),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text(
                      'Names their bank accounts show in your SMS. Any of these, their UPI IDs or a UPI ID made from their phone number matches them.',
                      style: T.small),
                ),
                if (widget.person?.isMe != true) ...[
                  const SizedBox(height: 20),
                  const Text('Recover rule', style: T.section),
                  const SizedBox(height: 6),
                  Text(
                    'When you buy something for ${_name.text.isEmpty ? 'this person' : _name.text}, who pays you back?',
                    style: T.label,
                  ),
                  const SizedBox(height: 10),
                  PickerField(
                    label: 'Recover from',
                    value: _recoverPerson?.name ?? 'Nobody',
                    leading: _recoverPerson == null ? const CategoryBadge(Icons.undo, size: 32) : Avatar(person: _recoverPerson, size: 32),
                    onTap: () async {
                      final id = await pickPerson(context, title: 'Who pays back?', includeHousehold: false);
                      if (id == null) return;
                      final rp = await Repo.i.person(id);
                      setState(() {
                        _recoverFrom = id;
                        _recoverPerson = rp;
                      });
                    },
                    onClear: _recoverFrom == null
                        ? null
                        : () => setState(() {
                              _recoverFrom = null;
                              _recoverPerson = null;
                            }),
                  ),
                ],
                if (editing && widget.person?.isMe != true && widget.person?.isHousehold != true) ...[
                  const SizedBox(height: 28),
                  PillButton(
                    label: 'Remove person',
                    primary: false,
                    icon: Icons.delete_outline,
                    onTap: () async {
                      final ok = await confirm(context, 'Remove ${widget.person!.name}?',
                          'They will be hidden from lists. Their past entries and dues stay.', yes: 'Remove');
                      if (!ok) return;
                      await Repo.i.archivePerson(widget.person!.id!);
                      if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(width: double.infinity, child: PillButton(label: 'Save', icon: Icons.check, onTap: _save)),
          ),
        ]),
      ),
    );
  }

  void _photoSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: C.text),
            title: const Text('Choose from gallery', style: T.body),
            onTap: () {
              Navigator.pop(c);
              _pickPhoto(ImageSource.gallery);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: C.text),
            title: const Text('Take a photo', style: T.body),
            onTap: () {
              Navigator.pop(c);
              _pickPhoto(ImageSource.camera);
            },
          ),
          if (_photo != null)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined, color: C.text),
              title: const Text('Remove photo', style: T.body),
              onTap: () {
                Navigator.pop(c);
                setState(() => _photo = null);
              },
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}
