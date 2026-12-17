import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/amount_formatter.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/form_bits.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../categories/domain/category.dart';

class SplitPart {
  const SplitPart(this.categoryId, this.amount);

  final String categoryId;
  final int amount;
}

Future<List<SplitPart>?> showSplitSheet(
  BuildContext context, {
  required int total,
  required List<Category> options,
  String? firstCategoryId,
}) {
  return showModalBottomSheet<List<SplitPart>>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (_) => _SplitSheet(
      total: total,
      options: options,
      firstCategoryId: firstCategoryId,
    ),
  );
}

class _Row {
  _Row(this.categoryId, int? amount)
    : controller = TextEditingController(
        text: amount == null ? '' : ThousandsFormatter.format('$amount'),
      );

  String categoryId;
  final TextEditingController controller;
}

class _SplitSheet extends StatefulWidget {
  const _SplitSheet({
    required this.total,
    required this.options,
    required this.firstCategoryId,
  });

  final int total;
  final List<Category> options;
  final String? firstCategoryId;

  @override
  State<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<_SplitSheet> {
  static const _maxRows = 6;

  late final List<_Row> _rows;

  @override
  void initState() {
    super.initState();
    final first = widget.options.any((c) => c.id == widget.firstCategoryId)
        ? widget.firstCategoryId!
        : widget.options.first.id;
    final second = widget.options.firstWhere((c) => c.id != first).id;
    _rows = [_Row(first, widget.total), _Row(second, null)];
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.controller.dispose();
    }
    super.dispose();
  }

  int _value(_Row r) => parseAmount(r.controller.text) ?? 0;

  int get _remaining => widget.total - _rows.fold(0, (s, r) => s + _value(r));

  bool get _valid => _remaining == 0 && _rows.every((r) => _value(r) > 0);

  void _fillRemaining(_Row r) {
    final next = _value(r) + _remaining;
    if (next <= 0) return;
    HapticFeedback.selectionClick();
    setState(() => r.controller.text = ThousandsFormatter.format('$next'));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final remaining = _remaining;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pecah ${Fmt.rupiah(widget.total)}',
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Bagi satu belanja ke beberapa kategori. Tiap bagian tercatat sebagai transaksi sendiri.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < _rows.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: DropdownButtonFormField<String>(
                        key: ObjectKey(_rows[i]),
                        isExpanded: true,
                        initialValue: _rows[i].categoryId,
                        decoration: const InputDecoration(labelText: 'Kategori'),
                        items: [
                          for (final c in widget.options)
                            DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(
                          () => _rows[i].categoryId = v ?? _rows[i].categoryId,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: AmountField(
                        controller: _rows[i].controller,
                        label: 'Jumlah',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (_rows.length > 2)
                      IconButton(
                        onPressed: () => setState(() {
                          _rows.removeAt(i).controller.dispose();
                        }),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
                if (remaining > 0)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _fillRemaining(_rows[i]),
                      child: Text('Isi sisa ${Fmt.rupiah(remaining)}'),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              if (_rows.length < _maxRows)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _rows.add(_Row(widget.options.first.id, null));
                    }),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Tambah bagian'),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                remaining == 0
                    ? 'Pas, tidak ada sisa.'
                    : remaining > 0
                    ? 'Masih sisa ${Fmt.rupiah(remaining)}'
                    : 'Kelebihan ${Fmt.rupiah(-remaining)}',
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: remaining == 0 ? cs.primary : cs.error,
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Simpan pecahan',
                onPressed: _valid
                    ? () => Navigator.pop(context, [
                        for (final r in _rows) SplitPart(r.categoryId, _value(r)),
                      ])
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
