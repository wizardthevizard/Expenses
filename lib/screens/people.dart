import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'person_detail.dart';
import 'person_edit.dart';

class _PeopleData {
  final List<Person> people;
  final Map<int, PersonBalance> bal;
  const _PeopleData(this.people, this.bal);
}

class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<_PeopleData>(
      load: () async => _PeopleData(await Repo.i.people(), await Repo.i.balances()),
      builder: (context, d) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          Row(children: [
            const Expanded(child: Text('People', style: T.title)),
            RoundButton(
              icon: Icons.person_add_alt,
              tooltip: 'Add person',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PersonEditScreen())),
            ),
          ]),
          const SizedBox(height: 6),
          const Text('Family and friends you spend for, lend to or borrow from.', style: T.label),
          const SizedBox(height: 16),
          if (d.people.isEmpty)
            const Panel(radius: R.card, child: EmptyNote('Add your family and friends to track who owes what.', icon: Icons.people_outline))
          else
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.78,
              children: [
                for (final p in d.people) _PersonTile(person: p, balance: d.bal[p.id]),
              ],
            ),
        ],
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  final Person person;
  final PersonBalance? balance;
  const _PersonTile({required this.person, required this.balance});

  @override
  Widget build(BuildContext context) {
    final net = balance?.net ?? 0;
    final label = net > 0
        ? 'owes ${inr(net)}'
        : net < 0
            ? 'you owe ${inr(-net)}'
            : 'settled';
    return Material(
      color: C.tile,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.tile), side: const BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonDetailScreen(personId: person.id!))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Avatar(person: person, size: 56),
            const SizedBox(height: 10),
            Text(person.name, style: T.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(label,
                style: T.small.copyWith(color: net == 0 ? C.muted : C.textSecondary, fontWeight: net > 0 ? FontWeight.w600 : FontWeight.w400),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}
