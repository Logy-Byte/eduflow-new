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
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/tier_architecture_widgets.dart';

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
          final match = _orgs.whereType<Map>().where(
              (o) => HierarchyAdapter.asInt(o['id']) == currentId);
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
                  labelText: 'Institution Name *',
                  hintText: 'e.g. Greenwood International',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subCtrl,
                decoration: const InputDecoration(
                  labelText: 'Subdomain Slug *',
                  hintText: 'e.g. greenwood',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: instType,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Institution Category'),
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
                decoration:
                    const InputDecoration(labelText: 'Owner / Trustee Name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ownerEmailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Owner Email *'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: phoneCtrl,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: boardCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Board / Affil.'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_plans.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: selectedPlanId,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Subscription Plan'),
                  items: _plans
                      .map((p) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(p['id']),
                            child: Text('${p['name']}'),
                          ))
                      .toList(),
                  onChanged: (v) => setModalState(() => selectedPlanId = v),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: trialCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Trial Days'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: hoursCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Invite Valid (hrs)'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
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
        title: const Text('Platform Governance',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Refresh governance data',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
      ),
      floatingActionButton: _isSuperAdmin
          ? FloatingActionButton.extended(
              onPressed: _openOnboardingWizard,
              icon: const Icon(Icons.add_business_rounded),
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
                    isDesktop ? 24 : 18, 18, isDesktop ? 24 : 18, 84),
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
              'Multiple Super Admins • Global Platform Owners & System Overseers for multi-tenant provisioning, subscriptions & security',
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
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisExtent: 120,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          children: [
            BentoKpiTile(
              icon: Icons.domain_rounded,
              iconColor: TierPalette.platformCyan,
              value: '${_orgs.length}',
              label: 'Total Institutions',
              badge: 'Tenants',
            ),
            BentoKpiTile(
              icon: Icons.verified_rounded,
              iconColor: const Color(0xFF10B981),
              value: '$activeCount',
              label: 'Active Tenants',
              badge: 'Live',
            ),
            BentoKpiTile(
              icon: Icons.pause_circle_outline_rounded,
              iconColor: const Color(0xFFF59E0B),
              value: '$suspendedCount',
              label: 'Suspended',
              badge: 'Lifecycle',
            ),
            BentoKpiTile(
              icon: Icons.people_outline_rounded,
              iconColor: AppConstants.primaryIndigo,
              value: '$totalUsers',
              label: 'Global Accounts',
              badge: '${_plans.length} Plans',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _buildCategoryDistributionCard(catCounts, isDark),
        const SizedBox(height: 16),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Filter tenants by name, slug or owner email...',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (v) => setState(() => _search = v.trim()),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            EduFlowFilterTabs<String>(
              items: const ['All', 'Active', 'Suspended'],
              selectedItem: _statusFilter,
              labelBuilder: (s) => s,
              onSelected: (v) => setState(() => _statusFilter = v),
            ),
            EduFlowFilterTabs<String>(
              items: const [
                'All',
                'Schools',
                'Colleges',
                'Universities',
                'Coaching Centers',
              ],
              selectedItem: _categoryFilter,
              labelBuilder: (s) => s,
              onSelected: (v) => setState(() => _categoryFilter = v),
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
      'Universities': const Color(0xFF7C3AED),
      'Coaching Centers': TierPalette.facultyAmber,
    };

    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  Text(
                    '${entry.key}: ${entry.value} ($pct%)',
                    style: TierPalette.tabular(
                      TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ),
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

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final org = Map<String, dynamic>.from(filtered[i] as Map);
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
              : null,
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
                  children: [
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
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${org['slug']}.${AppConstants.baseDomain} · ${TierPalette.institutionCategoryTitle(org['institution_type']?.toString())}',
                            style: TextStyle(
                              fontSize: 12,
                              color: TierPalette.textSecondary(isDark),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    active
                        ? EduFlowStatusBadge.active(
                            label: 'ACTIVE', showArrow: false)
                        : EduFlowStatusBadge.pending(
                            label: 'SUSPENDED', showArrow: false),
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
                      icon: Icon(
                        active
                            ? Icons.block_rounded
                            : Icons.play_arrow_rounded,
                        size: 16,
                      ),
                      label: Text(active ? 'Suspend' : 'Reactivate'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _resendInvite(org),
                      icon: const Icon(Icons.mail_outline_rounded, size: 16),
                      label: const Text('Resend Invite'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTenantInspectorPane(bool isDark) {
    final org = _selectedOrg;
    if (org == null) {
      return const EduFlowCard(
        child: Text('Select any tenant institution on the left to inspect its security boundary and headcount metrics.'),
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
                child: const Icon(Icons.security_rounded,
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
          _scopeRow('Subdomain', '${org['slug']}.${AppConstants.baseDomain}',
              isDark),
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
                        border:
                            Border.all(color: TierPalette.hairlineBorder(isDark)),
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
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _toggleTenantActive(org),
                icon: Icon(
                  active ? Icons.block_rounded : Icons.play_arrow_rounded,
                  size: 16,
                ),
                label: Text(active ? 'Suspend Tenant' : 'Reactivate Tenant'),
              ),
              OutlinedButton.icon(
                onPressed: () => _resendInvite(org),
                icon: const Icon(Icons.mail_outline_rounded, size: 16),
                label: const Text('Dispatch Setup Invite'),
              ),
            ],
          ),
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
              'Global cross-tenant provisioning belongs to Multiple Super Admins. Below is your active institution security boundary, DNS verification, plan tier & RBAC matrix.',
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
              Text(
                'Active Institution Boundary',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.5,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 10),
              _scopeRow('Organization',
                  org?.name ?? 'Demo Preview Workspace', isDark),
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
          Text(
            'Subscription Plan Catalog',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15.5,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _plans.map((p) {
              return SizedBox(
                width: 240,
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p['name']}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: TierPalette.textPrimary(isDark),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p['currency'] ?? 'INR'} ${p['monthly_price'] ?? 0} / mo',
                        style: TierPalette.tabular(
                          const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppConstants.primaryIndigo,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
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
            final perms = g['permissions'] is List
                ? g['permissions'] as List
                : const [];
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                          AppConstants.primaryIndigo, isDark),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.key_rounded,
                        size: 16, color: AppConstants.primaryIndigo),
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
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: perms.map((p) {
                          final label = p is Map
                              ? '${p['label'] ?? p['key']}'
                              : '$p';
                          final keyStr = p is Map ? '${p['key'] ?? ''}' : '';
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: TierPalette.subtleSurface(isDark),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: TierPalette.hairlineBorder(isDark),
                              ),
                            ),
                            child: Text(
                              keyStr.isNotEmpty ? '$label ($keyStr)' : label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [TierPalette.platformSlate, AppConstants.darken(color, 0.1)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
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

  Widget _scopeRow(String k, String v, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 12.5, color: TierPalette.textSecondary(isDark))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: TierPalette.textPrimary(isDark),
              ),
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
