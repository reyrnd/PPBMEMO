import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:memospace/features/workspace/data/workspace_repository.dart';
import 'package:memospace/features/workspace/models/workspace.dart';
import 'package:memospace/features/workspace/models/workspace_member.dart';

class WorkspaceCubit extends Cubit<List<Workspace>> {
  final WorkspaceRepository _repo;
  late final StreamSubscription _sub;

  WorkspaceCubit(this._repo) : super(const []) {
    _sub = _repo.watchWorkspaces().listen(emit);
  }

  Future<void> refresh() async {
    try {
      final latest = await _repo.fetchWorkspacesOnce();
      if (latest.isNotEmpty || state.isEmpty) {
        emit(latest);
      }
    } catch (_) {}
  }

  Future<void> syncMemberNameForCurrentUser(String newName) async {
    await _repo.syncMemberNameForCurrentUser(newName);
    await refresh();
  }

  void togglePin(String id) {
    final w = state.firstWhere((w) => w.id == id);
    _repo.togglePin(id, !w.hasPin);
  }

  Future<void> create(String title, String desc, String category, bool pin) =>
      _repo.create(
          title: title, description: desc, category: category, pin: pin);

  Future<void> join(String code) => _repo.joinByCode(code);

  Future<void> inviteByEmail(String workspaceId, String email) =>
      _repo.inviteByEmail(workspaceId, email);

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }

  Future<void> rename(String id, String title) => _repo.rename(id, title);
  Future<void> leave(String id) => _repo.leave(id);
  Future<void> deleteWorkspace(String id) => _repo.delete(id);

  Future<void> updateMemberRole(
    String workspaceId,
    String memberUid,
    MemberRole newRole,
  ) =>
      _repo.updateMemberRole(workspaceId, memberUid, newRole);

  Future<void> removeMember(String workspaceId, String memberUid) =>
      _repo.removeMember(workspaceId, memberUid);
}
