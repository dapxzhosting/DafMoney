import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/models/entry_type.dart';
import '../../../../core/providers/reminder_provider.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/services/sound_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/amount_formatter.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/snackbar.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../budgets/presentation/budget_alerts.dart';
import '../../../categories/presentation/category_style.dart';
import '../../../categories/presentation/providers/category_providers.dart';
import '../../../wallets/domain/wallet.dart';
import '../../../wallets/presentation/providers/wallet_providers.dart';
import '../../../wallets/presentation/wallet_style.dart';
import '../../data/receipt_repository.dart';
import '../../domain/category_suggester.dart';
import '../../domain/money_transaction.dart';
import '../providers/history_provider.dart';
import '../providers/transaction_providers.dart';
import '../widgets/category_suggestion_strip.dart';
import '../transaction_undo.dart';
import '../../../../core/widgets/motion.dart';
import '../../../allocation/allocation_offer.dart';
import '../../../templates/tx_template.dart';
import '../../domain/tags.dart';
import '../providers/tag_provider.dart';
import '../widgets/split_sheet.dart';
import '../widgets/amount_keypad.dart';

class TransactionFormPage extends ConsumerStatefulWidget {
  const TransactionFormPage({super.key, this.initial, this.initialType});

  final MoneyTransaction? initial;

  final EntryType? initialType;

  @override
  ConsumerState<TransactionFormPage> createState() =>
      _TransactionFormPageState();
}

class _TransactionFormPageState extends ConsumerState<TransactionFormPage> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late EntryType _type;
  late DateTime _date;
  String? _categoryId;
  String? _categoryError;
  bool _categoryTouched = false;
  bool _autoPicked = false;
  List<CategoryHint> _hints = const [];
  bool _saving = false;
  String? _amountError;

  String? _walletId;
  bool _walletTouched = false;

  final _picker = ImagePicker();
  Uint8List? _newReceipt;
  bool _removeReceipt = false;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _type = i?.type ?? widget.initialType ?? EntryType.expense;
    _date = i?.date ?? dateOnly(DateTime.now());
    if (i != null) {
      _amount.text = ThousandsFormatter.format(i.amount.toString());
      _note.text = i.note;
      _categoryId = i.categoryId;
      _walletId = i.walletId;
    }
    _note.addListener(_onNoteChanged);
  }

  void _onNoteChanged() {
    final history = ref.read(recentHistoryProvider);
    final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
    final valid = {
      for (final c in cats)
        if (c.type == _type) c.id,
    };

    final hints = [
      for (final h in suggestCategories(
        note: _note.text,
        history: history,
        type: _type,
      ))
        if (valid.contains(h.categoryId)) h,
    ];

    var changed = false;
    if (!_editing && !_categoryTouched) {
      final top = hints.isEmpty ? null : hints.first;
      if (top != null && top.confidence >= 0.6 && top.score >= 0.9) {
        if (_categoryId != top.categoryId) {
          _categoryId = top.categoryId;
          _categoryError = null;
          _autoPicked = true;
          changed = true;
          HapticFeedback.selectionClick();
        }
      } else if (_autoPicked) {
        _categoryId = null;
        _autoPicked = false;
        changed = true;
      }
    }

    if (!mounted) return;
    if (changed || hints.length != _hints.length || _hintsDiffer(hints)) {
      setState(() => _hints = hints);
    }
  }

  bool _hintsDiffer(List<CategoryHint> next) {
    for (var i = 0; i < next.length; i++) {
      if (next[i].categoryId != _hints[i].categoryId) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _note.removeListener(_onNoteChanged);
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _currentWalletId(List<Wallet> wallets) {
    if (_walletTouched || _editing) return _walletId;
    return wallets.isEmpty ? null : wallets.first.id;
  }

  Future<void> _chooseReceiptSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Ambil foto'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    await _pickReceipt(source);
  }

  Future<void> _pickReceipt(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 65,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > ReceiptRepository.maxBytes) {
        context.showSnack(
          'Foto terlalu besar. Coba ambil ulang dengan resolusi lebih kecil.',
          error: true,
        );
        return;
      }
      setState(() {
        _newReceipt = bytes;
        _removeReceipt = false;
      });
    } catch (_) {
      if (!mounted) return;
      context.showSnack(
        'Tidak bisa mengambil foto. Periksa izin kamera atau galeri.',
        error: true,
      );
    }
  }

  void _removeCurrentReceipt() {
    setState(() {
      _newReceipt = null;
      _removeReceipt = true;
    });
  }

  void _viewReceipt(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    if (_categoryId == null) {
      setState(() => _categoryError = 'Pilih kategori');
      return;
    }
    if (!valid) return;
    final amount = parseAmount(_amount.text) ?? 0;
    if (amount <= 0) {
      setState(() => _amountError = 'Masukkan jumlah lebih dari 0');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    final actions = ref.read(transactionActionsProvider);
    final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
    final wallets = ref.read(walletsProvider).valueOrNull ?? const <Wallet>[];
    final walletId = _currentWalletId(wallets);
    HapticFeedback.mediumImpact();
    final note = _note.text.trim();

    final alertBefore = _type == EntryType.expense
        ? BudgetAlerts.capture(ref, categoryId: _categoryId!, date: _date)
        : null;

    final hadReceipt = _editing && widget.initial!.hasReceipt;
    final keepReceipt = hadReceipt && !_removeReceipt && _newReceipt == null;

    final err = _editing
        ? await actions.update(
            widget.initial!.id,
            type: _type,
            amount: amount,
            categoryId: _categoryId!,
            note: note,
            date: _date,
            walletId: walletId,
            newReceipt: _newReceipt,
            keepReceipt: keepReceipt,
            hadReceipt: hadReceipt,
          )
        : await actions.add(
            type: _type,
            amount: amount,
            categoryId: _categoryId!,
            note: note,
            date: _date,
            walletId: walletId,
            receipt: _newReceipt,
          );

    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      context.showSnack(err, error: true);
      return;
    }
    if (!_editing) SoundService.playDong();
    if (alertBefore != null) {
      final i = widget.initial;
      final sameSlot =
          _editing &&
          i != null &&
          i.type == EntryType.expense &&
          i.categoryId == _categoryId &&
          i.date.year == _date.year &&
          i.date.month == _date.month;
      BudgetAlerts.notifyIfCrossed(
        alertBefore,
        sameSlot ? amount - i.amount : amount,
      );
    }
    if (!_editing && isSameDay(_date, DateTime.now())) {
      ref.read(reminderProvider.notifier).onTransactionLogged();
    }
    if (!_editing && _type == EntryType.income) {
      final category = cats.where((c) => c.id == _categoryId).firstOrNull;
      await offerSalaryAllocation(
        context,
        ref,
        amount: amount,
        walletId: walletId,
        categoryName: category?.name ?? '',
        date: _date,
      );
      if (!mounted) return;
    }
    context.pop();
  }

  void _typeAmount(String digits) {
    final raw = _amount.text.replaceAll('.', '');
    final next = ThousandsFormatter.format('$raw$digits');
    if (next.replaceAll('.', '').length > 11) return;
    setState(() {
      _amount.text = next;
      _amountError = null;
    });
  }

  void _backspaceAmount() {
    final raw = _amount.text.replaceAll('.', '');
    if (raw.isEmpty) return;
    setState(() {
      _amount.text = ThousandsFormatter.format(raw.substring(0, raw.length - 1));
    });
  }

  void _addAmount(int value) {
    final next = (parseAmount(_amount.text) ?? 0) + value;
    setState(() {
      _amount.text = ThousandsFormatter.format('$next');
      _amountError = null;
    });
  }

  void _addTag(String tag) {
    final text = _note.text;
    final next = '${text.trimRight()}${text.trim().isEmpty ? '' : ' '}#$tag';
    if (next.length > 200) return;
    HapticFeedback.selectionClick();
    _note.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  Future<void> _saveTemplate() async {
    final amount = parseAmount(_amount.text) ?? 0;
    if (amount <= 0 || _categoryId == null) {
      context.showSnack('Isi nominal dan kategori dulu.', error: true);
      return;
    }
    final wallets = ref.read(walletsProvider).valueOrNull ?? const <Wallet>[];
    final cats = ref.read(categoriesProvider).valueOrNull ?? const [];
    final category = cats.where((c) => c.id == _categoryId).firstOrNull;
    final name = TextEditingController(
      text: _note.text.trim().isEmpty
          ? (category?.name ?? '')
          : _note.text.trim().split(' ').take(3).join(' '),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simpan sebagai template'),
        content: TextField(
          controller: name,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(labelText: 'Nama template'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    final label = name.text.trim();
    name.dispose();
    if (ok != true || label.isEmpty || !mounted) return;
    await ref
        .read(templatesProvider.notifier)
        .add(
          TxTemplate(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: label,
            type: _type,
            amount: amount,
            categoryId: _categoryId!,
            note: _note.text.trim(),
            walletId: _currentWalletId(wallets),
          ),
        );
    if (mounted) context.showSnack('Template disimpan di beranda.');
  }

  Future<void> _split() async {
    final amount = parseAmount(_amount.text) ?? 0;
    final cats = (ref.read(categoriesProvider).valueOrNull ?? const [])
        .where((c) => c.type == _type)
        .toList();
    if (amount <= 0) {
      context.showSnack('Isi nominal total dulu.', error: true);
      return;
    }
    if (cats.length < 2) {
      context.showSnack('Perlu minimal dua kategori.', error: true);
      return;
    }
    final parts = await showSplitSheet(
      context,
      total: amount,
      options: cats,
      firstCategoryId: _categoryId,
    );
    if (parts == null || !mounted) return;
    setState(() => _saving = true);
    final wallets = ref.read(walletsProvider).valueOrNull ?? const <Wallet>[];
    final walletId = _currentWalletId(wallets);
    final actions = ref.read(transactionActionsProvider);
    final note = _note.text.trim();
    HapticFeedback.mediumImpact();
    String? err;
    for (var i = 0; i < parts.length; i++) {
      err ??= await actions.add(
        type: _type,
        amount: parts[i].amount,
        categoryId: parts[i].categoryId,
        note: note,
        date: _date,
        walletId: walletId,
        receipt: i == 0 ? _newReceipt : null,
      );
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      context.showSnack(err, error: true);
      return;
    }
    SoundService.playDong();
    if (isSameDay(_date, DateTime.now())) {
      ref.read(reminderProvider.notifier).onTransactionLogged();
    }
    context.pop();
  }

  Future<void> _delete() async {
    final ok = await deleteWithUndo(context, ref, widget.initial!);
    if (ok && mounted) context.pop();
  }

  Widget _buildReceipt(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final hasExisting =
        _editing && widget.initial!.hasReceipt && !_removeReceipt;
    AsyncValue<Uint8List?>? existing;
    if (_newReceipt == null && hasExisting) {
      existing = ref.watch(receiptProvider(widget.initial!.id));
    }
    final Uint8List? bytes = _newReceipt ?? existing?.valueOrNull;

    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            InkWell(
              onTap: () => _viewReceipt(bytes),
              child: Image.memory(
                bytes,
                width: double.infinity,
                height: 200,
                fit: BoxFit.cover,
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Row(
                children: [
                  _ReceiptAction(
                    icon: Icons.swap_horiz_rounded,
                    tooltip: 'Ganti foto',
                    onTap: _chooseReceiptSource,
                  ),
                  const SizedBox(width: 8),
                  _ReceiptAction(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Hapus foto',
                    onTap: _removeCurrentReceipt,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (existing != null && existing.isLoading) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: const CircularProgressIndicator(),
      );
    }

    final failed = existing != null && existing.hasError;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _chooseReceiptSource,
      child: Container(
        height: 96,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_rounded, color: cs.primary),
            const SizedBox(height: 6),
            Text(
              failed
                  ? 'Foto gagal dimuat. Ketuk untuk ganti.'
                  : 'Tambah foto struk',
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fin = context.finance;
    final accent = _type == EntryType.income ? fin.income : fin.expense;
    ref.watch(recentHistoryProvider);
    final allTags = ref.watch(tagSuggestionsProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final options = cats.where((c) => c.type == _type).toList();
    final wallets = ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[];
    final selectedWallet = _currentWalletId(wallets);

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Ubah transaksi' : 'Tambah transaksi'),
        actions: [
          if (_editing)
            IconButton(
              onPressed: _delete,
              icon: Icon(Icons.delete_outline_rounded, color: cs.error),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.of(context).viewInsets.bottom == 0) ...[
                AmountKeypad(
                  onDigits: _typeAmount,
                  onBackspace: _backspaceAmount,
                  onClear: () => setState(() => _amount.clear()),
                ),
                const SizedBox(height: 8),
              ],
              PrimaryButton(
                label: _editing ? 'Simpan perubahan' : 'Simpan transaksi',
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<EntryType>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: EntryType.expense,
                    icon: Icon(Icons.arrow_upward_rounded),
                    label: Text('Pengeluaran'),
                  ),
                  ButtonSegment(
                    value: EntryType.income,
                    icon: Icon(Icons.arrow_downward_rounded),
                    label: Text('Pemasukan'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() {
                  _type = s.first;
                  final stillValid = cats.any(
                    (c) => c.id == _categoryId && c.type == _type,
                  );
                  if (!stillValid) _categoryId = null;
                  _categoryTouched = false;
                  _autoPicked = false;
                  _hints = const [];
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _onNoteChanged();
                  });
                }),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Rp ${_amount.text.isEmpty ? '0' : _amount.text}',
                  style: tt.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _amount.text.isEmpty
                        ? cs.onSurfaceVariant.withValues(alpha: 0.5)
                        : accent,
                  ),
                ),
              ),
            ),
            if (_amountError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: Text(
                    _amountError!,
                    style: tt.bodySmall?.copyWith(color: cs.error),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final v in const [10000, 20000, 50000, 100000])
                  ActionChip(
                    label: Text('+${Fmt.rupiahCompact(v)}'),
                    onPressed: () => _addAmount(v),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Kategori',
              style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in options)
                  ChoiceChip(
                    avatar: Icon(c.icon, size: 18, color: c.color),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() {
                      _categoryId = c.id;
                      _categoryError = null;
                      _categoryTouched = true;
                      _autoPicked = false;
                    }),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Kelola'),
                  onPressed: () => context.push(AppRoutes.categories),
                ),
              ],
            ),
            if (options.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Belum ada kategori ${_type.label.toLowerCase()}. Tambahkan lewat "Kelola".',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            if (_categoryError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _categoryError!,
                  style: tt.bodySmall?.copyWith(color: cs.error),
                ),
              ),
            const SizedBox(height: 24),
            Text(
              'Dompet',
              style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in wallets)
                  ChoiceChip(
                    avatar: Icon(w.icon, size: 18, color: w.color),
                    label: Text(w.name),
                    selected: selectedWallet == w.id,
                    onSelected: (sel) => setState(() {
                      _walletTouched = true;
                      _walletId = sel ? w.id : null;
                    }),
                  ),
                ActionChip(
                  avatar: Icon(
                    wallets.isEmpty ? Icons.add_rounded : Icons.tune_rounded,
                    size: 18,
                  ),
                  label: SwapText(wallets.isEmpty ? 'Tambah dompet' : 'Kelola'),
                  onPressed: () => context.push(AppRoutes.walletManager),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Tanggal',
              style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.event_rounded),
                ),
                child: Text(Fmt.dateLong(_date), style: tt.bodyLarge),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Catatan (opsional)',
              style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _note,
              maxLength: 200,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Mis. makan siang bersama tim',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            CategorySuggestionStrip(
              hints: _hints,
              options: options,
              selectedId: _categoryId,
              autoPicked: _autoPicked,
              onPick: (c) {
                HapticFeedback.selectionClick();
                setState(() {
                  _categoryId = c.id;
                  _categoryError = null;
                  _categoryTouched = true;
                  _autoPicked = false;
                });
              },
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _note,
              builder: (context, value, _) {
                final used = extractTags(value.text);
                final tags = [
                  for (final t in allTags)
                    if (!used.contains(t)) t,
                ];
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tags.isEmpty
                            ? 'Ketik #tag di catatan, mis. #kantor atau #liburan.'
                            : 'Tag, ketuk untuk menambah',
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final t in tags.take(8))
                              ActionChip(
                                label: Text('#$t'),
                                onPressed: () => _addTag(t),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            Text(
              'Foto struk (opsional)',
              style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            _buildReceipt(context),
            if (!_editing)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _split,
                      icon: const Icon(Icons.call_split_rounded),
                      label: const Text('Pecah ke beberapa kategori'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveTemplate,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Simpan sebagai template'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptAction extends StatelessWidget {
  const _ReceiptAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}
