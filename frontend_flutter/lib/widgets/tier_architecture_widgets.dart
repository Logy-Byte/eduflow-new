import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import 'eduflow_form_sheet.dart';

/// Interactive 8-Tier visual architecture strip matching EduFlow's full
/// platform hierarchy (Platform -> Organization -> Campus Wings -> Faculty ->
/// Schedules -> Students -> Staff Ops -> Student Services).
class TierArchitectureBanner extends StatelessWidget {
  final TierLevel activeTier;
  final ValueChanged<TierLevel> onTierSelected;
  final String? institutionType;
  final String? organizationName;
  final int? classCount;
  final int? facultyCount;
  final int? studentCount;
  final int? crossWingCount;

  const TierArchitectureBanner({
    super.key,
    required this.activeTier,
    required this.onTierSelected,
    this.institutionType,
    this.organizationName,
    this.classCount,
    this.facultyCount,
    this.studentCount,
    this.crossWingCount,
  });

  void _openExplorer(BuildContext context) {
    showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduflowArchitectureExplorer(
        activeTier: activeTier,
        institutionType: institutionType,
        organizationName: organizationName,
        classCount: classCount,
        facultyCount: facultyCount,
        studentCount: studentCount,
        crossWingCount: crossWingCount,
        onSelectTier: (t) {
          Navigator.pop(ctx);
          onTierSelected(t);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoryTitle = TierPalette.institutionCategoryTitle(institutionType);
    final categoryIcon = TierPalette.institutionCategoryIcon(institutionType);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: TierPalette.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TierPalette.hairlineBorder(isDark)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: TierPalette.platformSlate,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '8-TIER ARCHITECTURE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(categoryIcon,
                            size: 15, color: TierPalette.orgTeal),
                        const SizedBox(width: 4),
                        Text(
                          categoryTitle,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: TierPalette.textSecondary(isDark),
                          ),
                        ),
                      ],
                    ),
                    if (organizationName != null &&
                        organizationName!.isNotEmpty)
                      Text(
                        '· ${organizationName!}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: TierPalette.textPrimary(isDark),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              TextButton.icon(
                key: const ValueKey('explore-8-tiers-btn'),
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _openExplorer(context),
                icon: const Icon(Icons.account_tree_rounded, size: 15),
                label: const Text('Explore 8 Tiers',
                    style:
                        TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: TierLevel.values.map((tier) {
                final isSelected = tier == activeTier;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('tier-pill-${tier.number}'),
                      onTap: () => onTierSelected(tier),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tier.accent
                              : TierPalette.subtleSurface(isDark),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? tier.accent
                                : TierPalette.hairlineBorder(isDark),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white.withValues(alpha: 0.22)
                                    : TierPalette.softTint(tier.accent, isDark),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${tier.number}',
                                style: TierPalette.tabular(
                                  TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color:
                                        isSelected ? Colors.white : tier.accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Icon(
                              tier.icon,
                              size: 15,
                              color: isSelected
                                  ? Colors.white
                                  : TierPalette.textSecondary(isDark),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              tier.title,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isSelected
                                    ? Colors.white
                                    : TierPalette.textPrimary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive 8-Tier Live Architecture Explorer showing the complete visual
/// hierarchy tree with live counts and direct jump navigation.
class EduflowArchitectureExplorer extends StatelessWidget {
  final TierLevel activeTier;
  final String? institutionType;
  final String? organizationName;
  final int? classCount;
  final int? facultyCount;
  final int? studentCount;
  final int? crossWingCount;
  final ValueChanged<TierLevel> onSelectTier;

  const EduflowArchitectureExplorer({
    super.key,
    required this.activeTier,
    required this.onSelectTier,
    this.institutionType,
    this.organizationName,
    this.classCount,
    this.facultyCount,
    this.studentCount,
    this.crossWingCount,
  });

  String _liveCountFor(TierLevel tier) {
    switch (tier) {
      case TierLevel.platform:
        return 'Multi-Tenant';
      case TierLevel.organization:
        return TierPalette.institutionCategoryTitle(institutionType);
      case TierLevel.campusLeadership:
        return '3 Wings';
      case TierLevel.faculty:
        if (facultyCount == null) return 'Cross-Wing';
        return '$facultyCount Faculty${crossWingCount != null && crossWingCount! > 0 ? ' · $crossWingCount Cross-Wing' : ''}';
      case TierLevel.classesTimetables:
        return classCount != null ? '$classCount Classes' : 'Matrix';
      case TierLevel.students:
        return studentCount != null ? '$studentCount Enrolled' : 'Batches';
      case TierLevel.staffOps:
        return '5 Ops Modules';
      case TierLevel.studentServices:
        return '5 Service Hubs';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowFormSheet(
      title: '8-Tier Live Architecture Explorer',
      subtitle: organizationName != null && organizationName!.isNotEmpty
          ? 'Hierarchical command map for $organizationName'
          : 'Tap any tier below to jump directly to its operational console',
      icon: Icons.account_tree_rounded,
      body: Column(
        children: [
          for (var i = 0; i < TierLevel.values.length; i++) ...[
            _tierNode(context, TierLevel.values[i], isDark),
            if (i < TierLevel.values.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 23),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 2,
                    height: 12,
                    color: TierPalette.hairlineBorder(isDark),
                  ),
                ),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _tierNode(BuildContext context, TierLevel tier, bool isDark) {
    final isSelected = tier == activeTier;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelectTier(tier),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? TierPalette.softTint(tier.accent, isDark)
                : TierPalette.subtleSurface(isDark),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? tier.accent
                  : TierPalette.hairlineBorder(isDark),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tier.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'T${tier.number}',
                  style: TierPalette.tabular(
                    const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tier.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: TierPalette.softTint(tier.accent, isDark),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _liveCountFor(tier),
                            style: TierPalette.tabular(
                              TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: tier.accent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tier.subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 13, color: TierPalette.textSecondary(isDark)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live Current / Next Period Alert Banner driven by TimetableSlot times.
class LivePeriodAlertBanner extends StatelessWidget {
  final PeriodAlertStatus alert;
  final VoidCallback? onTap;

  const LivePeriodAlertBanner({
    super.key,
    required this.alert,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = alert.isLiveNow
        ? const Color(0xFF10B981)
        : AppConstants.primaryIndigo;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: TierPalette.softTint(accent, isDark),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  alert.isLiveNow
                      ? Icons.sensors_rounded
                      : Icons.notifications_active_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.headline,
                      style: TierPalette.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alert.detail,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: TierPalette.textPrimary(isDark),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right_rounded,
                    color: TierPalette.textSecondary(isDark)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tactile Tier-3 Campus Leadership Bento Card for Primary, Secondary, and
/// College / Higher Ed Wings.
class PrincipalWingCard extends StatelessWidget {
  final WingLeadershipSummary summary;
  final bool isSelected;
  final VoidCallback onTap;

  const PrincipalWingCard({
    super.key,
    required this.summary,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final wing = summary.wing;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: TierPalette.surfaceCard(isDark),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? wing.color
                  : TierPalette.hairlineBorder(isDark),
              width: isSelected ? 1.8 : 1.0,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color:
                          wing.color.withValues(alpha: isSelected ? 0.12 : 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: wing.softBg(isDark),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(wing.icon, color: wing.color, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wing.principalTitle,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: TierPalette.textPrimary(isDark),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          wing.gradeBand,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: wing.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: TierPalette.textSecondary(isDark),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                wing.scopeSummary,
                style: TextStyle(
                  fontSize: 11.5,
                  color: TierPalette.textSecondary(isDark),
                  height: 1.35,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _metricChip(
                    '${summary.classCount} Classes',
                    wing.color,
                    wing.softBg(isDark),
                  ),
                  _metricChip(
                    '${summary.studentCount} Students',
                    TierPalette.textPrimary(isDark),
                    TierPalette.pillSurface(isDark),
                  ),
                  _metricChip(
                    '${summary.facultyCount} Faculty',
                    TierPalette.textPrimary(isDark),
                    TierPalette.pillSurface(isDark),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metricChip(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TierPalette.tabular(
          TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
        ),
      ),
    );
  }
}

/// Precision Bento KPI Tile with tabular figures and theme adaptability.
class BentoKpiTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color? iconBg;
  final String value;
  final String label;
  final String? badge;
  final VoidCallback? onTap;

  const BentoKpiTile({
    super.key,
    required this.icon,
    required this.iconColor,
    this.iconBg,
    required this.value,
    required this.label,
    this.badge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBg = iconBg ?? TierPalette.softTint(iconColor, isDark);

    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: TierPalette.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TierPalette.hairlineBorder(isDark)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF64748B).withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: resolvedBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 19),
              ),
              if (badge != null)
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: TierPalette.softTint(iconColor, isDark),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: iconColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TierPalette.tabular(
                  TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: TierPalette.textPrimary(isDark),
                    letterSpacing: -0.5,
                  ),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: TierPalette.textSecondary(isDark),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: card,
      ),
    );
  }
}

/// Tier-4 Cross-Administrative Teaching Faculty Card displaying cross-wing
/// class badges, weekly hours utilization, and quick-inspect actions.
class CrossWingLecturerCard extends StatelessWidget {
  final FacultyCrossWingProfile profile;
  final bool canEdit;
  final VoidCallback? onEdit;
  final VoidCallback? onTap;

  const CrossWingLecturerCard({
    super.key,
    required this.profile,
    this.canEdit = false,
    this.onEdit,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initial =
        profile.fullName.isNotEmpty ? profile.fullName[0].toUpperCase() : 'F';
    final ratio = profile.maxWeeklyHours > 0
        ? (profile.weeklyHoursScheduled / profile.maxWeeklyHours)
            .clamp(0.0, 1.0)
        : 0.0;
    final barColor = profile.isOverloaded
        ? const Color(0xFFEF4444)
        : (profile.isCrossAdministrative
            ? TierPalette.facultyAmber
            : const Color(0xFF10B981));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: TierPalette.surfaceCard(isDark),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: profile.isCrossAdministrative
                  ? TierPalette.facultyAmber.withValues(alpha: 0.6)
                  : TierPalette.hairlineBorder(isDark),
              width: profile.isCrossAdministrative ? 1.4 : 1.0,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: const Color(0xFF64748B).withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: profile.isCrossAdministrative
                        ? TierPalette.softTint(TierPalette.facultyAmber, isDark)
                        : TierPalette.softTint(const Color(0xFF10B981), isDark),
                    child: Text(
                      initial,
                      style: TextStyle(
                        color: profile.isCrossAdministrative
                            ? TierPalette.facultyAmber
                            : const Color(0xFF10B981),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              profile.fullName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            if (profile.isCrossAdministrative)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: TierPalette.softTint(
                                      TierPalette.facultyAmber, isDark),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: TierPalette.facultyAmber
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  'CROSS-WING FACULTY',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? const Color(0xFFFCD34D)
                                        : const Color(0xFFB45309),
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${profile.designation} • ${profile.departmentName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${profile.employeeCode} • ${profile.qualification} • ${profile.employmentType.replaceAll('_', ' ')}',
                          style: TextStyle(
                            fontSize: 11,
                            color: TierPalette.textSecondary(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canEdit && onEdit != null)
                    IconButton(
                      tooltip: 'Edit faculty',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: onEdit,
                    ),
                ],
              ),
              if (profile.assignments.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: profile.assignments.take(6).map((a) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: a.wing.softBg(isDark),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: a.wing.color.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: a.wing.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${a.label} · ${a.subjectName}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : a.wing.color,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: TierPalette.pillSurface(isDark),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${profile.weeklyHoursScheduled.toStringAsFixed(1)} / ${profile.maxWeeklyHours.toStringAsFixed(0)} hrs',
                    style: TierPalette.tabular(
                      TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom-painted institutional Student ID Card, Transfer Certificate,
/// Graduation Certificate, or Digital Honor Badge.
class DigitalIdAndCertificateCard extends StatelessWidget {
  final String mode; // 'id_card', 'tc', 'graduation', 'badge'
  final String institutionName;
  final String studentName;
  final String classLabel;
  final String admissionNumber;
  final String serialNumber;
  final String? bloodGroup;
  final String? emergencyContact;
  final String? dateLabel;
  final String? subtitle;

  const DigitalIdAndCertificateCard({
    super.key,
    required this.mode,
    required this.institutionName,
    required this.studentName,
    required this.classLabel,
    required this.admissionNumber,
    required this.serialNumber,
    this.bloodGroup,
    this.emergencyContact,
    this.dateLabel,
    this.subtitle,
  });

  String get _headerLabel {
    switch (mode) {
      case 'tc':
        return 'TRANSFER CERTIFICATE (TC)';
      case 'graduation':
        return 'GRADUATION & CHARACTER CERTIFICATE';
      case 'badge':
        return 'DIGITAL ACHIEVEMENT CREDENTIAL';
      case 'id_card':
      default:
        return 'OFFICIAL STUDENT IDENTITY CARD';
    }
  }

  Color get _accent {
    switch (mode) {
      case 'tc':
        return const Color(0xFF0D9488);
      case 'graduation':
        return const Color(0xFF7C3AED);
      case 'badge':
        return const Color(0xFFD97706);
      case 'id_card':
      default:
        return AppConstants.primaryIndigo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initial =
        studentName.isNotEmpty ? studentName[0].toUpperCase() : 'S';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: TierPalette.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _accent.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _accent.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _CredentialWatermarkPainter(color: _accent),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_accent, AppConstants.darken(_accent, 0.16)],
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user_rounded,
                        color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            institutionName.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              letterSpacing: 0.7,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            _headerLabel,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'VERIFIED',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 64,
                      decoration: BoxDecoration(
                        color: TierPalette.softTint(_accent, isDark),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _accent.withValues(alpha: 0.3),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: _accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            studentName,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            classLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              _metaText('Adm / Roll', admissionNumber, isDark),
                              if (bloodGroup != null && bloodGroup!.isNotEmpty)
                                _metaText('Blood', bloodGroup!, isDark),
                              if (emergencyContact != null &&
                                  emergencyContact!.isNotEmpty)
                                _metaText('Contact', emergencyContact!, isDark),
                            ],
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              subtitle!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: TierPalette.textSecondary(isDark),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: TierPalette.hairlineBorder(isDark),
                            ),
                          ),
                          child: CustomPaint(
                            painter: _DeterministicQrPainter(seed: serialNumber),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dateLabel ?? 'AY 2026-27',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: TierPalette.textSecondary(isDark),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: TierPalette.subtleSurface(isDark),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Serial: $serialNumber',
                        style: TierPalette.tabular(
                          TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      'Authorized Signatory',
                      style: TextStyle(
                        fontSize: 10,
                        fontStyle: FontStyle.italic,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaText(String k, String v, bool isDark) {
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: 11,
          color: TierPalette.textSecondary(isDark),
        ),
        children: [
          TextSpan(text: '$k: '),
          TextSpan(
            text: v,
            style: TierPalette.tabular(
              TextStyle(
                fontWeight: FontWeight.w700,
                color: TierPalette.textPrimary(isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CredentialWatermarkPainter extends CustomPainter {
  final Color color;
  _CredentialWatermarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final center = Offset(size.width * 0.84, size.height * 0.56);
    for (var r = 18.0; r <= 78.0; r += 14.0) {
      canvas.drawCircle(center, r, paint);
    }
    for (var i = 0; i < 8; i++) {
      final angle = (math.pi * 2 / 8) * i;
      canvas.drawLine(
        center + Offset(math.cos(angle) * 18, math.sin(angle) * 18),
        center + Offset(math.cos(angle) * 78, math.sin(angle) * 78),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CredentialWatermarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _DeterministicQrPainter extends CustomPainter {
  final String seed;
  _DeterministicQrPainter({required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 9;
    final cell = size.width / grid;
    final paint = Paint()..color = const Color(0xFF0F172A);

    int hash = 2166136261;
    for (final code in seed.codeUnits) {
      hash ^= code;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        final isCorner = (r < 3 && c < 3) ||
            (r < 3 && c >= grid - 3) ||
            (r >= grid - 3 && c < 3);
        final cornerBorder = isCorner &&
            (r == 0 ||
                r == 2 ||
                r == grid - 1 ||
                r == grid - 3 ||
                c == 0 ||
                c == 2 ||
                c == grid - 1 ||
                c == grid - 3 ||
                ((r == 1 || r == grid - 2) && (c == 1 || c == grid - 2)));
        final bit =
            ((hash >> ((r * grid + c) % 29)) ^ (r * 7 + c * 13)) & 1;
        if (cornerBorder || (!isCorner && bit == 1)) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell - 0.3, cell - 0.3),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DeterministicQrPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
