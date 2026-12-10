import 'dart:math';

import 'event.dart';
import 'json.dart';

/// What visitors see of an event: a copy of a public event without budget,
/// organisers, RSVP list or check-in secret, plus seat counts.
///
/// With Firebase it lives in `publicEvents/{eventId}`, readable without
/// signing in. Organisers' edits copy the event here; [guests] is changed only
/// by a guest's registration or cancellation, in the same batch (the rules
/// check the two match).
class PublicEvent implements Entity {
  const PublicEvent({
    required this.event,
    required this.guests,
    required this.rsvps,
  });

  factory PublicEvent.of(SocietyEvent e, {int guests = 0}) =>
      PublicEvent(event: e, guests: guests, rsvps: e.rsvpIds.length);

  final SocietyEvent event;

  /// Guest registrations (a team counts once).
  final int guests;

  /// Members who RSVP'd.
  final int rsvps;

  @override
  String get id => event.id;

  int get taken => guests + rsvps;

  /// Null means unlimited.
  int? get spotsLeft =>
      event.capacity == null ? null : max(0, event.capacity! - taken);

  factory PublicEvent.fromJson(Json j) => PublicEvent(
    event: SocietyEvent.fromJson({
      ...j,
      'checkInSecret': '',
      'createdBy': j['createdBy'] ?? '',
      'createdAt': j['createdAt'] ?? j['startsAt'],
    }),
    guests: readInt(j['guests']),
    rsvps: readInt(j['rsvps']),
  );

  /// The visitor-safe fields of [e]. Leaves out [guests] on purpose: only a
  /// registration changes that, so an organiser's edit never resets it.
  static Json mirrorOf(SocietyEvent e) {
    final j = e.toJson()
      ..remove('budget')
      ..remove('organizerIds')
      ..remove('rsvpIds')
      ..remove('checkInSecret')
      ..remove('checkInOpen');
    return {
      ...j,
      'rsvps': e.rsvpIds.length,
      'startsAtMs': e.startsAt.millisecondsSinceEpoch,
      'endsAtMs': e.endsAt.millisecondsSinceEpoch,
    };
  }

  @override
  Json toJson() => {...mirrorOf(event), 'guests': guests};
}
