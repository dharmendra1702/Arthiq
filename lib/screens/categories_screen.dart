import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    Widget section(String title, bool income) {
      final list = s.categoriesFor(income);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 10),
            child: Text(title,
                style: TextStyle(
                    color: t.muted,
                    fontSize: 11,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700)),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorder: (o, n) => s.reorderCategories(income, o, n),
            proxyDecorator: (child, _, __) =>
                Material(color: Colors.transparent, child: child),
            children: [
          for (var i = 0; i < list.length; i++)
            Padding(
              key: ValueKey('cat-${list[i].id}'),
              padding: const EdgeInsets.only(bottom: 10),
              child: AuCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                onTap: () => showCategorySheet(context, edit: list[i]),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: list[i].colorValue.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(iconFor(list[i].icon),
                          color: list[i].colorValue, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(list[i].name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 15.5)),
                    ),
                    Icon(Icons.edit_rounded, size: 18, color: t.muted),
                  ],
                ),
              ),
            ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Categories'), style: AppText.display(24)),
        actions: [
          IconButton(
            onPressed: () => showCategorySheet(context),
            icon: Icon(Icons.add_rounded, color: t.gold),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [section('EXPENSE', false), section('INCOME', true)],
      ),
    );
  }
}

Future<void> showCategorySheet(BuildContext context, {Category? edit}) {
  final name = TextEditingController(text: edit?.name ?? '');
  var icon = edit?.icon ?? 'other';
  var color = edit?.color ?? Pal.swatches[0];
  var income = edit?.isIncome ?? false;
  return showAuSheet<void>(
    context,
    title: edit == null ? 'New category' : 'Edit category',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (edit == null) ...[
            Row(children: [
              AuChip(
                  label: 'Expense',
                  color: Pal.expense,
                  selected: !income,
                  onTap: () => setS(() => income = false)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Income',
                  color: Pal.income,
                  selected: income,
                  onTap: () => setS(() => income = true)),
            ]),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(hintText: tr('Category name')),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final k in kCategoryIconChoices)
              GestureDetector(
                onTap: () => setS(() => icon = k),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: icon == k
                        ? Color(color).withValues(alpha: 0.2)
                        : ctx.t.surface2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: icon == k ? Color(color) : Colors.transparent,
                        width: 1.6),
                  ),
                  child: Icon(iconFor(k),
                      size: 22, color: icon == k ? Color(color) : ctx.t.muted),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
          const SizedBox(height: 22),
          GoldButton(
            label: edit == null ? 'Add category' : 'Save changes',
            onTap: () async {
              final n = name.text.trim();
              if (n.isEmpty) {
                toast(ctx, 'Give it a name');
                return;
              }
              final nav = Navigator.of(ctx);
              await ctx.read<AppState>().saveCategory(Category(
                  id: edit?.id,
                  name: n,
                  icon: icon,
                  color: color,
                  isIncome: income));
              nav.pop();
            },
          ),
          if (edit != null) ...[
            const SizedBox(height: 10),
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  final nav = Navigator.of(ctx);
                  await ctx.read<AppState>().deleteCategory(edit.id!);
                  nav.pop();
                },
                style: TextButton.styleFrom(foregroundColor: Pal.expense),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Delete (transactions become uncategorised)'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
