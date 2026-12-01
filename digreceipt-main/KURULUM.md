# DigReceipt — Kurulum Rehberi

Bu rehber, uygulamayı ilk kez çalıştırmak ve Gemini AI kategorizasyonunu
açmak için gereken adımları anlatır. Flutter bilmenize gerek yok; komutları
sırayla kopyalayıp çalıştırmanız yeterli.

> **Firebase kurulmadan da uygulama çalışır:** NFC ile fiş okuma, telefona
> kaydetme ve PDF sorunsuz çalışır. Sadece fişler "Kategorisiz" görünür.

---

## Nasıl çalışıyor? (Güvenlik özeti)

| Konu | Çözüm |
|---|---|
| Gemini API anahtarı | Uygulamanın içinde **hiç anahtar yok.** Gemini'ye Firebase AI Logic üzerinden bağlanılır; anahtar Google'ın sunucularında kalır. |
| Başkalarının API'yi kötüye kullanması | **Firebase App Check**: her istek, isteğin mağazadan indirilmiş gerçek DigReceipt uygulamasından geldiğini kanıtlar (Android: Play Integrity, iOS: App Attest). Her istek tek kullanımlık jetonla gider. |
| Telefondaki fişler | **AES-256 ile şifreli** kaydedilir. Şifreleme anahtarı Android Keystore / iOS Keychain'de durur. |
| Yedekleme ile veri sızması | Fişler telefonda AES-256 ile şifreli tutulur. Google hesabıyla bağlandıktan sonra kullanıcıya özel Firestore alanında da senkronize edilir. |
| Kötü niyetli NFC verisi | Bozuk/aşırı büyük veri reddedilir. AI yalnızca sabit kategori listesinden seçim yapabilir. |

---

## 1. Bilgisayar hazırlığı (bir kez)

1. **Flutter** bu bilgisayarda kurulu: `C:\Users\RA\flutter`. PATH'e eklemek
   için PowerShell'de çalıştırın, sonra terminali kapatıp açın:
   ```powershell
   [Environment]::SetEnvironmentVariable("Path", $env:Path + ";C:\Users\RA\flutter\bin", "User")
   ```
2. **Android Studio** kurun (https://developer.android.com/studio). Android
   SDK'yı o kurar. Kurulumdan sonra:
   ```bash
   flutter doctor --android-licenses
   ```
3. **Windows Geliştirici Modu**'nu açın (Flutter eklentileri için gerekli):
   Ayarlar → Sistem → Geliştiriciler için → Geliştirici Modu: Açık.
4. Kontrol:
   ```bash
   flutter doctor
   ```

> iOS için derleme yalnızca **Mac + Xcode** ile yapılabilir. iOS'ta NFC
> okumak ayrıca ücretli Apple Developer hesabı gerektirir.

## Google hesabı ve bulut senkronizasyonu

Uygulamada **Firebase Authentication**, **Google Sign-In** ve **Cloud
Firestore** hazırdır. Etkinleştirmek için:

1. Firebase Console → **Authentication** → **Get started** → **Sign-in method**
   → **Google** sağlayıcısını açın.
2. Firebase Console → **Firestore Database** → veritabanı oluşturun.
   Güvenlik kuralları için projedeki `firestore.rules` dosyasını dağıtın:
   ```bash
   firebase deploy --only firestore:rules
   ```
3. Android için Firebase Console → Project settings → **Your apps** →
   Android uygulaması → **SHA-1** ve **SHA-256** sertifika parmak izlerini
   ekleyin. Debug parmak izini öğrenmek için:
   ```bash
   cd android
   gradlew signingReport
   ```
   SHA parmak izlerini ekledikten ve Google sağlayıcısını etkinleştirdikten
   sonra Firebase Console'dan güncel `google-services.json` dosyasını indirip
   `android/app/google-services.json` dosyasının üzerine yazın. Mevcut dosyada
   `oauth_client` listesi boşsa Google OAuth yapılandırması eksiktir.
   Ardından Flutter yapılandırmasını güncelleyin:
   ```bash
   flutterfire configure --platforms=android,ios
   ```
4. iOS için Apple Bundle ID'nin Firebase uygulamasıyla aynı olduğundan emin
   olun ve `GoogleService-Info.plist` dosyasını Xcode'a ekleyin.

Oturum açılmamışsa uygulama doğrudan **Google ile giriş** ekranını gösterir.
Başarılı girişten sonra bulut fişleri yalnızca oturum açmış kullanıcının
`users/{uid}/receipts` alanına kaydedilir.

## 2. Firebase projesi oluşturma

1. https://console.firebase.google.com adresine Google hesabınızla girin.
2. **Proje ekle** → isim: `digreceipt` → oluşturun.
3. Sol menüden **AI Logic** (Yapay Zekâ Mantığı) → **Başlayın** →
   **Gemini Developer API**'yi seçin. Ücretsiz katmanla başlar, kredi kartı
   gerekmez.

## 3. Uygulamayı Firebase'e bağlama

Proje klasöründe (`digreceipt-main`) sırayla:

```bash
npm install -g firebase-tools
```
(Node.js yoksa: https://firebase.google.com/docs/cli#windows-standalone-binary)

```bash
firebase login
```

```bash
dart pub global activate flutterfire_cli
```

```bash
flutterfire configure --platforms=android,ios
```

Sorulduğunda 2. adımda oluşturduğunuz projeyi seçin. Bu komut
`lib/firebase_options.dart` dosyasını gerçek ayarlarla değiştirir.

> Uygulama kimliği `com.digreceipt.app` olarak ayarlandı (`com.example`
> ile Play Store'a yüklenemiyordu). Değiştirmek isterseniz bu adımdan
> **önce** değiştirin.

## 4. App Check'i açma

Firebase konsolu → **App Check** → **Apps**:

- **Android** → **Play Integrity** → SHA-256 parmak izini girin. Parmak
  izini almak için:
  ```bash
  cd android && gradlew signingReport
  ```
  (Play Store'a yükledikten sonra Play Console → Uygulama bütünlüğü
  sayfasındaki "Uygulama imzalama anahtarı" SHA-256'sını da ekleyin.)
- **iOS** → **App Attest** → Apple Team ID'nizi girin.

Sonra App Check → **APIs** → **Firebase AI Logic** → **Enforce**
(Zorunlu kıl). Bundan sonra App Check jetonu olmayan hiçbir istek kabul
edilmez.

## 5. Geliştirirken çalıştırma (debug jetonu)

Debug modda App Check, Play Integrity yerine "debug" sağlayıcıyı kullanır.

**Kolay yol:** Firebase konsolu → App Check → uygulamanın ⋮ menüsü →
**Manage debug tokens** → **Add debug token** → **Generate** ile bir jeton
oluşturun ve uygulamayı onunla çalıştırın:
```bash
flutter run --dart-define=APP_CHECK_DEBUG_TOKEN=JETONUNUZ
```

**Alternatif:**

1. Telefonu USB ile bağlayın (Android'de USB hata ayıklama açık olmalı) ve:
   ```bash
   flutter run
   ```
2. İlk açılışta konsol çıktısında **debug token / debug secret** geçen
   bir satır ve bir UUID görünür (Android'de logcat'te). Bu kodu kopyalayın.
3. Firebase konsolu → App Check → uygulamanın yanındaki ⋮ →
   **Manage debug tokens** → kodu ekleyin.
4. Uygulamayı yeniden başlatın; yeni okunan fişler artık kategorize edilir.
   Daha önce "Kategorisiz" kalanlar için üst bardaki ✨ butonuna basın.

> Debug jetonları gizlidir; kimseyle paylaşmayın, Git'e eklemeyin.

## 6. Testler

```bash
flutter test
```

## 7. Yayına çıkmadan önce yapılacaklar

- [ ] **Release imzalama anahtarı** oluşturun (şu an debug anahtarıyla
      imzalanıyor): https://docs.flutter.dev/deployment/android#sign-the-app
- [ ] Release anahtarının ve Play imzalama anahtarının SHA-256'sını App
      Check'e ekleyin (adım 4).
- [ ] App Check'in **Enforce** durumda olduğundan emin olun.
- [ ] Google Cloud konsolunda **bütçe uyarısı** kurun ve Firebase AI
      Logic'te kullanıcı başına istek limitini kontrol edin.
- [ ] **Gizlilik politikası**: fişteki mağaza adı, ürün adları ve fiyatlar
      kategorize edilmek üzere Google'a (Gemini) gönderilir. Bunu
      gizlilik politikanızda ve mağaza "Veri güvenliği" formunda belirtin.

## Sık karşılaşılan durumlar

| Belirti | Sebep / Çözüm |
|---|---|
| Tüm fişler "Kategorisiz" | Firebase kurulmadı (adım 2–3) veya debug jetonu eklenmedi (adım 5) veya internet yok. Sorunu çözüp ✨ butonuna basın. |
| "NFC desteklenmiyor veya kapalı" | Telefon ayarlarından NFC'yi açın. |
| "Bu fiş zaten kayıtlı" | Aynı fiş numarası ve mağazaya sahip fiş daha önce okunmuş. |
| Fiş silme | Fişi sola kaydırın, onaylayın. |

## Kod nerede?

| Dosya | Görevi |
|---|---|
| `lib/features/ai/services/gemini_service.dart` | Gemini çağrısı (model: `gemini-3.5-flash-lite`) |
| `lib/core/constants/categories.dart` | Kategori listeleri — buradan değiştirilebilir |
| `lib/features/receipt/data/receipt_repository.dart` | Şifreli telefon kaydı |
| `lib/features/nfc/services/nfc_service.dart` | NFC okuma |
| `lib/main.dart` | Firebase + App Check başlatma |
