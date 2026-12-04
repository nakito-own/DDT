class TaskAccessGrant {
  const TaskAccessGrant({
    required this.id,
    required this.name,
    required this.email,
    this.displayName,
    this.avatarVersion,
  });

  final int id;
  final String name;
  final String email;
  final String? displayName;
  final int? avatarVersion;

  String get label {
    final display = displayName?.trim();
    if (display != null && display.isNotEmpty) return display;
    return name;
  }

  factory TaskAccessGrant.fromJson(Map<String, dynamic> json) {
    final version = json['avatar_version'];
    return TaskAccessGrant(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['display_name'] as String?,
      avatarVersion: version is num ? version.toInt() : null,
    );
  }
}

class TaskAccessSettings {
  const TaskAccessSettings({
    required this.inviteToken,
    required this.grants,
  });

  final String inviteToken;
  final List<TaskAccessGrant> grants;

  factory TaskAccessSettings.fromJson(Map<String, dynamic> json) {
    return TaskAccessSettings(
      inviteToken: json['invite_token'] as String? ?? '',
      grants: [
        for (final item in json['grants'] as List<dynamic>? ?? const [])
          if (item is Map<String, dynamic>) TaskAccessGrant.fromJson(item),
      ],
    );
  }
}

/// Личная очередь, открытая владельцем для просмотра.
class SharedTaskQueue {
  const SharedTaskQueue({
    required this.ownerId,
    required this.name,
    required this.email,
    this.displayName,
    this.avatarVersion,
  });

  final int ownerId;
  final String name;
  final String email;
  final String? displayName;
  final int? avatarVersion;

  factory SharedTaskQueue.fromJson(Map<String, dynamic> json) {
    final version = json['avatar_version'];
    return SharedTaskQueue(
      ownerId: (json['owner_id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['display_name'] as String?,
      avatarVersion: version is num ? version.toInt() : null,
    );
  }
}
