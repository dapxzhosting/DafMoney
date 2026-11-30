import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/error/app_exception.dart';
import '../../transactions/data/transaction_repository.dart' show writeSafe;
import '../domain/wallet.dart';

class WalletRepository {
  WalletRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _user(uid).collection('wallets');

  Wallet _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return Wallet(
      id: d.id,
      name: (m['name'] as String?) ?? '',
      iconKey: (m['icon'] as String?) ?? 'payments',
      colorValue: (m['color'] as num?)?.toInt() ?? 0xFF14B8A6,
      initialBalance: (m['initialBalance'] as num?)?.toInt() ?? 0,
    );
  }

  DateTime _created(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final v = d.data()['createdAt'];
    return v is Timestamp ? v.toDate() : DateTime.now();
  }

  Stream<List<Wallet>> watch(String uid) {
    return _col(uid).snapshots().map((snap) {
      final docs = snap.docs.toList()
        ..sort((a, b) => _created(a).compareTo(_created(b)));
      return docs.map(_fromDoc).toList();
    });
  }

  Future<void> add(
    String uid, {
    required String name,
    required String iconKey,
    required int colorValue,
    required int initialBalance,
  }) {
    return writeSafe(
      () => _col(uid).add({
        'name': name,
        'icon': iconKey,
        'color': colorValue,
        'initialBalance': initialBalance,
        'createdAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  Future<void> adjustInitialBalance(String uid, String id, int delta) {
    return writeSafe(
      () => _col(uid).doc(id).update({
        'initialBalance': FieldValue.increment(delta),
      }),
    );
  }

  Future<void> update(
    String uid,
    String id, {
    required String name,
    required String iconKey,
    required int colorValue,
    required int initialBalance,
  }) {
    return writeSafe(
      () => _col(uid).doc(id).update({
        'name': name,
        'icon': iconKey,
        'color': colorValue,
        'initialBalance': initialBalance,
      }),
    );
  }

  Future<void> delete(String uid, String id) async {
    final transfers = _user(uid).collection('transfers');
    final asFrom = await transfers
        .where('fromWalletId', isEqualTo: id)
        .limit(1)
        .get();
    final asTo = await transfers
        .where('toWalletId', isEqualTo: id)
        .limit(1)
        .get();
    if (asFrom.docs.isNotEmpty || asTo.docs.isNotEmpty) {
      throw const AppException(
        'Dompet ini punya riwayat transfer. Hapus transfernya dulu di halaman Dompet.',
      );
    }
    final rec = await _user(uid)
        .collection('recurring')
        .where('walletId', isEqualTo: id)
        .get();
    if (rec.docs.isNotEmpty) {
      final batch = _db.batch();
      for (final d in rec.docs) {
        batch.update(d.reference, {'walletId': FieldValue.delete()});
      }
      await writeSafe(() => batch.commit());
    }
    final txCol = _user(uid).collection('transactions');
    // Dokumen yang sudah pernah diproses: kalau muncul lagi berarti commit
    // sebelumnya gagal (mis. ditolak rules), jadi hentikan, jangan berputar.
    final handled = <String>{};
    while (true) {
      final snap = await txCol
          .where('walletId', isEqualTo: id)
          .limit(400)
          .get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final d in snap.docs) {
        if (!handled.add(d.id)) {
          throw const AppException(
            'Gagal melepas transaksi dari dompet ini. Periksa koneksi lalu coba lagi.',
          );
        }
        batch.update(d.reference, {'walletId': FieldValue.delete()});
      }
      await writeSafe(() => batch.commit());
    }
    await writeSafe(() => _col(uid).doc(id).delete());
  }
}
