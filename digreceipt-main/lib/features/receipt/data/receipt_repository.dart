import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'models/receipt_model.dart';

abstract class ReceiptRepository {
  List<ReceiptModel> getAll();
  Future<void> save(ReceiptModel receipt);
  Future<void> delete(String localId);
}

// Fişler telefonda AES-256 ile şifrelenmiş bir Hive kutusunda tutulur.
// Şifreleme anahtarı Android Keystore / iOS Keychain'de saklanır,
// yani dosya kopyalansa bile anahtar olmadan okunamaz.
class EncryptedReceiptRepository implements ReceiptRepository {
  static const _boxName = 'receipts';
  static const _keyName = 'receipts_encryption_key';

  final Box<String> _box;

  EncryptedReceiptRepository._(this._box);

  static Future<EncryptedReceiptRepository> open() async {
    await Hive.initFlutter();
    final cipher = HiveAesCipher(await _loadOrCreateKey());

    Box<String> box;
    try {
      box = await Hive.openBox<String>(_boxName, encryptionCipher: cipher);
    } catch (e) {
      // Anahtar kaybolduysa (ör. uygulama verisi kısmen silindi) eski kutu
      // açılamaz; kilitlenip kalmak yerine temiz bir kutuyla devam ederiz.
      if (kDebugMode) debugPrint('Fiş kutusu açılamadı, sıfırlanıyor: $e');
      await Hive.deleteBoxFromDisk(_boxName);
      box = await Hive.openBox<String>(_boxName, encryptionCipher: cipher);
    }
    return EncryptedReceiptRepository._(box);
  }

  static Future<List<int>> _loadOrCreateKey() async {
    const storage = FlutterSecureStorage();
    try {
      final existing = await storage.read(key: _keyName);
      if (existing != null) return base64Decode(existing);
    } catch (e) {
      // Keystore bazen (ör. cihaz kilidi değişince) anahtarı okuyamaz
      if (kDebugMode) debugPrint('Şifreleme anahtarı okunamadı: $e');
      await storage.delete(key: _keyName);
    }

    final key = Hive.generateSecureKey();
    await storage.write(key: _keyName, value: base64Encode(key));
    return key;
  }

  @override
  List<ReceiptModel> getAll() {
    final receipts = <ReceiptModel>[];
    for (final raw in _box.values) {
      try {
        receipts.add(ReceiptModel.fromStorageJson(jsonDecode(raw)));
      } catch (e) {
        if (kDebugMode) debugPrint('Bozuk fiş kaydı atlandı: $e');
      }
    }
    receipts.sort((a, b) => b.date.compareTo(a.date));
    return receipts;
  }

  @override
  Future<void> save(ReceiptModel receipt) =>
      _box.put(receipt.localId, jsonEncode(receipt.toJson()));

  @override
  Future<void> delete(String localId) => _box.delete(localId);
}

// Şifreli depolama açılamazsa (çok nadir) uygulama çökmesin diye yedek;
// testlerde de kullanılır. Veriler uygulama kapanınca kaybolur.
class InMemoryReceiptRepository implements ReceiptRepository {
  final Map<String, ReceiptModel> _data = {};

  @override
  List<ReceiptModel> getAll() =>
      _data.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  @override
  Future<void> save(ReceiptModel receipt) async =>
      _data[receipt.localId] = receipt;

  @override
  Future<void> delete(String localId) async => _data.remove(localId);
}
