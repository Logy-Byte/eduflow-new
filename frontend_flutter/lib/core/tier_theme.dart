import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'constants.dart';

/// The 8 architectural tiers of the EduFlow multi-tenant platform.
enum TierLevel {
  platform(
    number: 1,
    title: 'Platform',
    shortLabel: '1. Platform',
    subtitle: 'Multiple Super Admins · Tenant Provisioning & Security',
    accent: Color(0xFF0EA5E9),
    tint: Color(0xFFE0F2FE),
    icon: Icons.admin_panel_settings_rounded,
    destinationIndex: 15,
  ),
  organization(
    number: 2,
    title: 'Organization',
    shortLabel: '2. Organization',
    subtitle: 'School Groups, Higher Ed & Coaching Centers',
    accent: Color(0xFF0D9488),
    tint: Color(0xFFCCFBF1),
    icon: Icons.account_balance_rounded,
    destinationIndex: 12,
  ),
  campusLeadership(
    number: 3,
    title: 'Campus Wings',
    shortLabel: '3. Leadership',
    subtitle: 'Primary, Secondary & College Principals',
    accent: Color(0xFF10B981),
    tint: Color(0xFFD1FAE5),
    icon: Icons.corporate_fare_rounded,
    destinationIndex: 3,
  ),
  faculty(
    number: 4,
    title: 'Faculty',
    shortLabel: '4. Faculty',
    subtitle: 'Cross-Administrative Teaching Matrix',
    accent: Color(0xFFF59E0B),
    tint: Color(0xFFFEF3C7),
    icon: Icons.badge_rounded,
    destinationIndex: 2,
  ),
  classesTimetables(
    number: 5,
    title: 'Timetables',
    shortLabel: '5. Schedules',
    subtitle: 'Wings, Sections A-D, Streams & Period Engine',
    accent: Color(0xFF1756C3),
    tint: Color(0xFFE8F0FC),
    icon: Icons.calendar_month_rounded,
    destinationIndex: 4,
  ),
  students(
    number: 6,
    title: 'Students',
    shortLabel: '6. Students',
    subtitle: 'Batches, Attendance, Exams & Period Alerts',
    accent: Color(0xFF2563EB),
    tint: Color(0xFFDBEAFE),
    icon: Icons.people_alt_rounded,
    destinationIndex: 1,
  ),
  staffOps(
    number: 7,
    title: 'Staff Ops',
    shortLabel: '7. Staff Ops',
    subtitle: 'Attendance, Payroll, Syllabus, Substitutions & Duties',
    accent: Color(0xFF3976D2),
    tint: Color(0xFFDFEAF9),
    icon: Icons.engineering_rounded,
    destinationIndex: 13,
  ),
  studentServices(
    number: 8,
    title: 'Services',
    shortLabel: '8. Services',
    subtitle: 'KYC, ID Cards, Analytics, Certificates, Sports & Clubs',
    accent: Color(0xFFE11D48),
    tint: Color(0xFFFFE4E6),
    icon: Icons.card_membership_rounded,
    destinationIndex: 14,
  );

  final int number;
  final String title;
  final String shortLabel;
  final String subtitle;
  final Color accent;
  final Color tint;
  final IconData icon;
  final int destinationIndex;

  const TierLevel({
    required this.number,
    required this.title,
    required this.shortLabel,
    required this.subtitle,
    required this.accent,
    required this.tint,
    required this.icon,
    required this.destinationIndex,
  });
}

/// Client-side academic wing groupings derived from existing SchoolClass records.
enum AcademicWing {
  primary(
    label: 'Primary Wing',
    shortLabel: 'Primary (1–5)',
    gradeBand: 'Grades 1–5 (Junior Sections)',
    principalTitle: 'Principal — Primary School',
    scopeSummary:
        'Manages Grades 1–5 (Junior Sections) • Junior Staff, Primary Curriculum & Parents',
    color: Color(0xFF10B981),
    lightTint: Color(0xFFECFDF5),
    darkTint: Color(0xFF064E3B),
    icon: Icons.child_care_rounded,
  ),
  secondary(
    label: 'Secondary Wing',
    shortLabel: 'Secondary (6–10)',
    gradeBand: 'Grades 6–10 (Middle/High)',
    principalTitle: 'Principal — Secondary School',
    scopeSummary:
        'Manages Grades 6–10 (Middle/High Sections) • Exam Schedules, Secondary Staff & Operations',
    color: Color(0xFF1756C3),
    lightTint: Color(0xFFE8F0FC),
    darkTint: Color(0xFF193B73),
    icon: Icons.menu_book_rounded,
  ),
  higherEd(
    label: 'College / Higher Ed',
    shortLabel: 'Higher Ed (11–12+)',
    gradeBand: 'Classes 11–12 / College',
    principalTitle: 'Principal — College / Higher Ed',
    scopeSummary:
        'Manages Classes 11–12 / College Courses • Dept Heads, College Faculty & Academic Audits',
    color: Color(0xFF2867B2),
    lightTint: Color(0xFFEEF4FC),
    darkTint: Color(0xFF234B7C),
    icon: Icons.school_rounded,
  ),
  general(
    label: 'All Wings',
    shortLabel: 'All Wings',
    gradeBand: 'Institution-Wide',
    principalTitle: 'Campus Overview',
    scopeSummary: 'Unified view across every active grade and batch',
    color: Color(0xFF64748B),
    lightTint: Color(0xFFF1F5F9),
    darkTint: Color(0xFF1B242E),
    icon: Icons.layers_rounded,
  );

  final String label;
  final String shortLabel;
  final String gradeBand;
  final String principalTitle;
  final String scopeSummary;
  final Color color;
  final Color lightTint;
  final Color darkTint;
  final IconData icon;

  const AcademicWing({
    required this.label,
    required this.shortLabel,
    required this.gradeBand,
    required this.principalTitle,
    required this.scopeSummary,
    required this.color,
    required this.lightTint,
    required this.darkTint,
    required this.icon,
  });

  Color softBg(bool isDark) =>
      isDark ? darkTint.withValues(alpha: 0.45) : lightTint;

  static List<AcademicWing> get operationalWings => const [
        AcademicWing.primary,
        AcademicWing.secondary,
        AcademicWing.higherEd,
      ];
}

class InstitutionModelDescriptor {
  final String key;
  final String title;
  final String networkLabel;
  final String description;
  final IconData icon;
  final Color accent;

  const InstitutionModelDescriptor({
    required this.key,
    required this.title,
    required this.networkLabel,
    required this.description,
    required this.icon,
    required this.accent,
  });
}

class TierPalette {
  static const Color platformSlate = Color(0xFF1B242E);
  static const Color platformCyan = Color(0xFF0EA5E9);
  static const Color orgTeal = Color(0xFF0D9488);
  static const Color facultyAmber = Color(0xFFF59E0B);
  static const Color staffIndigo = Color(0xFF3976D2);
  static const Color servicesRose = Color(0xFFE11D48);

  static const List<InstitutionModelDescriptor> institutionModels = [
    InstitutionModelDescriptor(
      key: 'k12_school',
      title: 'School Groups / Chains',
      networkLabel: 'K-12 Academy Networks',
      description:
          'Multi-campus K-12 schools with Primary (1–5), Secondary (6–10) & Senior (11–12) wings',
      icon: Icons.domain_rounded,
      accent: Color(0xFF0D9488),
    ),
    InstitutionModelDescriptor(
      key: 'college',
      title: 'Colleges & Universities',
      networkLabel: 'Higher Ed Institutions',
      description:
          'Degree programs, semester batches, department heads & credit audits',
      icon: Icons.account_balance_rounded,
      accent: Color(0xFF1756C3),
    ),
    InstitutionModelDescriptor(
      key: 'coaching_center',
      title: 'Coaching & Training Centers',
      networkLabel: 'Specialized Tutoring Hubs',
      description:
          'Shift-based competitive batches, visiting lecturers & hourly pay tracking',
      icon: Icons.bolt_rounded,
      accent: Color(0xFFD97706),
    ),
  ];

  static TextStyle tabular(TextStyle base) => base.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static Color softTint(Color accent, bool isDark) =>
      accent.withValues(alpha: isDark ? 0.22 : 0.12);

  static Color surfaceCard(bool isDark) =>
      isDark ? AppConstants.darkSurface : Colors.white;

  static Color subtleSurface(bool isDark) =>
      isDark ? const Color(0xFF212B36) : const Color(0xFFF8FAFC);

  static Color pillSurface(bool isDark) =>
      isDark ? const Color(0xFF2B3540) : const Color(0xFFF1F5F9);

  static Color hairlineBorder(bool isDark) =>
      isDark ? AppConstants.darkBorder : const Color(0xFFE2E8F0);

  static Color textPrimary(bool isDark) =>
      isDark ? Colors.white : const Color(0xFF111820);

  static Color textSecondary(bool isDark) =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  static String institutionCategoryTitle(String? institutionType) {
    switch ((institutionType ?? '').toLowerCase().trim()) {
      case 'college':
      case 'university':
        return 'Colleges & Universities';
      case 'coaching_center':
      case 'institute':
        return 'Coaching & Training Centers';
      case 'k12_school':
      default:
        return 'School Groups / Chains';
    }
  }

  static String institutionCategorySubtitle(String? institutionType) {
    switch ((institutionType ?? '').toLowerCase().trim()) {
      case 'college':
      case 'university':
        return 'Higher Ed Institutions · Degree Programs & Audits';
      case 'coaching_center':
      case 'institute':
        return 'Specialized Tutoring Hubs · Batch & Shift Ops';
      case 'k12_school':
      default:
        return 'K-12 Academy Networks · Multi-Campus Governance';
    }
  }

  static IconData institutionCategoryIcon(String? institutionType) {
    switch ((institutionType ?? '').toLowerCase().trim()) {
      case 'college':
      case 'university':
        return Icons.account_balance_rounded;
      case 'coaching_center':
      case 'institute':
        return Icons.bolt_rounded;
      case 'k12_school':
      default:
        return Icons.domain_rounded;
    }
  }
}

/// Shared subject color & attendance status/rate color helpers.
class EduFlowColorHelper {
  static const List<Color> subjectPalette = [
    Color(0xFF2563D8), // Indigo
    Color(0xFF10B981), // Emerald
    Color(0xFF0284C7), // Sky
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Rose
    Color(0xFF3676BD), // Violet
    Color(0xFF0D9488), // Teal
    Color(0xFFEA580C), // Orange
    Color(0xFF2563EB), // Blue
    Color(0xFF9333EA), // Purple
  ];

  static const subjectColorChoices = <String, Color>{
    'blue': Color(0xFF2563EB),
    'teal': Color(0xFF0D9488),
    'green': Color(0xFF16A34A),
    'amber': Color(0xFFD97706),
    'rose': Color(0xFFDB2777),
    'violet': Color(0xFF7C3AED),
    'slate': Color(0xFF64748B),
  };
  static Color subjectColor(dynamic subjectIdOrName,
      {bool isLeisure = false, Object? colorKey}) {
    if (isLeisure) return const Color(0xFF64748B);
    if (subjectColorChoices.containsKey(colorKey))
      return subjectColorChoices[colorKey]!;
    final raw = (subjectIdOrName ?? 'subject').toString();
    final numId = int.tryParse(raw);
    final idx = numId != null
        ? numId.abs() % subjectPalette.length
        : raw.codeUnits.fold<int>(0, (a, b) => a + b) % subjectPalette.length;
    return subjectPalette[idx];
  }

  static Color attendanceStatusColor(String status) {
    switch (status.toLowerCase().trim()) {
      case 'present':
        return const Color(0xFF10B981);
      case 'absent':
        return const Color(0xFFEF4444);
      case 'late':
      case 'half_day':
        return const Color(0xFFF59E0B);
      case 'excused':
      case 'leave':
      case 'on_duty':
        return const Color(0xFF0284C7);
      default:
        return const Color(0xFF64748B);
    }
  }

  static Color attendanceRateColor(double percent) {
    if (percent >= 85.0) return const Color(0xFF10B981);
    if (percent >= 70.0) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }
}
