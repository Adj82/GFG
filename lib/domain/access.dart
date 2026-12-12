import '../data/models/models.dart';
import 'default_roles.dart';

/// "What can the signed-in person do, and over whom?"
///
/// Every permission check in the UI goes through here. The same rules must be
/// mirrored in firestore.rules — the UI hides things, the rules enforce them.
class Access {
  Access({
    required this.me,
    required this.role,
    required Map<String, Domain> domains,
    Map<String, Role> roles = const {},
  }) : _domains = domains,
       _roles = roles;

  final Member me;
  final Role role;
  final Map<String, Domain> _domains;
  final Map<String, Role> _roles;

  bool get isActive => me.status == MemberStatus.active;

  bool can(Permission p) => isActive && role.has(p);

  Department? get department =>
      me.department ?? _domains[me.domainId]?.department;

  bool get isSocietyWide => role.scope == RoleScope.society;

  /// Does this role's scope cover [domainId] / [dept]?
  /// A null domain with no department means "society-wide", which only
  /// society-scoped roles reach.
  bool reaches({String? domainId, Department? dept}) {
    switch (role.scope) {
      case RoleScope.society:
        return true;
      case RoleScope.department:
        if (domainId != null) {
          return _domains[domainId]?.department == department;
        }
        return dept != null && dept == department;
      case RoleScope.domain:
        return domainId != null && domainId == me.domainId;
      case RoleScope.self:
        return false;
    }
  }

  /// Permission + reach in one check.
  bool canIn(Permission p, {String? domainId, Department? dept}) =>
      can(p) && reaches(domainId: domainId, dept: dept);

  /// Domains this person can assign work in, post to, etc.
  List<Domain> get domainsInReach => _domains.values
      .where((d) => reaches(domainId: d.id))
      .toList(growable: false);

  /// Should this person see something addressed to [audience]?
  bool sees({required Audience audience, String? domainId, Department? dept}) {
    switch (audience) {
      case Audience.society:
        return true;
      case Audience.department:
        return isSocietyWide || dept == department;
      case Audience.domain:
        return isSocietyWide ||
            domainId == me.domainId ||
            reaches(domainId: domainId);
    }
  }

  /// Can this person change [task]? Assigners in scope can; assignees can
  /// move their own task along.
  bool canEditTask(SocietyTask task) =>
      can(Permission.assignTasks) &&
      (task.domainId == null
          ? isSocietyWide
          : reaches(domainId: task.domainId));

  bool canMoveTask(SocietyTask task) =>
      canEditTask(task) || task.assigneeIds.contains(me.id);

  bool canManageEvent(SocietyEvent e) =>
      e.organizerIds.contains(me.id) ||
      (can(Permission.manageEvents) &&
          (e.domainId == null ? isSocietyWide : reaches(domainId: e.domainId)));

  /// Is [roleId] one of the core seats (President, VP, the heads)?
  bool isCoreRole(String roleId) {
    final r = _roles[roleId];
    if (r == null) return DefaultRoles.coreIds.contains(roleId);
    return r.tier == RoleTier.leadership || r.tier == RoleTier.core;
  }

  bool get isCore => isCoreRole(me.roleId);

  /// May this person put someone into [roleId]? Core seats are the
  /// President's to give; handing over your own seat is separate.
  bool canAssignRole(String roleId) =>
      can(Permission.manageMembers) &&
      (can(Permission.manageCore) || !isCoreRole(roleId));

  /// May this person change [m]'s role? Never their own, and only the
  /// President can touch a core member.
  bool canChangeRole(Member m) => m.id != me.id && canAssignRole(m.roleId);

  /// Role changes, suspension, and everything else on the profile page.
  bool canManageMember(Member m) =>
      m.id != me.id && (can(Permission.manageMembers) || canSuspend(m));

  /// Can this person pass their seat on? Core members and domain leads can.
  bool get canHandOver =>
      isActive &&
      (isCore || (role.tier == RoleTier.lead && me.domainId != null));

  /// Who [me] could hand their seat to. A core member picks any active
  /// non-core member (core seats are never swapped between core members). A
  /// lead picks a plain member of their own domain.
  bool canHandOverTo(Member to) {
    if (!canHandOver || to.id == me.id || !to.isActive) return false;
    final toTier = _roles[to.roleId]?.tier;
    if (isCore) return !isCoreRole(to.roleId);
    return (toTier == null || toTier == RoleTier.member) &&
        to.domainId == me.domainId;
  }

  /// Can this person see and decide join requests for [domainId]? A domain
  /// lead covers their own domain; the core team covers every domain, so a
  /// request never waits on one person.
  bool canReview(String? domainId) =>
      can(Permission.approveMembers) &&
      (can(Permission.viewAllDomains) || reaches(domainId: domainId));

  /// Suspend (or restore) [m]. The core team can suspend anyone but
  /// themselves and other core members (only the President can); a domain
  /// lead only plain members of their own domain.
  bool canSuspend(Member m) {
    if (m.id == me.id) return false;
    if (can(Permission.suspendAnyone)) {
      return can(Permission.manageCore) || !isCoreRole(m.roleId);
    }
    return can(Permission.suspendMembers) &&
        m.roleId == 'member' &&
        m.domainId != null &&
        m.domainId == me.domainId;
  }
}
