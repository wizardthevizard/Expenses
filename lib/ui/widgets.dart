import 'dart:io';

import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'tokens.dart';

// ------------------------------------------------------------------ icons
const categoryIcons = <String, IconData>{
  'food': Icons.restaurant_outlined,
  'groceries': Icons.local_grocery_store_outlined,
  'transport': Icons.directions_bus_outlined,
  'fuel': Icons.local_gas_station_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'bills': Icons.receipt_long_outlined,
  'rent': Icons.home_outlined,
  'education': Icons.school_outlined,
  'health': Icons.favorite_border,
  'fun': Icons.movie_outlined,
  'travel': Icons.flight_takeoff_outlined,
  'gift': Icons.card_giftcard_outlined,
  'bike': Icons.two_wheeler_outlined,
  'car': Icons.directions_car_outlined,
  'scooty': Icons.moped_outlined,
  'print': Icons.print_outlined,
  'subscriptions': Icons.subscriptions_outlined,
  'care': Icons.spa_outlined,
  'fees': Icons.gavel_outlined,
  'doctor': Icons.medical_services_outlined,
  'medicine': Icons.medication_outlined,
  'wallet': Icons.account_balance_wallet_outlined,
  'salary': Icons.work_outline,
  'refund': Icons.undo_outlined,
  'other': Icons.category_outlined,
};

IconData iconFor(String key) => categoryIcons[key] ?? Icons.category_outlined;

IconData kindIcon(String kind) => switch (kind) {
      TxnKind.lend => Icons.north_east,
      TxnKind.borrow => Icons.south_west,
      TxnKind.repayIn => Icons.call_received,
      TxnKind.repayOut => Icons.call_made,
      TxnKind.emi => Icons.account_balance_outlined,
      TxnKind.withdraw => Icons.local_atm,
      TxnKind.income => Icons.south,
      _ => Icons.north,
    };

// ------------------------------------------------------------------ live data
/// Loads data and reloads it whenever the repository changes.
class Live<V> extends StatefulWidget {
  final Future<V> Function() load;
  final Widget Function(BuildContext context, V data) builder;
  final Widget? loading;
  const Live({super.key, required this.load, required this.builder, this.loading});

  @override
  State<Live<V>> createState() => _LiveState<V>();
}

class _LiveState<V> extends State<Live<V>> {
  V? _data;
  bool _has = false;
  Object? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    Repo.i.changes.addListener(_reload);
    _reload();
  }

  @override
  void didUpdateWidget(covariant Live<V> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reload();
  }

  @override
  void dispose() {
    Repo.i.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final g = ++_gen;
    try {
      final d = await widget.load();
      if (!mounted || g != _gen) return;
      setState(() {
        _data = d;
        _has = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || g != _gen) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && !_has) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Something went wrong: $_error', style: T.label),
      );
    }
    if (!_has) {
      return widget.loading ??
          const SizedBox(
            height: 160,
            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: C.muted))),
          );
    }
    return widget.builder(context, _data as V);
  }
}

// ------------------------------------------------------------------ surfaces
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color color;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.radius = R.panel, this.color = C.panel});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: C.border),
        ),
        child: child,
      );
}

/// A small square-ish tile like the AC panel's Mode / Fan speed tiles.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool highlight;
  const StatTile({super.key, required this.icon, required this.label, required this.value, this.onTap, this.highlight = false});

  @override
  Widget build(BuildContext context) => Material(
        color: C.tile,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.tile), side: const BorderSide(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon, size: 20, color: C.textSecondary),
                  const Spacer(),
                  if (highlight) Container(width: 7, height: 7, decoration: const BoxDecoration(color: C.white, shape: BoxShape.circle)),
                ]),
                const SizedBox(height: 10),
                Text(label, style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: T.amountStrong.copyWith(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      );
}

class RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final double size;
  const RoundButton({super.key, required this.icon, required this.onTap, required this.tooltip, this.size = 48});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          shape: const CircleBorder(side: BorderSide(color: C.borderStrong)),
          color: C.raised,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(width: size, height: size, child: Icon(icon, size: 20, color: C.text)),
          ),
        ),
      );
}

/// White primary pill or dark secondary pill.
class PillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final IconData? icon;
  final double height;
  const PillButton({super.key, required this.label, this.onTap, this.primary = true, this.icon, this.height = 52});

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.black : C.text;
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: primary ? whiteGradient : null,
          color: primary ? null : C.raised,
          borderRadius: BorderRadius.circular(R.pill),
          border: primary ? null : Border.all(color: const Color(0xFF333333)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(R.pill),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: T.family, fontSize: 16, fontWeight: FontWeight.w600, color: fg)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The warm-grey toggle from the reference design.
class MonoToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String semanticLabel;
  const MonoToggle({super.key, required this.value, required this.onChanged, required this.semanticLabel});

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        label: semanticLabel,
        button: true,
        child: GestureDetector(
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 58,
            height: 32,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: value ? const LinearGradient(colors: [C.warm, Color(0xFF4A4744)]) : null,
              color: value ? null : const Color(0xFF1E1E1E),
              border: Border.all(color: value ? Colors.transparent : C.borderStrong),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(shape: BoxShape.circle, color: value ? C.white : C.muted),
              ),
            ),
          ),
        ),
      );
}

class ToggleRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  const ToggleRow({super.key, required this.icon, required this.label, this.sub, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        decoration: BoxDecoration(
          color: C.field,
          borderRadius: BorderRadius.circular(R.tile),
          border: Border.all(color: const Color(0xFF262626)),
        ),
        child: Row(children: [
          Icon(icon, size: 20, color: C.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: T.body.copyWith(fontSize: 16, fontWeight: FontWeight.w500)),
              if (sub != null) Text(sub!, style: T.small),
            ]),
          ),
          MonoToggle(value: value, onChanged: onChanged, semanticLabel: label),
        ]),
      );
}

// ------------------------------------------------------------------ people
class Avatar extends StatelessWidget {
  final Person? person;
  final double size;
  final String? fallback;
  const Avatar({super.key, this.person, this.size = 36, this.fallback});

  @override
  Widget build(BuildContext context) {
    final p = person;
    final path = p?.photoPath;
    if (path != null && File(path).existsSync()) {
      return ClipOval(child: Image.file(File(path), width: size, height: size, fit: BoxFit.cover));
    }
    final label = p?.initials ?? fallback ?? '?';
    final light = p != null && (p.id ?? 0) % 2 == 0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: p == null
            ? null
            : light
                ? const RadialGradient(center: Alignment(0, -0.3), colors: [C.text, Color(0xFF9C9A96)])
                : const RadialGradient(center: Alignment(0, -0.3), colors: [Color(0xFF8A857E), C.warmDark]),
        color: p == null ? const Color(0xFF1A1A1A) : null,
        border: p == null ? Border.all(color: C.borderStrong) : null,
      ),
      child: p?.isHousehold == true
          ? Icon(Icons.home_outlined, size: size * 0.48, color: light ? Colors.black : C.text)
          : Text(label,
              style: TextStyle(
                fontFamily: T.family,
                fontSize: size * 0.38,
                fontWeight: FontWeight.w600,
                color: p == null ? C.textSecondary : (light ? Colors.black : C.text),
              )),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  const CategoryBadge(this.icon, {super.key, this.size = 36});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          shape: BoxShape.circle,
          border: Border.all(color: C.borderStrong),
        ),
        child: Icon(icon, size: size * 0.5, color: C.textSecondary),
      );
}

// ------------------------------------------------------------------ rows
/// One transaction line. [people] and [cats] resolve ids to names.
class TxnRow extends StatelessWidget {
  final Txn t;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  final VoidCallback? onTap;
  final bool showDate;
  final bool hideAmount;
  const TxnRow(
      {super.key, required this.t, required this.people, required this.cats, this.onTap, this.showDate = false, this.hideAmount = false});

  String get title {
    final cat = cats[t.categoryId];
    final person = people[t.personId];
    final forP = people[t.forPersonId];
    if (t.note != null && t.note!.trim().isNotEmpty) return t.note!.trim();
    switch (t.kind) {
      case TxnKind.lend:
        return 'Lent to ${person?.name ?? 'someone'}';
      case TxnKind.borrow:
        return 'Borrowed from ${person?.name ?? 'someone'}';
      case TxnKind.repayIn:
        return '${person?.name ?? 'Someone'} paid back';
      case TxnKind.repayOut:
        return 'Paid back ${person?.name ?? ''}'.trim();
    }
    if (forP != null && cat != null) return '${cat.name} for ${forP.name}';
    return t.counterparty ?? cat?.name ?? TxnKind.label(t.kind);
  }

  String get subtitle {
    final cat = cats[t.categoryId];
    final rec = people[t.recoverFromId];
    final parts = <String>[];
    if (rec != null) return 'Recover from ${rec.name}';
    if (cat != null && TxnKind.label(t.kind) != cat.name) parts.add(cat.name);
    if (cat == null) parts.add(TxnKind.label(t.kind));
    if (t.source == 'sms') parts.add('SMS');
    if (t.tags.isNotEmpty) parts.add(t.tags.map((x) => '#$x').join(' '));
    parts.add(showDate ? '${relativeDay(t.at)}, ${timeOfDay(t.at)}' : timeOfDay(t.at));
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final out = TxnKind.isOut(t.kind);
    final person = people[t.forPersonId] ?? (TxnKind.needsPerson(t.kind) ? people[t.personId] : null);
    final lead = person != null
        ? Avatar(person: person, size: 38)
        : CategoryBadge(t.categoryId != null ? iconFor(cats[t.categoryId]?.icon ?? 'other') : kindIcon(t.kind), size: 38);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          lead,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: t.recoverFromId != null ? T.small.copyWith(color: C.textSecondary) : T.small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 8),
          Text(hideAmount ? '₹ ••••' : inr(out ? -t.amount : t.amount, sign: !out),
              style: out ? T.amount : T.amountStrong),
        ]),
      ),
    );
  }
}

/// A list of rows separated by hairlines inside a rounded card.
class RowsCard extends StatelessWidget {
  final List<Widget> children;
  const RowsCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const Divider(height: 1, thickness: 1, color: C.divider));
      items.add(children[i]);
    }
    return Panel(
      radius: R.card,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(children: items),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: T.section)),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(action!, style: T.label.copyWith(color: C.textSecondary)),
              ),
            ),
        ]),
      );
}

class EmptyNote extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyNote(this.text, {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(children: [
          Icon(icon, color: C.muted, size: 28),
          const SizedBox(height: 10),
          Text(text, style: T.label, textAlign: TextAlign.center),
        ]),
      );
}

/// Screen header with a round back button, like the Mono mockups.
class ScreenHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final bool back;
  const ScreenHeader(this.title, {super.key, this.actions = const [], this.back = true});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          if (back) RoundButton(icon: Icons.arrow_back, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
          if (back) const SizedBox(width: 12),
          Expanded(child: Text(title, style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ...actions,
        ]),
      );
}

// ------------------------------------------------------------------ chart
/// Weekly bars: grey for past days, white for today, dashed pace line.
class WeekBars extends StatelessWidget {
  final List<int> values; // oldest first, last = today
  final int? pace; // per-day budget in paise
  final double height;
  const WeekBars({super.key, required this.values, this.pace, this.height = 104});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    var maxV = values.fold<int>(0, (a, b) => a > b ? a : b);
    if (pace != null && pace! > maxV) maxV = pace!;
    if (maxV == 0) maxV = 1;
    const labelH = 21.0;
    final barMax = height - labelH - 4;
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        return Stack(children: [
          if (pace != null && pace! > 0) ...[
            Positioned(
              left: 0,
              right: 0,
              bottom: labelH + barMax * pace! / maxV,
              child: const _Dashes(),
            ),
            Positioned(
              left: 0,
              top: 0,
              child: Text('- - - ${inr(pace!)}/day pace', style: T.small.copyWith(fontSize: 11)),
            ),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: inr(values[i]),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: values[i] == 0 ? 3 : (barMax * values[i] / maxV).clamp(3.0, barMax).toDouble(),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: i == values.length - 1 ? whiteGradient : warmGradient,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 15,
                        child: Text(
                          weekdaysShort[today.subtract(Duration(days: values.length - 1 - i)).weekday - 1],
                          style: T.small.copyWith(
                            color: i == values.length - 1 ? C.text : C.muted,
                            fontWeight: i == values.length - 1 ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ],
          ),
        ]);
      }),
    );
  }
}

class _Dashes extends StatelessWidget {
  const _Dashes();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = (c.maxWidth / 8).floor();
        return Row(
          children: List.generate(
              n, (_) => Container(width: 4, height: 1, margin: const EdgeInsets.only(right: 4), color: const Color(0xFF4A4744))),
        );
      });
}

/// Horizontal share bar used in insights.
class ShareBar extends StatelessWidget {
  final String label;
  final int value;
  final int max;
  final Widget? leading;
  final int? budget; // when set, the bar shows value against this budget
  final VoidCallback? onTap;
  const ShareBar({super.key, required this.label, required this.value, required this.max, this.leading, this.budget, this.onTap});

  @override
  Widget build(BuildContext context) {
    final b = budget;
    final over = b != null && value > b;
    final f = b != null
        ? (value / b).clamp(0.0, 1.0).toDouble()
        : (max == 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(b == null ? inr(value) : '${inr(value)} / ${inr(b)}', style: over ? T.amountStrong : T.amount),
            ]),
            if (over) Text('Over budget by ${inr(value - (b ?? 0))}', style: T.small.copyWith(color: C.text)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(children: [
                Container(height: 6, color: const Color(0xFF1A1A1A)),
                FractionallySizedBox(
                  widthFactor: f,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      gradient: over ? whiteGradient : const LinearGradient(colors: [C.warm, C.textSecondary]),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        if (onTap != null) ...[const SizedBox(width: 6), const Icon(Icons.chevron_right, color: C.muted, size: 20)],
      ]),
    ),
    );
  }
}

// ------------------------------------------------------------------ inputs
InputDecoration fieldDecoration(String label, {String? hint, Widget? suffix, String? prefix}) => InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      suffixIcon: suffix,
      labelStyle: T.label,
      floatingLabelStyle: T.label.copyWith(color: C.textSecondary),
      hintStyle: T.label,
      filled: true,
      fillColor: C.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(R.tile), borderSide: const BorderSide(color: Color(0xFF262626))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(R.tile), borderSide: const BorderSide(color: C.muted)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.tile)),
    );

/// A tappable field-like row (for pickers).
class PickerField extends StatelessWidget {
  final String label;
  final String value;
  final Widget? leading;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const PickerField({super.key, required this.label, required this.value, required this.onTap, this.leading, this.onClear});

  @override
  Widget build(BuildContext context) => Material(
        color: C.field,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.tile), side: const BorderSide(color: Color(0xFF262626))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: T.small),
                  const SizedBox(height: 2),
                  Text(value, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              if (onClear != null)
                IconButton(onPressed: onClear, icon: const Icon(Icons.close, size: 18, color: C.muted), tooltip: 'Clear')
              else
                const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.expand_more, color: C.muted)),
            ]),
          ),
        ),
      );
}

/// Single-select chips in the Mono style.
class ChoiceChips<T> extends StatelessWidget {
  final List<T> options;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;
  final IconData Function(T)? icon;
  const ChoiceChips({super.key, required this.options, required this.selected, required this.label, required this.onSelected, this.icon});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options)
            _Chip(
              text: label(o),
              icon: icon?.call(o),
              selected: o == selected,
              onTap: () => onSelected(o),
            ),
        ],
      );
}

class _Chip extends StatelessWidget {
  final String text;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.text, this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? C.white : C.tile,
        shape: StadiumBorder(side: BorderSide(color: selected ? C.white : C.borderStrong)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 16, color: selected ? Colors.black : C.textSecondary), const SizedBox(width: 6)],
              Text(text,
                  style: TextStyle(
                    fontFamily: T.family,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? Colors.black : C.text,
                  )),
            ]),
          ),
        ),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: C.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.card), side: const BorderSide(color: C.border)),
      title: Text(title, style: T.title),
      content: Text(body, style: T.body.copyWith(color: C.textSecondary)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel', style: TextStyle(color: C.textSecondary))),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes, style: const TextStyle(color: C.text, fontWeight: FontWeight.w600))),
      ],
    ),
  );
  return r ?? false;
}

// ------------------------------------------------------------------ list rows & quick inputs
/// A tappable settings-style row: icon, title, subtitle, trailing.
class ListItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;
  const ListItem({super.key, required this.icon, required this.title, required this.value, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Icon(icon, size: 20, color: C.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(value, style: T.small, maxLines: 3, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 8),
            trailing ?? (onTap != null ? const Icon(Icons.chevron_right, color: C.muted, size: 20) : const SizedBox()),
          ]),
        ),
      );
}

/// Bottom sheet asking for one amount. Returns paise, or null if cancelled.
/// With [allowOff], an empty field returns 0 ("off").
Future<int?> askAmount(BuildContext context, String title,
    {String? help, int? initial, String label = 'Amount', bool allowOff = false, String save = 'Save'}) async {
  final c = TextEditingController(
      text: initial == null || initial == 0 ? '' : (initial / 100).toStringAsFixed(initial % 100 == 0 ? 0 : 2));
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: T.title),
        if (help != null) ...[
          const SizedBox(height: 6),
          Text(help, style: T.label.copyWith(height: 1.4)),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: T.body,
          decoration: fieldDecoration(label, prefix: '₹ ', hint: allowOff ? 'Leave empty to turn off' : null),
          onSubmitted: (_) => Navigator.pop(sheet, true),
        ),
        const SizedBox(height: 14),
        PillButton(label: save, onTap: () => Navigator.pop(sheet, true)),
      ]),
    ),
  );
  if (ok != true) return null;
  final raw = c.text.trim();
  if (raw.isEmpty) return allowOff ? 0 : null;
  return parsePaise(raw);
}
