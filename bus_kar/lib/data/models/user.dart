class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
    this.favorites,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        avatarUrl: json['avatar_url'] as String?,
        favorites: (json['favorites'] as List<dynamic>? ?? [])
            .map((item) => item.toString())
            .toList(growable: false),
      );

  final int id;
  final String name;
  final String email;
  final String? avatarUrl;
  final List<String>? favorites;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'avatar_url': avatarUrl,
        'favorites': favorites,
      };

  UserProfile copyWith({
    String? name,
    String? email,
    String? avatarUrl,
    List<String>? favorites,
  }) {
    return UserProfile(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      favorites: favorites ?? this.favorites,
    );
  }
}
