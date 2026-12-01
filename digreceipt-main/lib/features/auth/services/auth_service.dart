import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authServiceProvider).authStateChanges,
);

/// Kullanıcıya gösterilebilecek, Türkçe açıklamalı giriş hatası.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({FirebaseAuth? auth, GoogleSignIn? googleSignIn})
    : _auth = Firebase.apps.isEmpty ? null : (auth ?? FirebaseAuth.instance),
      _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  /// google-services.json içinde `oauth_client` boşsa Android'de Google
  /// girişi "serverClientId must be provided" hatası verir. Firebase
  /// Console > Authentication > Google > "Web client ID" değeri şu şekilde
  /// verilebilir: flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=...
  static const _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// iOS için GoogleService-Info.plist yoksa CLIENT_ID buradan verilebilir.
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  final FirebaseAuth? _auth;
  final GoogleSignIn _googleSignIn;
  Future<void>? _initialization;

  bool get isConfigured => _auth != null;

  /// Google girişinin bu platformda çalışıp çalışmadığı.
  bool get isPlatformSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Stream<User?> get authStateChanges =>
      _auth == null
          ? Stream<User?>.error(
            StateError('Firebase yapılandırması yüklenemedi.'),
          )
          : _auth.authStateChanges();

  User? get currentUser => _auth?.currentUser;

  Future<void> initialize() {
    // Aynı anda gelen çağrılar tek bir başlatmayı paylaşır; hata olursa
    // bir sonraki denemede yeniden başlatılabilir.
    return _initialization ??= _googleSignIn
        .initialize(
          serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
          clientId: _iosClientId.isEmpty ? null : _iosClientId,
        )
        .catchError((Object error) {
          _initialization = null;
          throw error;
        });
  }

  /// Google ile giriş yapar. Kullanıcı pencereyi kapatırsa `null` döner.
  /// Diğer tüm hatalar [AuthFailure] olarak fırlatılır.
  Future<UserCredential?> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthFailure(
        'Firebase başlatılamadı. Firebase ayarlarını kontrol edip uygulamayı '
        'yeniden başlatın.',
      );
    }
    if (!isPlatformSupported) {
      throw const AuthFailure(
        'Google ile giriş yalnızca Android, iOS ve web sürümlerinde '
        'kullanılabilir.',
      );
    }

    try {
      if (kIsWeb) {
        return await auth.signInWithPopup(
          GoogleAuthProvider()
            ..setCustomParameters({'prompt': 'select_account'}),
        );
      }

      await initialize();
      if (!_googleSignIn.supportsAuthenticate()) {
        throw const AuthFailure(
          'Bu cihaz Google ile giriş akışını desteklemiyor.',
        );
      }

      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure(
          'Google kimlik bilgisi alınamadı. Firebase’deki Google OAuth '
          'yapılandırmasını kontrol edin.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      return await auth.signInWithCredential(credential);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      _log(error);
      throw AuthFailure(_googleMessage(error), code: error.code.name);
    } on FirebaseAuthException catch (error) {
      if (error.code == 'popup-closed-by-user' ||
          error.code == 'cancelled-popup-request' ||
          error.code == 'web-context-canceled') {
        return null;
      }
      _log(error);
      throw AuthFailure(_firebaseMessage(error), code: error.code);
    } on AuthFailure {
      rethrow;
    } catch (error) {
      _log(error);
      throw const AuthFailure('Giriş yapılamadı. Lütfen tekrar deneyin.');
    }
  }

  /// E-posta ve şifreyle giriş yapar.
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _runEmailAction(
      (auth) => auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      ),
    );
  }

  /// Yeni hesap oluşturur; ad verildiyse profile yazar.
  Future<UserCredential> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) {
    return _runEmailAction((auth) async {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final name = displayName?.trim() ?? '';
      if (name.isNotEmpty) {
        try {
          await credential.user?.updateDisplayName(name);
          await credential.user?.reload();
        } catch (error) {
          // Hesap oluştu; ad yazılamaması girişi engellemez.
          _log(error);
        }
      }
      return credential;
    });
  }

  /// Şifre sıfırlama bağlantısını e-postaya gönderir.
  Future<void> sendPasswordReset(String email) {
    return _runEmailAction(
      (auth) => auth.sendPasswordResetEmail(email: email.trim()),
    );
  }

  /// Hesap e-posta/şifre ile mi açılmış (şifre sıfırlama bunlar için anlamlı).
  bool get usesPassword =>
      currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  Future<T> _runEmailAction<T>(
    Future<T> Function(FirebaseAuth auth) action,
  ) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthFailure(
        'Firebase başlatılamadı. Firebase ayarlarını kontrol edip uygulamayı '
        'yeniden başlatın.',
      );
    }
    try {
      return await action(auth);
    } on FirebaseAuthException catch (error) {
      _log(error);
      throw AuthFailure(_emailMessage(error), code: error.code);
    } catch (error) {
      _log(error);
      throw const AuthFailure('İşlem tamamlanamadı. Lütfen tekrar deneyin.');
    }
  }

  String _emailMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-email':
        return 'E-posta adresi geçersiz.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'E-posta veya şifre hatalı.';
      case 'email-already-in-use':
        return 'Bu e-posta ile zaten bir hesap var. Giriş yapmayı deneyin.';
      case 'weak-password':
        return 'Şifre çok zayıf. En az 6 karakter kullanın.';
      case 'operation-not-allowed':
      case 'configuration-not-found':
        return 'E-posta ile giriş Firebase’de etkinleştirilmemiş. Firebase '
            'Console > Authentication > Sign-in method bölümünden '
            '"Email/Password" sağlayıcısını açın.';
      case 'missing-email':
        return 'Lütfen e-posta adresinizi girin.';
      default:
        return _firebaseMessage(error);
    }
  }

  Future<void> signOut() async {
    await _auth?.signOut();
    if (!kIsWeb && isPlatformSupported) {
      try {
        await initialize();
        await _googleSignIn.signOut();
      } catch (error) {
        // Firebase oturumu kapandı; Google tarafındaki hata önemsiz.
        _log(error);
      }
    }
  }

  void _log(Object error) {
    if (kDebugMode) debugPrint('Kimlik doğrulama hatası: $error');
  }

  String _googleMessage(GoogleSignInException error) {
    final description = error.description ?? '';
    if (error.code == GoogleSignInExceptionCode.clientConfigurationError ||
        description.contains('serverClientId')) {
      return 'Google girişi yapılandırılmamış. Firebase Console’da Google '
          'sağlayıcısını açın, Android uygulamasına SHA-1/SHA-256 ekleyin ve '
          'güncel google-services.json dosyasını indirin.';
    }
    switch (error.code) {
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Cihazdaki Google Play Hizmetleri giriş için hazır değil. '
            'Güncelleyip tekrar deneyin.';
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Google giriş penceresi açılamadı. Lütfen tekrar deneyin.';
      case GoogleSignInExceptionCode.userMismatch:
        return 'Farklı bir Google hesabı seçildi. Lütfen tekrar deneyin.';
      default:
        return 'Google ile giriş yapılamadı. İnternet bağlantınızı kontrol '
            'edip tekrar deneyin.';
    }
  }

  String _firebaseMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'configuration-not-found':
      case 'operation-not-allowed':
        return 'Google ile giriş Firebase’de etkinleştirilmemiş. Firebase '
            'Console > Authentication > Sign-in method bölümünden Google’ı '
            'açın.';
      case 'network-request-failed':
        return 'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar '
            'deneyin.';
      case 'user-disabled':
        return 'Bu hesap devre dışı bırakılmış.';
      case 'too-many-requests':
        return 'Çok fazla deneme yapıldı. Biraz bekleyip tekrar deneyin.';
      case 'invalid-credential':
        return 'Google kimlik bilgisi geçersiz veya süresi dolmuş. Tekrar '
            'deneyin.';
      case 'account-exists-with-different-credential':
        return 'Bu e-posta başka bir giriş yöntemiyle kayıtlı.';
      case 'popup-blocked':
        return 'Tarayıcı giriş penceresini engelledi. Açılır pencerelere izin '
            'verip tekrar deneyin.';
      case 'unauthorized-domain':
        return 'Bu alan adı Firebase’de yetkili değil. Authentication > '
            'Settings > Authorized domains listesine ekleyin.';
      default:
        return 'Giriş yapılamadı (${error.code}). Lütfen tekrar deneyin.';
    }
  }
}
