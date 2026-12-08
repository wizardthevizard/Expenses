import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

class _CD {
  final List<Category> cats;
  final Map<int, int> budgets;
  final Map<int, int> spent;
  const _CD(this.cats, this.budgets, this.spent);
}

/// Add, rename and delete categories, and set a monthly budget for each.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  Future<_CD> _load() async {
    final now = DateTime.now();
    final spent = {
      for (final c in await Repo.i.spendByCategory(monthStart(now), nextMonthStart(now)))
        if (c.categoryId != null) c.categoryId!: c.total
    };
    return _CD(await Repo.i.categories(), await Repo.i.categoryBudgets(), spent);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('Categories & budgets', actions: [
            RoundButton(icon: Icons.add, tooltip: 'Add category', onTap: () => editCategory(context, null, null)),
          ]),
          Expanded(
            child: Live<_CD>(
              load: _load,
              builder: (context, d) {
                final exp = d.cats.where((c) => c.kind == 'expense').toList();
                final inc = d.cats.where((c) => c.kind == 'income').toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
                      child: Text('Set a monthly budget on any category. Insights shows how much of it is used.', style: T.label),
                    ),
                    const SectionHeader('Spending'),
                    RowsCard(children: [
                      for (final c in exp)
                        _CatRow(cat: c, budget: d.budgets[c.id], spent: d.spent[c.id] ?? 0,
                            onTap: () => editCategory(context, c, d.budgets[c.id])),
                    ]),
                    const SectionHeader('Income'),
                    RowsCard(children: [
                      for (final c in inc) _CatRow(cat: c, budget: null, spent: null, onTap: () => editCategory(context, c, null)),
                    ]),
                  ],
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _CatRow extends StatelessWidget {
  final Category cat;
  final int? budget;
  final int? spent;
  final VoidCallback onTap;
  const _CatRow({required this.cat, required this.budget, required this.spent, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            CategoryBadge(iconFor(cat.icon), size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(cat.name, style: T.body),
                if (budget != null)
                  Text('${inr(spent ?? 0)} of ${inr(budget!)} this month', style: T.small)
                else if (spent != null)
                  const Text('No budget', style: T.small),
              ]),
            ),
            const Icon(Icons.chevron_right, color: C.muted, size: 20),
          ]),
        ),
      );
}

/// Bottom sheet to create or edit a category (and its budget).
Future<void> editCategory(BuildContext context, Category? c, int? budget, {String kind = 'expense'}) async {
  final name = TextEditingController(text: c?.name ?? '');
  final budgetCtl = TextEditingController(text: budget == null ? '' : '${budget ~/ 100}');
  var kindSel = c?.kind ?? kind;
  var icon = c?.icon ?? 'other';
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSt) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c == null ? 'New category' : 'Edit category', style: T.title),
            const SizedBox(height: 14),
            if (c == null) ...[
              ChoiceChips<String>(
                options: const ['expense', 'income'],
                selected: kindSel,
                label: (v) => v == 'expense' ? 'Spending' : 'Income',
                onSelected: (v) => setSt(() => kindSel = v),
              ),
              const SizedBox(height: 12),
            ],
            TextField(controller: name, style: T.body, textCapitalization: TextCapitalization.sentences, decoration: fieldDecoration('Name')),
            const SizedBox(height: 12),
            const Text('Icon', style: T.label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in categoryIcons.entries)
                GestureDetector(
                  onTap: () => setSt(() => icon = e.key),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: icon == e.key ? C.white : C.tile,
                      border: Border.all(color: icon == e.key ? C.white : C.borderStrong),
                    ),
                    child: Icon(e.value, size: 20, color: icon == e.key ? Colors.black : C.textSecondary),
                  ),
                ),
            ]),
            if (kindSel == 'expense') ...[
              const SizedBox(height: 12),
              TextField(
                controller: budgetCtl,
                style: T.body,
                keyboardType: TextInputType.number,
                decoration: fieldDecoration('Monthly budget (optional)', prefix: '₹ '),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              if (c != null) ...[
                Expanded(child: PillButton(label: 'Delete', primary: false, onTap: () => Navigator.pop(sheet, 'delete'))),
                const SizedBox(width: 8),
              ],
              Expanded(child: PillButton(label: 'Save', onTap: () => Navigator.pop(sheet, 'save'))),
            ]),
          ]),
        ),
      ),
    ),
  );
  if (action == 'delete' && c != null) {
    if (!context.mounted) return;
    final ok = await confirm(context, 'Delete "${c.name}"?', 'Entries in it stay, but become uncategorised.');
    if (ok) await Repo.i.deleteCategory(c.id!);
    return;
  }
  if (action != 'save' || name.text.trim().isEmpty) return;
  int id;
  if (c == null) {
    id = await Repo.i.addCategory(Category(name: name.text.trim(), kind: kindSel, icon: icon));
  } else {
    id = c.id!;
    await Repo.i.updateCategory(Category(id: c.id, name: name.text.trim(), kind: c.kind, icon: icon));
  }
  if (kindSel == 'expense') await Repo.i.setCategoryBudget(id, parsePaise(budgetCtl.text));
}
