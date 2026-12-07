import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../screens/person_edit.dart';
import 'tokens.dart';
import 'widgets.dart';

/// Bottom sheet to choose a person (or add a new one). Returns the person id.
Future<int?> pickPerson(BuildContext context, {String title = 'Choose person', bool includeHousehold = true}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, scroll) => Live<List<Person>>(
        load: () => Repo.i.people(),
        builder: (context, people) {
          final list = people.where((p) => includeHousehold || !p.isHousehold).toList();
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text(title, style: T.title)),
              Material(
                color: C.tile,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.tile), side: const BorderSide(color: C.border)),
                child: ListTile(
                  leading: const CategoryBadge(Icons.person_add_alt, size: 40),
                  title: const Text('New person', style: T.body),
                  onTap: () async {
                    final id = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => const PersonEditScreen()));
                    if (id != null && context.mounted) Navigator.of(context).pop(id);
                  },
                ),
              ),
              const SizedBox(height: 8),
              for (final p in list)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Avatar(person: p, size: 40),
                  title: Text(p.name, style: T.body),
                  subtitle: p.relation == null || p.relation!.isEmpty ? null : Text(p.relation!, style: T.small),
                  onTap: () => Navigator.of(context).pop(p.id),
                ),
            ],
          );
        },
      ),
    ),
  );
}

Future<int?> pickAccount(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    builder: (context) => Live<List<Account>>(
      load: () => Repo.i.accounts(),
      builder: (context, accounts) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text('Paid from / to', style: T.title)),
          for (final a in accounts)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: CategoryBadge(
                  a.type == 'cash'
                      ? Icons.payments_outlined
                      : a.type == 'card'
                          ? Icons.credit_card
                          : Icons.account_balance_outlined,
                  size: 40),
              title: Text(a.name, style: T.body),
              onTap: () => Navigator.of(context).pop(a.id),
            ),
        ],
      ),
    ),
  );
}

Future<DateTime?> pickDate(BuildContext context, DateTime initial, {DateTime? first, DateTime? last}) {
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first ?? DateTime(2015),
    lastDate: last ?? DateTime.now().add(const Duration(days: 3650)),
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: C.white,
          onPrimary: Colors.black,
          surface: C.panel,
          onSurface: C.text,
        ),
      ),
      child: child!,
    ),
  );
}
