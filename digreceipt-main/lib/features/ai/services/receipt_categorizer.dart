import 'dart:async';

import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';

class CategorizationResult {
  final String receiptCategory;
  final List<String> itemCategories; // receipt.items ile aynı sırada

  CategorizationResult({
    required this.receiptCategory,
    required this.itemCategories,
  });
}

abstract class ReceiptCategorizer {
  Future<CategorizationResult> categorize(ReceiptModel receipt);
}

/// AI hatasını kullanıcıya gösterilebilecek kısa bir Türkçe açıklamaya çevirir.
String describeAiError(Object error) {
  final text = error.toString();
  final lower = text.toLowerCase();
  if (lower.contains('app-check') || lower.contains('appcheck')) {
    return 'AI doğrulaması (App Check) başarısız. Firebase Console > App Check '
        'bölümünde bu cihazın debug jetonunu ekleyin.';
  }
  if (error is TimeoutException || lower.contains('timeout')) {
    return 'AI zamanında yanıt vermedi. İnternet bağlantınızı kontrol edin.';
  }
  if (lower.contains('firebase yapılandırılmadı')) {
    return 'Firebase yapılandırılmadığı için AI kategorileme kapalı.';
  }
  if (lower.contains('service_disabled') ||
      lower.contains('has not been used') ||
      lower.contains('permission_denied') ||
      lower.contains('403')) {
    return 'Firebase AI Logic bu projede etkin değil. Firebase Console > AI '
        'Logic bölümünden Gemini Developer API’yi açın.';
  }
  if (lower.contains('network') || lower.contains('socket')) {
    return 'İnternet bağlantısı yok. Bağlanınca tekrar deneyin.';
  }
  return 'AI şu anda kullanılamıyor. Biraz sonra tekrar deneyin.';
}

// Firebase kurulmadıysa kullanılır: her çağrı hata verir, fiş "Kategorisiz" kalır
class UnavailableCategorizer implements ReceiptCategorizer {
  final String reason;

  UnavailableCategorizer(this.reason);

  @override
  Future<CategorizationResult> categorize(ReceiptModel receipt) =>
      Future.error(StateError(reason));
}
