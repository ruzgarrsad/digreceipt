import 'dart:math';
import 'models/receipt_model.dart';

// Yalnızca geliştirme modunda, NFC olmadan (ör. bilgisayarda) denemek için.
// Kasadan NFC ile gelen JSON ile aynı biçimdedir.
const _samples = <Map<String, dynamic>>[
  {
    'storeName': 'Migros',
    'items': [
      {'name': 'Süt 1L', 'price': 34.90},
      {'name': 'Ekmek', 'price': 15.00},
      {'name': 'Çamaşır Deterjanı', 'price': 189.50},
      {'name': 'Elma 1kg', 'price': 42.75},
    ],
  },
  {
    'storeName': 'Shell',
    'items': [
      {'name': 'Kurşunsuz Benzin 30L', 'price': 1365.00},
      {'name': 'Su 0.5L', 'price': 10.00},
    ],
  },
  {
    'storeName': 'Starbucks',
    'items': [
      {'name': 'Latte', 'price': 145.00},
      {'name': 'Cheesecake', 'price': 165.00},
    ],
  },
  {
    'storeName': 'Gratis',
    'items': [
      {'name': 'Şampuan', 'price': 129.90},
      {'name': 'Diş Macunu', 'price': 74.50},
    ],
  },
  {
    'storeName': 'LC Waikiki',
    'items': [
      {'name': 'Tişört', 'price': 299.99},
      {'name': 'Çorap 3lü', 'price': 89.99},
    ],
  },
];

final _random = Random();

ReceiptModel randomSampleReceipt() =>
    _build(_samples[_random.nextInt(_samples.length)], DateTime.now());

/// Demo hesabı ilk açıldığında listede görünen, farklı mağazalardan fişler.
/// Tarihleri son birkaç güne yayılır.
List<ReceiptModel> demoStarterReceipts() {
  final now = DateTime.now();
  return [
    for (var i = 0; i < 3; i++)
      _build(_samples[i], now.subtract(Duration(days: i, hours: i * 3))),
  ];
}

ReceiptModel _build(Map<String, dynamic> sample, DateTime date) {
  final items = sample['items'] as List;
  final total = items.fold<double>(0, (sum, i) => sum + (i['price'] as double));
  return ReceiptModel.fromNfcJson({
    ...sample,
    'id': 'DEMO${_random.nextInt(1000000000)}',
    'totalAmount': double.parse(total.toStringAsFixed(2)),
    'date': date.toIso8601String(),
  });
}
