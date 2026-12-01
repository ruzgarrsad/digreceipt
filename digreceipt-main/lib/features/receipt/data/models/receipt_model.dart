import 'dart:math';

class ReceiptModel {
  // Uygulamanın kendi ürettiği benzersiz kimlik (kayıt/silme/güncelleme için)
  final String localId;
  // Kasanın gönderdiği fiş numarası; boş gelebilir
  final String id;
  final String storeName;
  final double totalAmount;
  final DateTime date;
  final List<ReceiptItem> items;
  // null = AI henüz kategorize etmedi
  final String? category;

  ReceiptModel({
    required this.localId,
    required this.id,
    required this.storeName,
    required this.totalAmount,
    required this.date,
    required this.items,
    this.category,
  });

  // NFC'den gelen veri güvenilmezdir: hiçbir alan hatalı olsa bile çökmemeli.
  // Kategori alanı bilinçli olarak okunmaz; kategoriyi yalnızca AI belirler.
  factory ReceiptModel.fromNfcJson(Map<String, dynamic> json) {
    return ReceiptModel(
      localId: generateLocalId(),
      id: _asString(json['id'], maxLength: 64),
      storeName:
          _asString(json['storeName'], maxLength: 100).isEmpty
              ? 'Bilinmeyen Mağaza'
              : _asString(json['storeName'], maxLength: 100),
      totalAmount: _asDouble(json['totalAmount']),
      date: _asDate(json['date']),
      items: _asItems(json['items'], (m) => ReceiptItem.fromNfcJson(m)),
    );
  }

  // Telefonda kayıtlı (bizim yazdığımız) veriden okuma
  factory ReceiptModel.fromStorageJson(Map<String, dynamic> json) {
    return ReceiptModel(
      localId:
          _asString(json['localId']).isEmpty
              ? generateLocalId()
              : _asString(json['localId']),
      id: _asString(json['id']),
      storeName: _asString(json['storeName']),
      totalAmount: _asDouble(json['totalAmount']),
      date: _asDate(json['date']),
      items: _asItems(json['items'], (m) => ReceiptItem.fromStorageJson(m)),
      category: json['category'] is String ? json['category'] : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'id': id,
    'storeName': storeName,
    'totalAmount': totalAmount,
    'date': date.toIso8601String(),
    'items': items.map((i) => i.toJson()).toList(),
    if (category != null) 'category': category,
  };

  // PDF ve ekranda gösterilecek kısa fiş numarası
  String get displayNumber {
    final source = id.isNotEmpty ? id : localId;
    return source.length > 8 ? source.substring(0, 8) : source;
  }

  // Aynı fişin iki kez okutulup okutulmadığını anlamak için
  bool isSameReceiptAs(ReceiptModel other) {
    if (id.isEmpty || other.id.isEmpty) return false;
    return id == other.id && storeName == other.storeName;
  }

  ReceiptModel copyWith({String? category, List<ReceiptItem>? items}) {
    return ReceiptModel(
      localId: localId,
      id: id,
      storeName: storeName,
      totalAmount: totalAmount,
      date: date,
      items: items ?? this.items,
      category: category ?? this.category,
    );
  }
}

class ReceiptItem {
  final String name;
  final double price;
  final String? category;

  ReceiptItem({required this.name, required this.price, this.category});

  factory ReceiptItem.fromNfcJson(Map<String, dynamic> json) {
    return ReceiptItem(
      name: _asString(json['name'], maxLength: 100),
      price: _asDouble(json['price']),
    );
  }

  factory ReceiptItem.fromStorageJson(Map<String, dynamic> json) {
    return ReceiptItem(
      name: _asString(json['name']),
      price: _asDouble(json['price']),
      category: json['category'] is String ? json['category'] : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'price': price,
    if (category != null) 'category': category,
  };

  ReceiptItem copyWith({String? category}) {
    return ReceiptItem(
      name: name,
      price: price,
      category: category ?? this.category,
    );
  }
}

final _random = Random.secure();

String generateLocalId() {
  final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand =
      List.generate(8, (_) => _random.nextInt(36).toRadixString(36)).join();
  return '$time$rand';
}

String _asString(dynamic value, {int? maxLength}) {
  if (value == null) return '';
  final s = value.toString().trim();
  if (maxLength != null && s.length > maxLength) {
    return s.substring(0, maxLength);
  }
  return s;
}

// 12.5, "12.5", "12,50" hepsini kabul eder; okunamazsa 0
double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    return double.tryParse(value.trim().replaceAll(',', '.')) ?? 0.0;
  }
  return 0.0;
}

DateTime _asDate(dynamic value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed;
  }
  return DateTime.now();
}

// Bir fişte en fazla 500 ürün kabul edilir (bozuk/kötü niyetli veriye karşı)
List<ReceiptItem> _asItems(
  dynamic value,
  ReceiptItem Function(Map<String, dynamic>) parse,
) {
  if (value is! List) return [];
  return value
      .whereType<Map>()
      .take(500)
      .map((m) => parse(Map<String, dynamic>.from(m)))
      .toList();
}
