import '../data/models/models.dart';

/// The chapter's real structure, used to set up Firestore
/// (`dart run tool/export_bootstrap.dart` feeds firebase/bootstrap.mjs) and
/// by the sample data in tests.
abstract final class ChapterSetup {
  static const orgId = 'gfg-kiit';

  /// The 15 domains (doc §3). Ids are stable: members and events point at them.
  static const domains = <Domain>[
    Domain(
      id: 'sysdev',
      name: 'System Development',
      department: Department.technical,
      icon: 'memory',
      blurb: 'Low-level, OS and systems programming.',
    ),
    Domain(
      id: 'cloud',
      name: 'Cloud',
      department: Department.technical,
      icon: 'cloud',
      blurb: 'Cloud platforms, DevOps and deployment.',
    ),
    Domain(
      id: 'app',
      name: 'App Development',
      department: Department.technical,
      icon: 'phone',
      blurb: 'Flutter and native mobile apps.',
    ),
    Domain(
      id: 'web',
      name: 'Web Development',
      department: Department.technical,
      icon: 'web',
      blurb: 'Frontend, backend and the chapter website.',
    ),
    Domain(
      id: 'cp',
      name: 'Competitive Programming',
      department: Department.technical,
      icon: 'code',
      blurb: 'DSA, contests and the weekly ladder.',
    ),
    Domain(
      id: 'blockchain',
      name: 'Blockchain',
      department: Department.technical,
      icon: 'link',
      blurb: 'Web3, smart contracts and protocols.',
    ),
    Domain(
      id: 'aiml',
      name: 'AI/ML',
      department: Department.technical,
      icon: 'brain',
      blurb: 'Machine learning, data and GenAI.',
    ),
    Domain(
      id: 'cyber',
      name: 'Cybersecurity',
      department: Department.technical,
      icon: 'shield',
      blurb: 'CTFs, security research and hygiene.',
    ),
    Domain(
      id: 'gamedev',
      name: 'Game Development',
      department: Department.technical,
      icon: 'game',
      blurb: 'Unity, Godot and game jams.',
    ),
    Domain(
      id: 'admin',
      name: 'Admin',
      department: Department.nonTechnical,
      icon: 'admin',
      blurb: 'Permissions, venues and paperwork.',
    ),
    Domain(
      id: 'marketing',
      name: 'Marketing',
      department: Department.nonTechnical,
      icon: 'campaign',
      blurb: 'Outreach and campus promotion.',
    ),
    Domain(
      id: 'sponsorship',
      name: 'Sponsorship',
      department: Department.nonTechnical,
      icon: 'handshake',
      blurb: 'Partners, sponsors and deals.',
    ),
    Domain(
      id: 'uiux',
      name: 'UI/UX',
      department: Department.nonTechnical,
      icon: 'palette',
      blurb: 'Design for apps, posters and brand.',
    ),
    Domain(
      id: 'broadcasting',
      name: 'Broadcasting',
      department: Department.nonTechnical,
      icon: 'mic',
      blurb: 'Photography, video and live coverage.',
    ),
    Domain(
      id: 'social',
      name: 'Social Media',
      department: Department.nonTechnical,
      icon: 'share',
      blurb: 'Instagram, LinkedIn and X.',
    ),
  ];

  /// Starting organisation record; the term is the academic year that
  /// started most recently (terms run July to June).
  static Organization organization(DateTime now) {
    final start = DateTime(now.month >= 7 ? now.year : now.year - 1, 7, 1);
    return Organization(
      id: 'org',
      name: 'GeeksforGeeks KIIT Student Chapter',
      shortName: 'GFG KIIT',
      campus: 'KIIT, Bhubaneswar',
      emailDomain: 'kiit.ac.in',
      currentTerm: '${start.year}–${(start.year + 1) % 100}',
      termStartedAt: start,
      createdAt: DateTime(2021, 8, 1),
      recruitmentOpen: true,
      recruitmentNote: '',
    );
  }
}
