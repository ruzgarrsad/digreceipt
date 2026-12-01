// Gemini yalnızca bu listelerden seçim yapabilir; böylece filtreleme tutarlı kalır.
class ReceiptCategories {
  static const List<String> all = [
    'Market',
    'Restoran & Kafe',
    'Akaryakıt',
    'Giyim',
    'Elektronik',
    'Sağlık & Eczane',
    'Kozmetik & Kişisel Bakım',
    'Ev & Yaşam',
    'Ulaşım',
    'Eğlence',
    'Fatura & Hizmet',
    'Diğer',
  ];

  // AI'a ulaşılamadığında (anahtar yok, internet yok vb.) kullanılır
  static const String uncategorized = 'Kategorisiz';
}

class ItemCategories {
  static const List<String> all = [
    'Gıda',
    'İçecek',
    'Temizlik',
    'Kişisel Bakım',
    'Ev Eşyası',
    'Giyim',
    'Elektronik',
    'Yakıt',
    'Sağlık',
    'Hizmet',
    'Diğer',
  ];
}
