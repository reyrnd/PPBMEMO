import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/connectivity/connectivity_cubit.dart';

class AuthService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<void> register(String name, String email, String password) async {
    if (!await ConnectivityCubit.checkOnlineNow()) {
      throw FirebaseAuthException(
        code: 'network-request-failed',
        message: 'Tidak ada koneksi internet.',
      );
    }
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await cred.user!.updateDisplayName(name.trim());
    await cred.user!.reload();
    await _db.collection('users').doc(cred.user!.uid).set({
      'name': name.trim(),
      'displayName': name.trim(),
      'email': email.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> login(String email, String password) async {
    if (!await ConnectivityCubit.checkOnlineNow()) {
      throw FirebaseAuthException(
        code: 'network-request-failed',
        message: 'Tidak ada koneksi internet.',
      );
    }
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> sendPasswordReset(String email) async {
    if (!await ConnectivityCubit.checkOnlineNow()) {
      throw FirebaseAuthException(
        code: 'network-request-failed',
        message: 'Tidak ada koneksi internet.',
      );
    }
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> logout() => _auth.signOut();

  String errorMessage(FirebaseAuthException e) => friendlyError(e);

  /// Mengubah semua error FirebaseAuth / jaringan menjadi pesan Bahasa Indonesia yang ramah.
  static String friendlyError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
        case 'INVALID_LOGIN_CREDENTIALS':
          return 'Email atau kata sandi salah, atau akun belum terdaftar.';
        case 'email-already-in-use':
          return 'Email ini sudah terdaftar. Silakan masuk atau gunakan email lain.';
        case 'invalid-email':
          return 'Format alamat email tidak valid.';
        case 'weak-password':
          return 'Kata sandi terlalu lemah. Gunakan minimal 8 karakter dengan huruf besar dan angka.';
        case 'user-disabled':
          return 'Akun ini telah dinonaktifkan. Silakan hubungi administrator.';
        case 'too-many-requests':
          return 'Terlalu banyak percobaan gagal. Tunggu beberapa menit lalu coba lagi.';
        case 'network-request-failed':
          return 'Tidak ada koneksi internet. Periksa jaringan kamu lalu coba lagi.';
        case 'requires-recent-login':
          return 'Demi keamanan, silakan keluar lalu masuk kembali sebelum melakukan perubahan ini.';
        case 'operation-not-allowed':
          return 'Metode masuk ini belum diaktifkan pada konfigurasi server.';
        case 'expired-action-code':
        case 'invalid-action-code':
          return 'Tautan pemulihan sudah kedaluwarsa atau tidak valid. Silakan minta tautan baru.';
        case 'missing-email':
          return 'Silakan masukkan alamat email terlebih dahulu.';
        default:
          return 'Terjadi kesalahan autentikasi (${error.code}). Silakan coba lagi.';
      }
    }

    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.toLowerCase().contains('network') ||
        raw.toLowerCase().contains('socketexception')) {
      return 'Tidak ada koneksi internet. Periksa jaringan kamu lalu coba lagi.';
    }
    return raw.isEmpty ? 'Terjadi kesalahan. Silakan coba lagi.' : raw;
  }
}
