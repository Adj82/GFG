import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/public_events.dart';
import '../registration_rules.dart';
import 'base.dart';

final publicEventsStoreProvider = Provider<PublicEventsStore>(
  (ref) => kUseFirebase
      ? FirestorePublicEvents(FirebaseFirestore.instance)
      : LocalPublicEvents(ref.watch(localStoreProvider)),
);

final _publicEventsStream = StreamProvider<List<PublicEvent>>(
  (ref) => ref.watch(publicEventsStoreProvider).watchEvents(),
);

/// Events a non-member may see: public, not cancelled, soonest first.
final publicEventsProvider = Provider<List<PublicEvent>>((ref) {
  return [...?ref.watch(_publicEventsStream).value]
    ..sort((a, b) => a.event.startsAt.compareTo(b.event.startsAt));
});

final publicEventProvider = Provider.family<PublicEvent?, String>(
  (ref, id) =>
      ref.watch(publicEventsProvider).where((e) => e.id == id).firstOrNull,
);

/// Guest registrations on an event (a team counts once). They take seats
/// from the same capacity as member RSVPs.
final guestCountProvider = Provider.family<int, String>(
  (ref, id) => ref.watch(publicEventProvider(id))?.guests ?? 0,
);

/// Guest registrations for one event, for organisers.
final eventRegistrationsProvider =
    Provider.family<List<EventRegistration>, String>(
      (ref, eventId) =>
          ref
              .watch(registrationsProvider)
              .where((r) => r.eventId == eventId)
              .toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
    );

/// The visitor id this device already has, if any. Kept in state so a first
/// registration makes [myRegistrationsProvider] start listening.
final guestIdProvider = NotifierProvider<_GuestId, String?>(_GuestId.new);

class _GuestId extends Notifier<String?> {
  @override
  String? build() => ref.watch(authRepositoryProvider).currentGuestId;
  void set(String id) => state = id;
}

final _mineStream = StreamProvider<List<EventRegistration>>((ref) {
  final owner = ref.watch(guestIdProvider);
  if (owner == null) return Stream.value(const []);
  return ref.watch(publicEventsStoreProvider).watchMine(owner);
});

/// Registrations made on this device.
final myRegistrationsProvider = Provider<List<EventRegistration>>(
  (ref) => ref.watch(_mineStream).value ?? const [],
);

/// The visitor on this device, remembered so they don't retype their details.
class GuestProfileController extends Notifier<GuestProfile?> {
  static const _key = 'guest.profile';

  @override
  GuestProfile? build() {
    final raw = ref.read(localStoreProvider).setting(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return GuestProfile.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  void save(GuestProfile p) {
    state = p;
    ref.read(localStoreProvider).setSetting(_key, jsonEncode(p.toJson()));
  }
}

final guestProfileProvider =
    NotifierProvider<GuestProfileController, GuestProfile?>(
      GuestProfileController.new,
    );

/// This device's registration for an event, if it made one.
final myRegistrationProvider = Provider.family<EventRegistration?, String>(
  (ref, eventId) => ref
      .watch(myRegistrationsProvider)
      .where((r) => r.eventId == eventId)
      .firstOrNull,
);

final guestActionsProvider = Provider((ref) => GuestActions(ref));

class GuestActions extends ActionsBase {
  GuestActions(super.ref);

  /// Takes a place. For team events, [who] is the team leader and [members]
  /// are the rest. Throws [StateError] with a message to show.
  Future<EventRegistration> register(
    PublicEvent event,
    GuestProfile who, {
    String teamName = '',
    List<TeamMember> members = const [],
  }) async {
    final e = event.event;
    final block = RegistrationRules.blockFor(
      event,
      alreadyRegistered: false,
      now: now,
    );
    if (block != null) throw StateError(block.message);
    final leader = who.email.trim().toLowerCase();
    if (ref
        .read(myRegistrationsProvider)
        .any((r) => r.eventId == e.id && r.includes(leader))) {
      throw StateError('You’re already registered for this event.');
    }

    final bad = RegistrationRules.validateTeam(
      e,
      leaderEmail: who.email,
      teamName: teamName,
      members: members,
    );
    if (bad != null) throw StateError(bad);

    final auth = ref.read(authRepositoryProvider);
    final owner = await auth.guestId();
    ref.read(guestIdProvider.notifier).set(owner);
    final reg = EventRegistration(
      id: newId(),
      eventId: e.id,
      ownerId: owner,
      name: who.name.trim(),
      email: who.email.trim().toLowerCase(),
      rollNo: who.rollNo.trim(),
      college: who.college.trim(),
      createdAt: now,
      teamName: e.isTeam ? teamName.trim() : '',
      members: e.isTeam
          ? [
              for (final m in members)
                TeamMember(
                  name: m.name.trim(),
                  email: m.email.trim().toLowerCase(),
                  rollNo: m.rollNo.trim(),
                ),
            ]
          : const [],
    );
    try {
      await ref.read(publicEventsStoreProvider).register(reg);
    } on AlreadyRegistered catch (x) {
      throw StateError('$x');
    } on EventFull catch (x) {
      throw StateError('$x');
    } on RegistrationClosed catch (x) {
      throw StateError('$x');
    }
    ref.read(guestProfileProvider.notifier).save(who);
    return reg;
  }

  Future<void> cancel(EventRegistration reg) =>
      ref.read(publicEventsStoreProvider).cancel(reg);
}
