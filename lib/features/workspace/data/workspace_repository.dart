import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:memospace/core/connectivity/connectivity_cubit.dart';
import 'package:memospace/features/workspace/models/workspace.dart';
import 'package:memospace/features/workspace/models/workspace_member.dart';
import 'package:rxdart/rxdart.dart';

class WorkspaceRepository {
  final _db = FirebaseFirestore.instance;

  Future<void> _writeOfflineSafe(Future<void> Function() operation) async {
    final isOnline = await ConnectivityCubit.checkOnlineNow();
    final future = operation();
    if (!isOnline) {
      unawaited(future.catchError((_) {}));
      return;
    }
    try {
      await future.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      unawaited(future.catchError((_) {}));
    }
  }

  /// Mengembalikan user yang sedang login secara async.
  Future<User> _getUser() async {
    User? u = FirebaseAuth.instance.currentUser;
    if (u != null) return u;

    u = await FirebaseAuth.instance
        .authStateChanges()
        .first
        .timeout(const Duration(seconds: 5), onTimeout: () => null);

    if (u == null) {
      throw Exception('Sesi login tidak ditemukan. Silakan masuk kembali.');
    }
    return u;
  }

  String _initials(String? name) {
    final p =
        (name ?? '?').trim().split(' ').where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.first[0] + (p.length > 1 ? p.last[0] : '')).toUpperCase();
  }

  Stream<List<Workspace>> watchWorkspaces() =>
      FirebaseAuth.instance.authStateChanges().switchMap((user) {
        if (user == null) return Stream.value(<Workspace>[]);
        return _db
            .collection('workspaces')
            .where('memberIds', arrayContains: user.uid)
            .snapshots()
            .map((s) => s.docs
                .where((d) => d.data()['title'] != null)
                .map((d) => Workspace.fromDoc(d, user.uid))
                .toList()
              ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));
      });

  Future<List<Workspace>> fetchWorkspacesOnce() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const [];
    final isOnline = await ConnectivityCubit.checkOnlineNow();
    final snap = await _db
        .collection('workspaces')
        .where('memberIds', arrayContains: user.uid)
        .get(GetOptions(
          source: isOnline ? Source.serverAndCache : Source.cache,
        ));
    final list = snap.docs
        .where((d) => d.data()['title'] != null)
        .map((d) => Workspace.fromDoc(d, user.uid))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> syncMemberNameForCurrentUser(String newName) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;

    try {
      await _db.collection('users').doc(user.uid).set(
        {'name': trimmed, 'displayName': trimmed},
        SetOptions(merge: true),
      );
    } catch (_) {}

    try {
      final snap = await _db
          .collection('workspaces')
          .where('memberIds', arrayContains: user.uid)
          .get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final membersMap =
            Map<String, dynamic>.from(data['members'] as Map? ?? {});
        final existingEntry =
            Map<String, dynamic>.from(membersMap[user.uid] as Map? ?? {});
        final role = existingEntry['role'] as String? ??
            (data['ownerId'] == user.uid ? 'owner' : 'member');
        await doc.reference.update({
          'members.${user.uid}': {'name': trimmed, 'role': role},
        });
      }
    } catch (_) {}
  }

  Future<void> create({
    required String title,
    required String description,
    required String category,
    bool pin = false,
  }) async {
    final u = await _getUser();
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code =
        List.generate(6, (_) => chars[Random().nextInt(chars.length)]).join();
    final ref = _db.collection('workspaces').doc();
    final batch = _db.batch();
    batch.set(ref, {
      'title': title,
      'description': description,
      'category': category,
      'ownerId': u.uid,
      'memberIds': [u.uid],
      'members': {
        u.uid: {'name': u.displayName ?? '', 'role': 'owner'}
      },
      'memberInitials': [_initials(u.displayName)],
      'pinnedBy': pin ? [u.uid] : [],
      'inviteCode': code,
      'memoCount': 0,
      'fileCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('invites').doc(code), {'workspaceId': ref.id});
    await _writeOfflineSafe(() => batch.commit());
    unawaited(_writeActivity(
      workspaceId: ref.id,
      type: 'workspace_created',
      targetTitle: title,
    ));
  }

  Future<void> joinByCode(String code) async {
    if (!await ConnectivityCubit.checkOnlineNow()) {
      throw Exception(
          'Kamu sedang offline. Sambungkan internet untuk bergabung ke ruang kerja.');
    }
    final u = await _getUser();
    final invite =
        await _db.collection('invites').doc(code.trim().toUpperCase()).get();
    if (!invite.exists) throw Exception('Kode undangan tidak ditemukan.');
    final workspaceId = invite['workspaceId'] as String;
    await _db.collection('workspaces').doc(workspaceId).update({
      'memberIds': FieldValue.arrayUnion([u.uid]),
      'members.${u.uid}': {'name': u.displayName ?? '', 'role': 'editor'},
      'memberInitials': FieldValue.arrayUnion([_initials(u.displayName)]),
    });
    try {
      await _writeActivity(
        workspaceId: workspaceId,
        type: 'member_joined',
        targetTitle: u.displayName ?? 'Anggota baru',
      );
    } catch (_) {}
  }

  Future<void> inviteByEmail(String workspaceId, String email) async {
    if (!await ConnectivityCubit.checkOnlineNow()) {
      throw Exception(
          'Kamu sedang offline. Sambungkan internet untuk mengundang anggota.');
    }
    final users = await _db
        .collection('users')
        .where('email', isEqualTo: email.trim())
        .limit(1)
        .get();
    if (users.docs.isEmpty) {
      throw Exception('Akun dengan email tersebut tidak ditemukan.');
    }

    final invitedUser = users.docs.first;
    final userData = invitedUser.data();
    final name = userData['name'] as String? ?? '';
    final workspaceRef = _db.collection('workspaces').doc(workspaceId);

    await _db.runTransaction((transaction) async {
      final workspace = await transaction.get(workspaceRef);
      if (!workspace.exists) {
        throw Exception('Workspace tidak ditemukan.');
      }

      final memberIds =
          List<String>.from(workspace.data()?['memberIds'] ?? const []);
      if (memberIds.contains(invitedUser.id)) {
        throw Exception('Akun tersebut sudah menjadi anggota workspace.');
      }
      if (memberIds.length >= 10) {
        throw Exception('Workspace sudah mencapai batas 10 anggota.');
      }

      transaction.update(workspaceRef, {
        'memberIds': FieldValue.arrayUnion([invitedUser.id]),
        'members.${invitedUser.id}': {'name': name, 'role': 'editor'},
        'memberInitials': FieldValue.arrayUnion([_initials(name)]),
      });
    });
  }

  Future<void> togglePin(String id, bool pin) async {
    final u = await _getUser();
    await _writeOfflineSafe(() => _db.collection('workspaces').doc(id).update({
          'pinnedBy': pin
              ? FieldValue.arrayUnion([u.uid])
              : FieldValue.arrayRemove([u.uid]),
        }));
  }

  Future<void> rename(String id, String title) =>
      _writeOfflineSafe(() => _db.collection('workspaces').doc(id).update({'title': title}));

  Future<void> leave(String id) async {
    final u = await _getUser();
    await _writeOfflineSafe(() => _db.collection('workspaces').doc(id).update({
          'memberIds': FieldValue.arrayRemove([u.uid]),
          'members.${u.uid}': FieldValue.delete(),
        }));
  }

  /// Mengubah peran anggota workspace (Owner -> Editor / Viewer).
  Future<void> updateMemberRole(
    String workspaceId,
    String memberUid,
    MemberRole newRole,
  ) async {
    if (newRole == MemberRole.owner) return;
    await _writeOfflineSafe(
      () => _db.collection('workspaces').doc(workspaceId).update({
        'members.$memberUid.role': newRole.firestoreValue,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  /// Mengeluarkan anggota dari workspace (khusus Owner).
  Future<void> removeMember(String workspaceId, String memberUid) async {
    await _writeOfflineSafe(
      () => _db.collection('workspaces').doc(workspaceId).update({
        'memberIds': FieldValue.arrayRemove([memberUid]),
        'members.$memberUid': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  Future<void> delete(String wsId) async {
    final ref = _db.collection('workspaces').doc(wsId);
    for (final memo in (await ref.collection('memos').get()).docs) {
      for (final c
          in (await memo.reference.collection('comments').get()).docs) {
        await c.reference.delete();
      }
      await memo.reference.delete();
    }
    for (final a in (await ref.collection('activities').get()).docs) {
      await a.reference.delete();
    }
    await ref.delete();
  }

  Future<void> _writeActivity({
    required String workspaceId,
    required String type,
    required String targetTitle,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await _writeOfflineSafe(() => _db
        .collection('workspaces')
        .doc(workspaceId)
        .collection('activities')
        .add({
      'type': type,
      'targetTitle': targetTitle,
      'actorId': user.uid,
      'actorName': user.displayName ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    }));
  }
}
