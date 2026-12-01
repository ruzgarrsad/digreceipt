import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:digreceipt/core/constants/categories.dart';
import 'package:digreceipt/features/ai/services/gemini_service.dart';
import 'package:digreceipt/features/nfc/services/nfc_service.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';

void main() {
  group('ReceiptModel.fromNfcJson', () {
    test('düzgün veriyi okur', () {
      final r = ReceiptModel.fromNfcJson({
        'id': 'ABC123456789',
        'storeName': 'Migros',
        'totalAmount': 42.5,
        'date': '2026-10-01T12:30:00',
        'items': [
          {'name': 'Süt', 'price': 30},
          {'name': 'Ekmek', 'price': 12.5},
        ],
      });
      expect(r.storeName, 'Migros');
      expect(r.totalAmount, 42.5);
      expect(r.date, DateTime(2026, 10, 1, 12, 30));
      expect(r.items.map((i) => i.price), [30.0, 12.5]);
      expect(r.displayNumber, 'ABC12345');
      expect(r.localId, isNotEmpty);
    });

    test('bozuk veride çökmez', () {
      final r = ReceiptModel.fromNfcJson({
        'id': 'A1', // 8 karakterden kısa: eskiden PDF'te çöküyordu
        'totalAmount': '12,50', // metin + virgül
        'date': 'dün', // geçersiz tarih
        'items': ['bozuk', 5, {'name': 'Çay', 'price': 'abc'}],
        'category': 'Hileli', // NFC'den kategori kabul edilmez
      });
      expect(r.storeName, 'Bilinmeyen Mağaza');
      expect(r.totalAmount, 12.5);
      expect(r.items.length, 1);
      expect(r.items.first.price, 0);
      expect(r.category, isNull);
      expect(r.displayNumber, 'A1');
    });

    test('fiş numarası yoksa yerel kimlik gösterilir', () {
      final r = ReceiptModel.fromNfcJson({});
      expect(r.displayNumber, isNotEmpty);
      expect(r.displayNumber.length, lessThanOrEqualTo(8));
    });

    test('kayıt JSON gidiş-dönüşünde kategoriler korunur', () {
      final r = ReceiptModel.fromNfcJson({
        'id': 'X',
        'storeName': 'A101',
        'totalAmount': 10,
        'items': [
          {'name': 'Su', 'price': 10},
        ],
      }).copyWith(
        category: 'Market',
        items: [ReceiptItem(name: 'Su', price: 10, category: 'İçecek')],
      );
      final back = ReceiptModel.fromStorageJson(
        jsonDecode(jsonEncode(r.toJson())),
      );
      expect(back.localId, r.localId);
      expect(back.category, 'Market');
      expect(back.items.single.category, 'İçecek');
      expect(back.date, r.date);
    });

    test('aynı fiş tanınır, numarasız fişler eşleşmez', () {
      final a = ReceiptModel.fromNfcJson({'id': '1', 'storeName': 'X'});
      final b = ReceiptModel.fromNfcJson({'id': '1', 'storeName': 'X'});
      final c = ReceiptModel.fromNfcJson({'storeName': 'X'});
      final d = ReceiptModel.fromNfcJson({'storeName': 'X'});
      expect(a.isSameReceiptAs(b), isTrue);
      expect(c.isSameReceiptAs(d), isFalse);
    });
  });

  group('parseReceiptFromPayloads (NFC)', () {
    test('Text kaydındaki dil önekini atlar', () {
      final payload = [0x02, ...utf8.encode('en{"storeName":"Şok","totalAmount":5}')];
      final r = parseReceiptFromPayloads([payload]);
      expect(r.storeName, 'Şok');
    });

    test('ilk kayıt fiş değilse sonrakine bakar', () {
      final r = parseReceiptFromPayloads([
        utf8.encode('https://ornek.com'),
        utf8.encode('{"storeName":"BİM"}'),
      ]);
      expect(r.storeName, 'BİM');
    });

    test('JSON yoksa anlaşılır hata verir', () {
      expect(
        () => parseReceiptFromPayloads([utf8.encode('{bozuk')]),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => parseReceiptFromPayloads([]),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('parseCategorizationJson (AI yanıtı)', () {
    test('geçerli yanıtı okur', () {
      final r = parseCategorizationJson(
        jsonEncode({
          'receiptCategory': 'Market',
          'items': [
            {'index': 1, 'category': 'İçecek'},
            {'index': 0, 'category': 'Gıda'},
          ],
        }),
        2,
      );
      expect(r.receiptCategory, 'Market');
      expect(r.itemCategories, ['Gıda', 'İçecek']);
    });

    test('uydurma kategori ve geçersiz index "Diğer" olur', () {
      final r = parseCategorizationJson(
        jsonEncode({
          'receiptCategory': 'Kumarhane',
          'items': [
            {'index': 5, 'category': 'Gıda'},
            {'index': 0, 'category': 'Silah'},
            {'index': '1', 'category': 'Gıda'},
          ],
        }),
        2,
      );
      expect(r.receiptCategory, 'Diğer');
      expect(r.itemCategories, ['Diğer', 'Diğer']);
    });

    test('kategori listeleri tutarlı', () {
      expect(ReceiptCategories.all, contains('Diğer'));
      expect(ItemCategories.all, contains('Diğer'));
      expect(ReceiptCategories.all, isNot(contains(ReceiptCategories.uncategorized)));
    });
  });
}
