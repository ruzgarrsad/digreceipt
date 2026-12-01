import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../receipt/data/models/receipt_model.dart';
import '../../receipt/data/receipt_repository.dart';

class CloudReceiptService {
  CloudReceiptService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = Firebase.apps.isEmpty ? null : (auth ?? FirebaseAuth.instance),
      _firestore =
          Firebase.apps.isEmpty
              ? null
              : (firestore ?? FirebaseFirestore.instance);

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;

  CollectionReference<Map<String, dynamic>> _receipts(String uid) =>
      _firestore!.collection('users').doc(uid).collection('receipts');

  Future<void> save(ReceiptModel receipt) async {
    final user = _auth?.currentUser;
    if (user == null) return;
    await _receipts(user.uid).doc(receipt.localId).set(receipt.toJson());
  }

  Future<void> delete(String localId) async {
    final user = _auth?.currentUser;
    if (user == null) return;
    await _receipts(user.uid).doc(localId).delete();
  }

  Future<List<ReceiptModel>> download() async {
    final user = _auth?.currentUser;
    if (user == null) return [];

    final snapshot = await _receipts(user.uid).get();
    final receipts = <ReceiptModel>[];
    for (final document in snapshot.docs) {
      try {
        receipts.add(ReceiptModel.fromStorageJson(document.data()));
      } catch (e) {
        if (kDebugMode) debugPrint('Buluttan bozuk fiş atlandı: $e');
      }
    }
    return receipts;
  }

  Future<List<ReceiptModel>> sync(ReceiptRepository local) async {
    final user = _auth?.currentUser;
    if (user == null) return local.getAll();

    try {
      final localReceipts = local.getAll();
      final cloudReceipts = await download();
      final merged = <String, ReceiptModel>{};

      for (final receipt in localReceipts) {
        merged[receipt.localId] = receipt;
      }
      for (final receipt in cloudReceipts) {
        if (!merged.containsKey(receipt.localId)) {
          merged[receipt.localId] = receipt;
        }
      }

      for (final receipt in merged.values) {
        await local.save(receipt);
      }
      for (final receipt in localReceipts) {
        await save(receipt);
      }
      for (final receipt in cloudReceipts) {
        await save(receipt);
      }
      return merged.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    } catch (e) {
      if (kDebugMode) debugPrint('Bulut senkronizasyonu başarısız: $e');
      rethrow;
    }
  }
}
