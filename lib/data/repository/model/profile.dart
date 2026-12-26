import 'package:equatable/equatable.dart';

class Profile extends Equatable {
  final int id;
  final String name;
  final int level;
  final String avatar;
  final int coinCount;
  final int fanCount;

  const Profile({
    required this.id,
    required this.name,
    required this.level,
    required this.avatar,
    required this.coinCount,
    required this.fanCount,
  });


  factory Profile.fromCacheJson(Map<String, dynamic> json) {
    return Profile(
      id: _int(json['id']),
      name: '${json['name'] ?? ''}',
      level: _int(json['level']),
      avatar: '${json['avatar'] ?? ''}',
      coinCount: _int(json['coinCount']),
      fanCount: _int(json['fanCount']),
    );
  }

  Map<String, Object?> toCacheJson() => <String, Object?>{
        'id': id,
        'name': name,
        'level': level,
        'avatar': avatar,
        'coinCount': coinCount,
        'fanCount': fanCount,
      };

  static int _int(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  @override
  List<Object?> get props => [
        id,
        name,
        level,
        avatar,
        coinCount,
        fanCount,
      ];
}
