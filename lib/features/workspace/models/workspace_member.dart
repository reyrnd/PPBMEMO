enum MemberRole { owner, editor, viewer }

extension MemberRoleX on MemberRole {
  String get label {
    switch (this) {
      case MemberRole.owner:
        return 'Owner';
      case MemberRole.editor:
        return 'Editor';
      case MemberRole.viewer:
        return 'Viewer';
    }
  }

  String get description {
    switch (this) {
      case MemberRole.owner:
        return 'Akses penuh & kelola peran anggota';
      case MemberRole.editor:
        return 'Dapat membuat & mengedit memo/board';
      case MemberRole.viewer:
        return 'Hanya dapat melihat (read-only)';
    }
  }

  String get firestoreValue => name;

  static MemberRole fromString(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'owner':
        return MemberRole.owner;
      case 'viewer':
        return MemberRole.viewer;
      case 'editor':
      case 'member':
      default:
        return MemberRole.editor;
    }
  }
}

class WorkspaceMember {
  final String userId;
  final String name;
  final String initials;
  final MemberRole role;

  const WorkspaceMember({
    required this.userId,
    required this.name,
    required this.initials,
    required this.role,
  });

  WorkspaceMember copyWith({
    String? userId,
    String? name,
    String? initials,
    MemberRole? role,
  }) {
    return WorkspaceMember(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      role: role ?? this.role,
    );
  }
}
