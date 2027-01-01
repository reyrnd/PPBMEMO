require('dotenv').config();
const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');
const admin = require('firebase-admin');

// -----------------------------------------------------------------------------
// 1. Inisialisasi Firebase Admin SDK (dari ENV atau file serviceAccountKey.json)
// -----------------------------------------------------------------------------
function initFirebaseAdmin() {
  if (admin.apps.length > 0) return;

  let serviceAccount = null;

  if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
  } else {
    const localKeyPath = path.join(__dirname, 'serviceAccountKey.json');
    if (fs.existsSync(localKeyPath)) {
      serviceAccount = JSON.parse(fs.readFileSync(localKeyPath, 'utf8'));
    }
  }

  if (!serviceAccount) {
    console.warn(
      '[WARN] Firebase service account belum diatur! Set env FIREBASE_SERVICE_ACCOUNT_JSON atau taruh serviceAccountKey.json di folder notify-server/'
    );
    return;
  }

  admin.initializeApp({
    credential: admin.credential.cert(serviceAccount),
  });
  console.log('[OK] Firebase Admin SDK berhasil diinisialisasi.');
}

initFirebaseAdmin();

// -----------------------------------------------------------------------------
// 2. Setup Express App
// -----------------------------------------------------------------------------
const app = express();
app.use(cors());
app.use(express.json());

const API_KEY = process.env.NOTIFY_API_KEY || 'memospace-secret-key';

app.get(['/', '/api/health'], (_req, res) => {
  res.json({
    ok: true,
    service: 'memospace-notify-server',
    firebaseReady: admin.apps.length > 0,
    timestamp: new Date().toISOString(),
  });
});

/**
 * POST /api/notify
 * Headers: { "x-api-key": "<NOTIFY_API_KEY>" }
 * Body:
 * {
 *   "recipientUids": ["uid1", "uid2"], // opsional jika langsung kirim tokens
 *   "tokens": ["fcm_token_1"],         // opsional
 *   "title": "Memo baru di workspace",
 *   "body": "Naya menambahkan 'Sprint Review'",
 *   "data": { "workspaceId": "...", "memoId": "...", "type": "memo_created" }
 * }
 */
app.post('/api/notify', async (req, res) => {
  try {
    const providedKey = req.header('x-api-key');
    if (API_KEY && providedKey !== API_KEY) {
      return res.status(401).json({ ok: false, error: 'Unauthorized API key' });
    }

    if (admin.apps.length === 0) {
      return res.status(500).json({
        ok: false,
        error: 'Firebase Admin SDK belum dikonfigurasi di server.',
      });
    }

    const { recipientUids = [], tokens = [], title, body, data = {} } = req.body || {};
    if (!title || !body) {
      return res.status(400).json({
        ok: false,
        error: 'Field "title" dan "body" wajib diisi.',
      });
    }

    const db = admin.firestore();
    const tokenSet = new Set(Array.isArray(tokens) ? tokens.filter(Boolean) : []);
    const tokenOwnerMap = new Map();

    // Ambil fcmTokens dari Firestore users/{uid}
    if (Array.isArray(recipientUids) && recipientUids.length > 0) {
      const uniqueUids = [...new Set(recipientUids.filter(Boolean))];
      const userDocs = await Promise.all(
        uniqueUids.map((uid) => db.collection('users').doc(uid).get())
      );

      for (const doc of userDocs) {
        if (!doc.exists) continue;
        const userTokens = doc.data()?.fcmTokens;
        if (Array.isArray(userTokens)) {
          for (const t of userTokens) {
            if (typeof t === 'string' && t.trim()) {
              tokenSet.add(t);
              tokenOwnerMap.set(t, doc.id);
            }
          }
        }
      }
    }

    const targetTokens = [...tokenSet];
    if (targetTokens.length === 0) {
      return res.json({
        ok: true,
        sent: 0,
        message: 'Tidak ada device token FCM aktif untuk penerima.',
      });
    }

    // Pastikan semua value di `data` bertipe string (syarat FCM)
    const stringData = {};
    for (const [k, v] of Object.entries(data || {})) {
      stringData[k] = v == null ? '' : String(v);
    }

    const response = await admin.messaging().sendEachForMulticast({
      tokens: targetTokens,
      notification: { title, body },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          channelId: 'memospace_high_importance',
          sound: 'default',
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
          },
        },
      },
    });

    // Bersihkan token yang sudah tidak valid/expired dari Firestore
    const cleanupTasks = [];
    response.responses.forEach((r, idx) => {
      if (!r.success) {
        const code = r.error?.code || '';
        if (
          code === 'messaging/invalid-registration-token' ||
          code === 'messaging/registration-token-not-registered'
        ) {
          const badToken = targetTokens[idx];
          const ownerUid = tokenOwnerMap.get(badToken);
          if (ownerUid) {
            cleanupTasks.push(
              db
                .collection('users')
                .doc(ownerUid)
                .update({
                  fcmTokens: admin.firestore.FieldValue.arrayRemove(badToken),
                })
                .catch(() => {})
            );
          }
        }
      }
    });
    if (cleanupTasks.length > 0) {
      await Promise.all(cleanupTasks);
    }

    return res.json({
      ok: true,
      sent: response.successCount,
      failed: response.failureCount,
    });
  } catch (err) {
    console.error('Error sending FCM:', err);
    return res.status(500).json({ ok: false, error: err.message });
  }
});

// Jalankan server lokal / Render; jika di Vercel Serverless, export `app`
const PORT = process.env.PORT || 3000;
if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`MemoSpace Notify Server berjalan di http://localhost:${PORT}`);
  });
}

module.exports = app;
