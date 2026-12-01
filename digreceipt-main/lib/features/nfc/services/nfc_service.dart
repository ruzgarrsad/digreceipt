import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_ios.dart';
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';
import 'package:digreceipt/features/receipt/data/models/receipt_model.dart';

enum NfcStartStatus { started, unavailable }

// UI'dan bağımsızdır (BuildContext almaz); sonuçları callback ile bildirir.
class NfcService {
  static bool _sessionActive = false;

  static Future<NfcStartStatus> startScan({
    required void Function(ReceiptModel) onReceipt,
    required void Function(String message) onError,
  }) async {
    NfcAvailability availability;
    try {
      availability = await NfcManager.instance.checkAvailability();
    } catch (_) {
      // Bilgisayar/tarayıcıda NFC eklentisi yoktur
      availability = NfcAvailability.unsupported;
    }
    if (availability != NfcAvailability.enabled) {
      return NfcStartStatus.unavailable;
    }
    await stopScan();

    _sessionActive = true;
    await NfcManager.instance.startSession(
      // iso18092 (FeliCa) bilinçli olarak yok: iOS'ta ek tanımlama ister ve
      // tanımlanmazsa uygulama çöker. Kasa NFC'leri ISO 14443 kullanır.
      pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
      alertMessageIos: 'Telefonu kasaya yaklaştırın',
      onDiscovered: (NfcTag tag) async {
        try {
          final ndef = Ndef.from(tag);
          final message = ndef?.cachedMessage;
          if (message == null) {
            throw const FormatException('Geçerli bir NDEF verisi bulunamadı.');
          }

          final receipt = parseReceiptFromPayloads(
            message.records.map((r) => r.payload),
          );

          _sessionActive = false;
          await NfcManager.instance.stopSession(alertMessageIos: 'Fiş alındı');
          onReceipt(receipt);
        } catch (e) {
          _sessionActive = false;
          final text = e is FormatException ? e.message : 'Fiş okunamadı.';
          if (kDebugMode) debugPrint('NFC okuma hatası: $e');
          await NfcManager.instance.stopSession(errorMessageIos: text);
          onError(text);
        }
      },
      // iOS: kullanıcı iptal etti, süre doldu vb.
      onSessionErrorIos: (NfcReaderSessionErrorIos error) {
        _sessionActive = false;
        switch (error.code) {
          case NfcReaderErrorCodeIos.readerSessionInvalidationErrorUserCanceled:
            onError('Okuma iptal edildi.');
          case NfcReaderErrorCodeIos
              .readerSessionInvalidationErrorSessionTimeout:
            onError('Süre doldu, lütfen tekrar deneyin.');
          default:
            onError('NFC hatası: ${error.message}');
        }
      },
    );
    return NfcStartStatus.started;
  }

  static Future<void> stopScan() async {
    if (!_sessionActive) return;
    _sessionActive = false;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {
      // Oturum zaten kapanmışsa sorun değil
    }
  }
}

// NDEF kayıtları içinden fiş JSON'unu bulur. Text kaydında JSON'dan önce
// durum baytı + dil kodu (ör. "\x02en") bulunur; bu yüzden ilk '{' aranır.
@visibleForTesting
ReceiptModel parseReceiptFromPayloads(Iterable<List<int>> payloads) {
  for (final payload in payloads) {
    if (payload.isEmpty || payload.length > 64 * 1024) continue;

    final text = utf8.decode(payload, allowMalformed: true);
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start == -1 || end < start) continue;

    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is Map) {
        return ReceiptModel.fromNfcJson(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      continue;
    }
  }
  throw const FormatException(
    'Okunan veride geçerli bir fiş formatı (JSON) bulunamadı.',
  );
}
