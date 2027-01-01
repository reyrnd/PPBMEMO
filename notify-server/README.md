# MemoSpace Mini Notify Server (Gratis tanpa Blaze Plan)

Server mini Node.js + Express + `firebase-admin` untuk mengirim **FCM Push Notification** ke HP anggota tim meskipun aplikasi ditutup.

## 1. Ambil Firebase Service Account Key (Gratis)
1. Buka **Firebase Console** → pilih project MemoSpace → ikon gear **Project Settings** → tab **Service accounts**.
2. Klik **Generate new private key** → unduh file JSON-nya.
3. Simpan sebagai `notify-server/serviceAccountKey.json` (untuk tes lokal), **JANGAN di-commit ke Git**!

## 2. Tes Lokal
```bash
cd notify-server
npm install
npm start
```
Server berjalan di `http://localhost:3000/api/health`.

## 3. Deploy Gratis ke Vercel atau Render
- **Vercel**:
  1. Import repo/folder `notify-server` di Vercel.
  2. Tambahkan Environment Variables:
     - `FIREBASE_SERVICE_ACCOUNT_JSON` = isi seluruh file JSON service account (1 baris).
     - `NOTIFY_API_KEY` = `memospace-secret-key` (atau ganti sesuai keinginan).
  3. Deploy → kamu dapat URL gratis seperti `https://memospace-notify.vercel.app`.
- **Render**:
  1. Buat **Web Service** baru, Root Directory = `notify-server`, Build Command = `npm install`, Start Command = `npm start`.
  2. Set Environment Variables yang sama (`FIREBASE_SERVICE_ACCOUNT_JSON` dan `NOTIFY_API_KEY`).

## 4. Hubungkan ke Flutter
Di `lib/services/notification_service.dart`, isi `defaultValue` pada `serverBaseUrl` dengan URL hasil deploy kamu, atau jalankan:
```bash
flutter run --dart-define=NOTIFY_SERVER_URL=https://memospace-notify.vercel.app
```
