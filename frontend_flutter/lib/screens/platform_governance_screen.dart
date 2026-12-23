import '../widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

class PlatformGovernanceScreen extends StatefulWidget {
  const PlatformGovernanceScreen({super.key});

  @override
  State<PlatformGovernanceScreen> createState() =>
      _PlatformGovernanceScreenState();
}

class _PlatformGovernanceScreenState extends State<PlatformGovernanceScreen> {
  bool _isLoading = true;
  bool _isSuperAdmin = false;
  String _search = '';
  String _statusFilter = 'All';
  String _categoryFilter = 'All';
  int _page = 0;
  int _pageSize = 10;
  List<dynamic> _orgs = [];
  List<dynamic> _plans = [];
  List<dynamic> _permGroups = [];
  Map<String, dynamic>? _dnsInfo;
  Map<String, dynamic>? _selectedOrg;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final plansFuture =
          ApiService().get('/plans').catchError((_) => const []);
      final catalogFuture = ApiService()
          .get('/users/permissions/catalog')
          .catchError((_) => null);
      final dnsFuture =
          ApiService().get('/organization/dns').catchError((_) => null);

      dynamic orgsRes;
      bool isSuper = false;
      try {
        orgsRes = await ApiService().get('/platform/organizations',
            queryParams: _search.isNotEmpty ? {'search': _search} : null);
        isSuper = true;
      } catch (e) {
        if (e is ApiException && (e.statusCode == 403 || e.statusCode == 401)) {
          isSuper = false;
        } else {
          _error = friendlyError(e);
        }
      }

      final plansRes = await plansFuture;
      final catRes = await catalogFuture;
      final dnsRes = await dnsFuture;

      if (!mounted) return;
      setState(() {
        _isSuperAdmin = isSuper;
        if (orgsRes is Map && orgsRes['items'] is List) {
          _orgs = orgsRes['items'] as List;
        } else if (orgsRes is List) {
          _orgs = orgsRes;
        } else {
          _orgs = [];
        }
        _plans = plansRes is List ? plansRes : [];
        _permGroups = (catRes is Map && catRes['groups'] is List)
            ? catRes['groups'] as List
            : [];
        _dnsInfo = dnsRes is Map ? Map<String, dynamic>.from(dnsRes) : null;
        if (_orgs.isNotEmpty) {
          final currentId = HierarchyAdapter.asInt(_selectedOrg?['id']);
          final match = _orgs
              .whereType<Map>()
              .where((o) => HierarchyAdapter.asInt(o['id']) == currentId);
          _selectedOrg = Map<String, dynamic>.from(
            match.isNotEmpty ? match.first : _orgs.first as Map,
          );
        } else {
          _selectedOrg = null;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _openOnboardingWizard() async {
    final nameCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final ownerNameCtrl = TextEditingController();
    final ownerEmailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final boardCtrl = TextEditingController();
    final trialCtrl = TextEditingController(text: '14');
    final hoursCtrl = TextEditingController(text: '48');
    String instType = 'k12_school';
    int? selectedPlanId =
        _plans.isNotEmpty ? HierarchyAdapter.asInt(_plans.first['id']) : null;
    bool sendInvite = true;
    bool saving = false;
    String? formError;

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => EduFlowFormSheet(
          title: 'Onboard New Tenant Institution',
          subtitle:
              'Tier 1 provisioning for Schools, Colleges, Universities & Coaching Centers',
          icon: Icons.domain_add_rounded,
          iconColor: TierPalette.platformCyan,
          error: formError,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  prefixIcon: EduFlowIcon(Icons.domain_rounded),
                  labelText: 'Institution Name *',
                  hintText: 'e.g. Greenwood International',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subCtrl,
                decoration: const InputDecoration(
                  prefixIcon: EduFlowIcon(Icons.dns_rounded),
                  labelText: 'Subdomain Slug *',
                  hintText: 'e.g. greenwood',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: instType,
                isExpanded: true,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.domain_rounded),
                    labelText: 'Institution Category'),
                items: const [
                  DropdownMenuItem(
                      value: 'k12_school', child: Text('K-12 School / Chain')),
                  DropdownMenuItem(value: 'college', child: Text('College')),
                  DropdownMenuItem(
                      value: 'university', child: Text('University')),
                  DropdownMenuItem(
                      value: 'institute',
                      child: Text('Coaching / Training Center')),
                ],
                onChanged: (v) =>
                    setModalState(() => instType = v ?? 'k12_school'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ownerNameCtrl,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.person_outline_rounded),
                    labelText: 'Owner / Trustee Name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ownerEmailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.mail_outline_rounded),
                    labelText: 'Owner Email *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.phone_outlined),
                    labelText: 'Phone'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: boardCtrl,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.school_rounded),
                    labelText: 'Board / Affiliation'),
              ),
              const SizedBox(height: 12),
              if (_plans.isNotEmpty)
                EduFlowSearchSelect<int>(
                  value: selectedPlanId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      prefixIcon: EduFlowIcon(Icons.credit_card_rounded),
                      labelText: 'Subscription Plan'),
                  items: _plans
                      .map((p) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(p['id']),
                            child: Text('${p['name']}'),
                          ))
                      .toList(),
                  onChanged: (v) => setModalState(() => selectedPlanId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: trialCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.calendar_today_rounded),
                    labelText: 'Trial Days'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: hoursCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    prefixIcon: EduFlowIcon(Icons.access_time_rounded),
                    labelText: 'Invite Valid (hrs)'),
              ),
              const SizedBox(height: 12),
              EduFlowSpringSwitchTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Email owner setup invite link',
                    style: TextStyle(fontSize: 13)),
                value: sendInvite,
                onChanged: (v) => setModalState(() => sendInvite = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().length < 2 ||
                          subCtrl.text.trim().isEmpty ||
                          ownerNameCtrl.text.trim().length < 2 ||
                          ownerEmailCtrl.text.trim().isEmpty) {
                        setModalState(() =>
                            formError = 'Please complete all required fields.');
                        return;
                      }
                      setModalState(() {
                        saving = true;
                        formError = null;
                      });
                      try {
                        await ApiService().post('/platform/organizations', {
                          'school_name': nameCtrl.text.trim(),
                          'subdomain': subCtrl.text.trim().toLowerCase(),
                          'institution_type': instType,
                          'owner_name': ownerNameCtrl.text.trim(),
                          'owner_email': ownerEmailCtrl.text.trim(),
                          if (phoneCtrl.text.trim().isNotEmpty)
                            'phone': phoneCtrl.text.trim(),
                          if (boardCtrl.text.trim().isNotEmpty)
                            'board_affiliation': boardCtrl.text.trim(),
                          'plan_id': selectedPlanId ?? 1,
                          'trial_days':
                              int.tryParse(trialCtrl.text.trim()) ?? 14,
                          'send_invite_email': sendInvite,
                          'invite_valid_hours':
                              int.tryParse(hoursCtrl.text.trim()) ?? 48,
                        });
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        EduFlowToast.showSuccess(
                            context, 'Tenant institution provisioned.');
                        _loadAll();
                      } catch (e) {
                        setModalState(() {
                          saving = false;
                          formError = friendlyError(e);
                        });
                      }
                    },
              child: Text(saving ? 'Provisioning...' : 'Provision Tenant'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleTenantActive(Map<String, dynamic> org) async {
    final active = org['is_active'] == true;
    final confirmed = await confirmDelete(
      context,
      title: active ? 'Suspend tenant?' : 'Reactivate tenant?',
      message: active
          ? 'Suspending ${org['name']} blocks user sign-in while preserving all data.'
          : 'Reactivate ${org['name']} to restore campus access?',
      confirmLabel: active ? 'Suspend' : 'Reactivate',
    );
    if (!confirmed) return;

    try {
      final action = active ? 'suspend' : 'reactivate';
      await ApiService().post('/platform/organizations/${org['id']}/$action');
      if (!mounted) return;
      EduFlowToast.showSuccess(
        context,
        active ? 'Tenant suspended.' : 'Tenant reactivated.',
      );
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _resendInvite(Map<String, dynamic> org) async {
    try {
      await ApiService().post(
        '/platform/organizations/${org['id']}/invite',
        {'invite_valid_hours': 48},
      );
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Owner invite link re-sent.');
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  String _categoryBucket(dynamic rawType) {
    final t = (rawType ?? 'k12_school').toString().toLowerCase().trim();
    if (t == 'college') return 'Colleges';
    if (t == 'university') return 'Universities';
    if (t == 'institute' || t == 'coaching_center') return 'Coaching Centers';
    return 'Schools';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width >= 1024;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: const Text('Platform Governance',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Refresh governance data',
            icon: const EduFlowIcon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
      ),
      floatingActionButton: _isSuperAdmin
          ? EduFlowAdaptiveFab(
              onPressed: _openOnboardingWizard,
              icon: const EduFlowIcon(Icons.add_business_rounded),
              label: const Text('Onboard tenant'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    isDesktop ? 24 : 18,
                    18,
                    isDesktop ? 24 : 18,
                    AppShell.floatingFabPadding(context,
                        hasFab: _isSuperAdmin)),
                child: _isSuperAdmin
                    ? _buildSuperAdminConsole(auth, isDark, isDesktop)
                    : _buildTenantScopeView(auth, isDark),
              ),
            ),
    );
  }

  Widget _buildSuperAdminConsole(
      AuthProvider auth, bool isDark, bool isDesktop) {
    final filtered = _orgs.where((raw) {
      if (raw is! Map) return false;
      final active = raw['is_active'] == true;
      if (_statusFilter == 'Active' && !active) return false;
      if (_statusFilter == 'Suspended' && active) return false;
      final bucket = _categoryBucket(raw['institution_type']);
      if (_categoryFilter != 'All' && bucket != _categoryFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final hay =
            '${raw['name'] ?? ''} ${raw['slug'] ?? ''} ${raw['email'] ?? ''}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final activeCount =
        _orgs.where((o) => o is Map && o['is_active'] == true).length;
    final suspendedCount = _orgs.length - activeCount;
    var totalUsers = 0;
    final catCounts = <String, int>{
      'Schools': 0,
      'Colleges': 0,
      'Universities': 0,
      'Coaching Centers': 0,
    };
    for (final o in _orgs) {
      if (o is Map) {
        final b = _categoryBucket(o['institution_type']);
        catCounts[b] = (catCounts[b] ?? 0) + 1;
        if (o['user_counts'] is Map) {
          for (final v in (o['user_counts'] as Map).values) {
            totalUsers += HierarchyAdapter.asInt(v) ?? 0;
          }
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headerBanner(
          title: 'Tier 1 · Platform Level Governance',
          subtitle:
              'Manage institutions, subscriptions and access across the platform.',
          badge: 'MULTIPLE SUPER ADMINS',
          color: TierPalette.platformCyan,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _bannerPill(
                Icons.verified_user_rounded,
                'Overseer: ${auth.user?.fullName ?? 'Platform Admin'}',
              ),
              _bannerPill(
                Icons.shield_rounded,
                'Cross-Tenant Isolation Enforced',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        EduFlowCard(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final columns = constraints.maxWidth >= 640 && scale <= 1.3
                ? 4
                : constraints.maxWidth >= 250 && scale <= 1.35
                    ? 2
                    : 1;
            const gap = 12.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                _metric(Icons.domain_rounded, '${_orgs.length}',
                    'Total institutions', width),
                _metric(Icons.verified_rounded, '$activeCount',
                    'Active tenants', width),
                _metric(Icons.pause_circle_outline_rounded, '$suspendedCount',
                    'Suspended', width),
                _metric(Icons.people_outline_rounded, '$totalUsers',
                    'Global accounts', width),
              ],
            );
          }),
        ),
        const SizedBox(height: 14),
        _buildCategoryDistributionCard(catCounts, isDark),
        const SizedBox(height: 16),
        _sectionHeading(Icons.domain_rounded, 'Institutions',
            '${filtered.length} matching tenants'),
        const SizedBox(height: 8),
        RoundedExpandableSearch(
            key: const ValueKey('tenant-search'),
            initiallyExpanded: true,
            hintText: 'Name, slug or owner email',
            tooltip: 'Search tenants',
            onChanged: (v) => setState(() {
                  _search = v.trim();
                  _page = 0;
                })),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            EduFlowFilterMenu<String>(
              prefix: 'Status',
              items: const ['All', 'Active', 'Suspended'],
              selectedItem: _statusFilter,
              labelBuilder: (s) => s,
              onSelected: (v) => setState(() {
                _statusFilter = v;
                _page = 0;
              }),
            ),
            EduFlowFilterMenu<String>(
              prefix: 'Institution',
              items: const [
                'All',
                'Schools',
                'Colleges',
                'Universities',
                'Coaching Centers',
              ],
              selectedItem: _categoryFilter,
              labelBuilder: (s) => s,
              onSelected: (v) => setState(() {
                _categoryFilter = v;
                _page = 0;
              }),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (isDesktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: _buildTenantList(filtered, isDark, selectable: true),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: _buildTenantInspectorPane(isDark),
              ),
            ],
          )
        else
          _buildTenantList(filtered, isDark, selectable: false),
        const SizedBox(height: 20),
        _plansAndCatalogSection(isDark),
      ],
    );
  }

  Widget _buildCategoryDistributionCard(
      Map<String, int> catCounts, bool isDark) {
    final total = _orgs.isEmpty ? 1 : _orgs.length;
    final palette = <String, Color>{
      'Schools': TierPalette.orgTeal,
      'Colleges': AppConstants.primaryIndigo,
      'Universities': const Color(0xFF2867B2),
      'Coaching Centers': TierPalette.facultyAmber,
    };

    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Global Tenant Portfolio Mix',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
              Text(
                '${_orgs.length} provisioned',
                style: TierPalette.tabular(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: TierPalette.textSecondary(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_orgs.isEmpty) ...[
            Container(
                height: 8,
                decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6))),
            const SizedBox(height: 8),
            Text('No provisioned tenants in the loaded portfolio.',
                style: TextStyle(
                    fontSize: 12, color: TierPalette.textSecondary(isDark))),
          ] else
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(
                children: catCounts.entries.map((entry) {
                  final count = entry.value;
                  if (count == 0 && _orgs.isNotEmpty) {
                    return const SizedBox.shrink();
                  }
                  final flex = _orgs.isEmpty ? 1 : count;
                  return Expanded(
                    flex: flex > 0 ? flex : 1,
                    child: Container(
                      height: 10,
                      color: palette[entry.key] ?? TierPalette.platformCyan,
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: catCounts.entries.map((entry) {
              final c = palette[entry.key] ?? TierPalette.platformCyan;
              final pct = ((entry.value / total) * 100).round();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(
                    '${entry.key}: ${entry.value} ($pct%)',
                    style: TierPalette.tabular(
                      TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  )),
                ],
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTenantList(
    List<dynamic> filtered,
    bool isDark, {
    required bool selectable,
  }) {
    if (filtered.isEmpty) {
      return const EduFlowCard(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('No tenant organizations match the filter.'),
          ),
        ),
      );
    }

    final page = _page.clamp(0, (filtered.length - 1) ~/ _pageSize);
    final visible = filtered.skip(page * _pageSize).take(_pageSize).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: visible.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final org = Map<String, dynamic>.from(visible[i] as Map);
            final active = org['is_active'] == true;
            final isSelected = selectable &&
                HierarchyAdapter.asInt(_selectedOrg?['id']) ==
                    HierarchyAdapter.asInt(org['id']);
            final counts = org['user_counts'] is Map
                ? (org['user_counts'] as Map)
                    .entries
                    .map((e) => '${e.value} ${e.key}')
                    .join(' · ')
                : '0 users';

            return GestureDetector(
              onTap: selectable
                  ? () => setState(() => _selectedOrg = org)
                  : () => _openTenantDetails(org),
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: TierPalette.surfaceCard(isDark),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSelected
                        ? TierPalette.platformCyan
                        : TierPalette.hairlineBorder(isDark),
                    width: isSelected ? 1.8 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldIcon(Icons.domain_rounded),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${org['name'] ?? 'Institution'}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: TierPalette.textPrimary(isDark),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${org['slug']}.${AppConstants.baseDomain} · ${TierPalette.institutionCategoryTitle(org['institution_type']?.toString())}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark),
                                ),
                              ),
                              const SizedBox(height: 6),
                              active
                                  ? EduFlowStatusBadge.active(
                                      label: 'ACTIVE', showArrow: false)
                                  : EduFlowStatusBadge.pending(
                                      label: 'SUSPENDED', showArrow: false),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        const EduFlowIcon(Icons.chevron_right_rounded,
                            size: 20),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Plan: ${org['plan'] ?? 'Trial'} (${org['subscription_status'] ?? 'trial'}) · $counts',
                      style: TextStyle(
                        fontSize: 12,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _toggleTenantActive(org),
                          icon: EduFlowIcon(
                            active
                                ? Icons.block_rounded
                                : Icons.play_arrow_rounded,
                            size: 16,
                          ),
                          label: Text(active ? 'Suspend' : 'Reactivate'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _resendInvite(org),
                          icon: const EduFlowIcon(Icons.mail_outline_rounded,
                              size: 16),
                          label: const Text('Resend Invite'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (filtered.length > _pageSize || _pageSize != 10) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: EduFlowPaginator(
              totalItems: filtered.length,
              page: page,
              pageSize: _pageSize,
              onPageChanged: (value) => setState(() => _page = value),
              onPageSizeChanged: (value) => setState(() {
                _pageSize = value;
                _page = 0;
              }),
            ),
          ),
        ],
      ],
    );
  }

  void _openTenantDetails(Map<String, dynamic> org) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) {
      final dark = Theme.of(ctx).brightness == Brightness.dark;
      return Scaffold(
        appBar: AppBar(
          leading: const EduFlowBackButton(),
          title: const Text('Institution details'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildTenantInspectorPane(dark, details: org, showActions: false)
          ],
        ),
      );
    }));
  }

  Widget _buildTenantInspectorPane(bool isDark,
      {Map<String, dynamic>? details, bool showActions = true}) {
    final org = details ?? _selectedOrg;
    if (org == null) {
      return const EduFlowCard(
        child: Text(
            'Select any tenant institution on the left to inspect its security boundary and headcount metrics.'),
      );
    }

    final active = org['is_active'] == true;
    final counts = org['user_counts'] is Map
        ? Map<String, dynamic>.from(org['user_counts'] as Map)
        : <String, dynamic>{};

    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TierPalette.softTint(TierPalette.platformCyan, isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const EduFlowIcon(Icons.security_rounded,
                    color: TierPalette.platformCyan, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${org['name'] ?? 'Tenant'}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                    Text(
                      'Tenant Telemetry & Governance Inspector',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: TierPalette.hairlineBorder(isDark)),
          const SizedBox(height: 10),
          _scopeRow('Tenant ID', '#${org['id'] ?? '-'}', isDark),
          _scopeRow(
              'Subdomain', '${org['slug']}.${AppConstants.baseDomain}', isDark),
          _scopeRow(
            'Category',
            TierPalette.institutionCategoryTitle(
                org['institution_type']?.toString()),
            isDark,
          ),
          _scopeRow(
            'Subscription Plan',
            '${org['plan'] ?? 'Trial'} · ${(org['subscription_status'] ?? 'trial').toString().toUpperCase()}',
            isDark,
          ),
          _scopeRow(
            'Lifecycle State',
            active ? 'ACTIVE (Access Enabled)' : 'SUSPENDED (Locked)',
            isDark,
          ),
          if (org['email'] != null && org['email'].toString().isNotEmpty)
            _scopeRow('Primary Contact', '${org['email']}', isDark),
          if (counts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Role Account Distribution',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: TierPalette.textPrimary(isDark),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: counts.entries
                  .map(
                    (e) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: TierPalette.subtleSurface(isDark),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: TierPalette.hairlineBorder(isDark)),
                      ),
                      child: Text(
                        '${e.key}: ${e.value}',
                        style: TierPalette.tabular(
                          TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (showActions) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _toggleTenantActive(org),
                  icon: EduFlowIcon(
                    active ? Icons.block_rounded : Icons.play_arrow_rounded,
                    size: 16,
                  ),
                  label: Text(active ? 'Suspend Tenant' : 'Reactivate Tenant'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _resendInvite(org),
                  icon: const EduFlowIcon(Icons.mail_outline_rounded, size: 16),
                  label: const Text('Dispatch Setup Invite'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTenantScopeView(AuthProvider auth, bool isDark) {
    final org = auth.org;
    final dnsVerified = _dnsInfo?['dns_verified'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headerBanner(
          title: 'Tenant Scope Active · Tier 1 Governance',
          subtitle: _error ??
              'Your institution’s access boundary, domain and subscription details.',
          badge: 'TENANT SECURITY SCOPE',
          color: TierPalette.orgTeal,
          trailing: _bannerPill(
            dnsVerified ? Icons.verified_rounded : Icons.dns_rounded,
            dnsVerified ? 'Custom DNS Verified' : 'Subdomain Tenant Routing',
          ),
        ),
        const SizedBox(height: 16),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeading(Icons.security_rounded,
                  'Active Institution Boundary', 'Read-only details'),
              const SizedBox(height: 10),
              _scopeRow('Organization', org?.name ?? 'Demo Preview Workspace',
                  isDark),
              _scopeRow(
                'Category',
                TierPalette.institutionCategoryTitle(org?.institutionType),
                isDark,
              ),
              _scopeRow(
                'Tenant Host',
                org != null
                    ? '${org.slug}.${AppConstants.baseDomain}'
                    : AppConstants.baseDomain,
                isDark,
              ),
              _scopeRow(
                'Custom DNS',
                _dnsInfo?['custom_domain']?.toString() ??
                    org?.customDomain ??
                    'Not configured',
                isDark,
              ),
              _scopeRow(
                'Plan & Status',
                '${org?.planName ?? 'Academy'} (${(org?.subscriptionStatus ?? 'trial').toUpperCase()})',
                isDark,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _plansAndCatalogSection(isDark),
      ],
    );
  }

  Widget _plansAndCatalogSection(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_plans.isNotEmpty) ...[
          _sectionHeading(Icons.credit_card_rounded,
              'Subscription Plan Catalog', '${_plans.length} available plans'),
          const SizedBox(height: 10),
          EduFlowCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < _plans.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _scopeRow(
                    '${_plans[i]['name']}',
                    '${_plans[i]['currency'] ?? 'INR'} ${_plans[i]['monthly_price'] ?? 0} / mo',
                    isDark,
                    icon: Icons.credit_card_rounded),
              ],
            ]),
          ),
          const SizedBox(height: 18),
        ],
        if (_permGroups.isNotEmpty) ...[
          Text(
            'Platform RBAC Permission Matrix (${_permGroups.length} Modules)',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15.5,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Expand any module to audit granular capability keys enforced across roles.',
            style: TextStyle(
              fontSize: 12,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 10),
          ..._permGroups.map((g) {
            final perms =
                g['permissions'] is List ? g['permissions'] as List : const [];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 6),
                  childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: TierPalette.softTint(
                          Theme.of(context).colorScheme.primary, isDark),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: EduFlowIcon(Icons.key_rounded,
                        size: 16, color: Theme.of(context).colorScheme.primary),
                  ),
                  title: Text(
                    '${g['label'] ?? g['module'] ?? 'Module'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: TierPalette.textPrimary(isDark),
                    ),
                  ),
                  subtitle: Text(
                    '${perms.length} granular permissions',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: TierPalette.textSecondary(isDark),
                    ),
                  ),
                  children: [
                    for (var i = 0; i < perms.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _scopeRow(
                        perms[i] is Map
                            ? '${perms[i]['label'] ?? perms[i]['key']}'
                            : '${perms[i]}',
                        perms[i] is Map ? '${perms[i]['key'] ?? ''}' : '',
                        isDark,
                        icon: Icons.key_rounded,
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _bannerPill(IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          EduFlowIcon(icon, size: 13, color: scheme.primary),
          const SizedBox(width: 6),
          Flexible(
              child: Text(
            label,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          )),
        ],
      ),
    );
  }

  Widget _headerBanner({
    required String title,
    required String subtitle,
    required String badge,
    required Color color,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: scheme.primary,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(height: 12),
            trailing,
          ],
        ],
      ),
    );
  }

  Widget _fieldIcon(IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: EduFlowIcon(icon, size: 20, color: scheme.primary),
    );
  }

  Widget _sectionHeading(IconData icon, String title, String subtitle) {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      _fieldIcon(icon),
      const SizedBox(width: 10),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface)),
        Text(subtitle,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ])),
    ]);
  }

  Widget _metric(IconData icon, String value, String label, double width) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldIcon(icon),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface)),
            Text(label,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ],
        ));
  }

  Widget _scopeRow(String k, String v, bool isDark, {IconData? icon}) {
    final fieldIcon = icon ??
        switch (k) {
          'Tenant ID' => Icons.badge_rounded,
          'Subdomain' || 'Tenant Host' || 'Custom DNS' => Icons.dns_rounded,
          'Category' || 'Organization' => Icons.domain_rounded,
          'Subscription Plan' || 'Plan & Status' => Icons.credit_card_rounded,
          'Lifecycle State' => Icons.verified_user_rounded,
          'Primary Contact' => Icons.mail_outline_rounded,
          _ => Icons.info_outline_rounded,
        };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldIcon(fieldIcon),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k,
                  style: TextStyle(
                      fontSize: 12, color: TierPalette.textSecondary(isDark))),
              if (v.isNotEmpty)
                Text(v,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: TierPalette.textPrimary(isDark))),
            ],
          )),
        ],
      ),
    );
  }
}
