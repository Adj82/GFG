import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'json.dart';

/// One teammate on a team registration. Not a member and not signed in.
class TeamMember {
  const TeamMember({required this.name, required this.email, this.rollNo = ''});

  final String name;
  final String email;
  final String rollNo;

  factory TeamMember.fromJson(Json j) => TeamMember(
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    rollNo: j['rollNo'] as String? ?? '',
  );

  Json toJson() => {'name': name, 'email': email, 'rollNo': rollNo};
}

/// A non-member signing up for a public event.
///
/// Guests have no member account. The id is random (it is visible on the
/// public event copy, so it must not contain an email). Every email on it,
/// the leader's included, is locked for that event, so one person holds one
/// place and nobody is on two teams. [ownerId] is the
/// visitor's anonymous account: only that device can see or cancel it.
class EventRegistration implements Entity {
  const EventRegistration({
    required this.id,
    required this.eventId,
    required this.name,
    required this.email,
    required this.createdAt,
    this.ownerId = '',
    this.rollNo = '',
    this.college = '',
    this.teamName = '',
    this.members = const [],
  });

  @override
  final String id;
  final String eventId;
  final String name;
  final String email;
  final String rollNo;
  final String college;
  final DateTime createdAt;
  final String ownerId;

  /// Empty for solo events. For teams, the person above is the leader.
  final String teamName;
  final List<TeamMember> members;

  bool get isTeam => members.isNotEmpty || teamName.isNotEmpty;

  /// People on this registration, leader included.
  int get size => 1 + members.length;

  /// Every email on the registration, lowercase.
  List<String> get emails => [
    email.toLowerCase(),
    for (final m in members) m.email.toLowerCase(),
  ];

  bool includes(String e) => emails.contains(e.trim().toLowerCase());

  /// Short reference the guest can quote at the door.
  String get reference =>
      sha1.convert(utf8.encode(id)).toString().substring(0, 6).toUpperCase();

  factory EventRegistration.fromJson(Json j) => EventRegistration(
    id: j['id'] as String,
    eventId: j['eventId'] as String,
    name: j['name'] as String,
    email: j['email'] as String,
    rollNo: j['rollNo'] as String? ?? '',
    college: j['college'] as String? ?? '',
    createdAt: readDate(j['createdAt']),
    ownerId: j['ownerId'] as String? ?? '',
    teamName: j['teamName'] as String? ?? '',
    members: readList(j['members'], TeamMember.fromJson),
  );

  @override
  Json toJson() => {
    'id': id,
    'eventId': eventId,
    'name': name,
    'email': email,
    'rollNo': rollNo,
    'college': college,
    'createdAt': writeDate(createdAt),
    'ownerId': ownerId,
    'teamName': teamName,
    'members': [for (final m in members) m.toJson()],
    'emails': emails,
  };
}

/// Who this device's visitor is, so the second registration is one tap.
/// Device-only; never synced.
class GuestProfile {
  const GuestProfile({
    required this.name,
    required this.email,
    this.rollNo = '',
    this.college = 'KIIT',
  });

  final String name;
  final String email;
  final String rollNo;
  final String college;

  factory GuestProfile.fromJson(Json j) => GuestProfile(
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    rollNo: j['rollNo'] as String? ?? '',
    college: j['college'] as String? ?? 'KIIT',
  );

  Json toJson() => {
    'name': name,
    'email': email,
    'rollNo': rollNo,
    'college': college,
  };
}
