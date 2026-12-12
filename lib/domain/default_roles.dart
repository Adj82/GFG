import '../data/models/org.dart';
import '../data/models/role.dart';

/// Default hierarchy from doc §2: President → VP → Core Heads → Domain Leads → Members,
/// plus a Treasurer. Stored as data, so the President can add roles later.
abstract final class DefaultRoles {
  static const president = 'president';
  static const vicePresident = 'vice_president';
  static const technicalHead = 'technical_head';
  static const eventHead = 'event_head';
  static const sponsorshipHead = 'sponsorship_head';
  static const marketingHead = 'marketing_head';
  static const domainLead = 'domain_lead';
  static const member = 'member';

  static final all = <Role>[
    Role(
      id: president,
      name: 'President',
      rank: 0,
      scope: RoleScope.society,
      tier: RoleTier.leadership,
      isOfficeBearer: true,
      permissions: Permission.values.toSet(),
    ),
    Role(
      id: vicePresident,
      name: 'Vice President',
      rank: 1,
      scope: RoleScope.society,
      tier: RoleTier.leadership,
      isOfficeBearer: true,
      permissions: _corePermissions,
    ),
    ..._coreHeads,
    const Role(
      id: domainLead,
      name: 'Domain Lead',
      rank: 4,
      scope: RoleScope.domain,
      tier: RoleTier.lead,
      isOfficeBearer: true,
      permissions: {
        Permission.submitExpense,
        Permission.reviewExpense,
        Permission.viewScopedFinance,
        Permission.assignTasks,
        Permission.postAnnouncements,
        Permission.manageEvents,
        Permission.scheduleMeetings,
        Permission.approveMembers,
        Permission.suspendMembers,
      },
    ),
    const Role(
      id: member,
      name: 'Member',
      rank: 5,
      scope: RoleScope.self,
      tier: RoleTier.member,
      permissions: {Permission.submitExpense},
    ),
  ];

  /// The five other core roles (VP and the four heads) have the President's
  /// powers over the whole society, except the three that only the President
  /// holds: starting a new term (resets every office), editing role
  /// definitions, and appointing, removing or suspending core members. They
  /// can still hand their own seat to someone else (see PeopleActions.handOver).
  static final _corePermissions = Permission.values.toSet()
    ..removeAll({
      Permission.manageTerm,
      Permission.manageRoles,
      Permission.manageCore,
    });

  /// Department a core head belongs to (null for President, VP and others).
  static Department? departmentOf(String roleId) => switch (roleId) {
    technicalHead => Department.technical,
    eventHead || sponsorshipHead || marketingHead => Department.nonTechnical,
    _ => null,
  };

  /// The six core roles: President, VP and the four heads below.
  static const coreIds = {
    president,
    vicePresident,
    technicalHead,
    eventHead,
    sponsorshipHead,
    marketingHead,
  };

  static final _coreHeads = [
    Role(
      id: technicalHead,
      name: 'Technical Head',
      rank: 3,
      scope: RoleScope.society,
      tier: RoleTier.core,
      isOfficeBearer: true,
      permissions: _corePermissions,
    ),
    Role(
      id: eventHead,
      name: 'Event Head',
      rank: 3,
      scope: RoleScope.society,
      tier: RoleTier.core,
      isOfficeBearer: true,
      permissions: _corePermissions,
    ),
    Role(
      id: sponsorshipHead,
      name: 'Sponsorship Head',
      rank: 3,
      scope: RoleScope.society,
      tier: RoleTier.core,
      isOfficeBearer: true,
      permissions: _corePermissions,
    ),
    Role(
      id: marketingHead,
      name: 'Marketing Head',
      rank: 3,
      scope: RoleScope.society,
      tier: RoleTier.core,
      isOfficeBearer: true,
      permissions: _corePermissions,
    ),
  ];
}
