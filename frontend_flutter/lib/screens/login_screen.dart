import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/eduflow_form_sheet.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_logo.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_toast.dart';

class LoginScreen extends StatefulWidget {
  final bool startAtForm;
  final ({String email, String password})? previewCredentials;

  const LoginScreen(
      {super.key, this.startAtForm = false, this.previewCredentials});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _showForm = false;

  // Sign In controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _slugController = TextEditingController();
  bool _obscurePassword = true;

  // Register controllers
  final _regSchoolNameController = TextEditingController();
  final _regAdminNameController = TextEditingController();
  final _regEmailController = TextEditingController();
  final _regPasswordController = TextEditingController();
  final _regSubdomainController = TextEditingController();
  final _regCustomDomainController = TextEditingController();
  final _regBoardController = TextEditingController();
  bool _obscureRegPassword = true;
  bool _showCustomDnsField = false;
  bool _checkingSubdomain = false;
  bool? _subdomainAvailable;
  String? _subdomainStatusText;
  String _selectedInstitutionType = 'k12_school';

  final List<Map<String, String>> _institutionTypes = [
    {'value': 'k12_school', 'label': 'K-12 School'},
    {'value': 'college', 'label': 'College & Higher Ed'},
    {'value': 'university', 'label': 'University'},
    {'value': 'coaching_center', 'label': 'Coaching / Test-Prep Center'},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _showForm = widget.startAtForm || AppConstants.isTenantScopedDomain;
    if (AppConstants.isTenantScopedDomain) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<AuthProvider>().loadTenantContext();
        }
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _slugController.dispose();
    _regSchoolNameController.dispose();
    _regAdminNameController.dispose();
    _regEmailController.dispose();
    _regPasswordController.dispose();
    _regSubdomainController.dispose();
    _regCustomDomainController.dispose();
    _regBoardController.dispose();
    super.dispose();
  }

  void _submitLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final slug =
        AppConstants.isTenantScopedDomain ? '' : _slugController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      EduFlowToast.showError(
        context,
        'Please enter your email and password.',
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final success =
        await auth.login(email, password, slug.isNotEmpty ? slug : null);
    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else if (!success && mounted) {
      EduFlowToast.showError(
        context,
        auth.errorMessage ?? 'Login failed. Please check your credentials.',
      );
    }
  }

  Future<void> _openFindSchoolDialog() async {
    final queryCtrl = TextEditingController(text: _emailController.text.trim());
    List<Map<String, dynamic>> matches = [];
    bool searching = false;
    String? errMsg;
    final auth = context.read<AuthProvider>();

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Find Your Institution',
          icon: Icons.search_rounded,
          body: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: queryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Email, Subdomain, or Custom Domain',
                    hintText: 'e.g. parent@school.edu or greenwood',
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: searching
                      ? null
                      : () async {
                          final q = queryCtrl.text.trim();
                          if (q.length < 2) return;
                          setModal(() {
                            searching = true;
                            errMsg = null;
                          });
                          try {
                            final list = await auth.findSchools(q);
                            setModal(() {
                              matches = list;
                              searching = false;
                              if (list.isEmpty) {
                                errMsg = 'No matching institution found.';
                              }
                            });
                          } catch (_) {
                            setModal(() {
                              searching = false;
                              errMsg =
                                  'Could not look up institutions right now.';
                            });
                          }
                        },
                  icon: const EduFlowIcon(Icons.search_rounded, size: 18),
                  label: Text(searching ? 'Searching...' : 'Find School'),
                ),
                if (errMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(errMsg!,
                      style:
                          const TextStyle(color: Colors.red, fontSize: 12.5)),
                ],
                if (matches.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...matches.map((m) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const EduFlowIcon(Icons.school_outlined),
                        title: Text('${m['name'] ?? ''}'),
                        subtitle: Text(
                          '${m['custom_domain'] ?? '${m['slug']}.${AppConstants.baseDomain}'}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Text('Select',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        onTap: () {
                          setState(() {
                            _slugController.text = '${m['slug'] ?? ''}';
                          });
                          Navigator.pop(ctx);
                        },
                      )),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkSubdomainAvailability() async {
    final raw = _regSubdomainController.text.trim().toLowerCase();
    if (raw.isEmpty) {
      setState(() {
        _subdomainAvailable = null;
        _subdomainStatusText = null;
      });
      return;
    }
    setState(() {
      _checkingSubdomain = true;
      _subdomainStatusText = null;
    });
    try {
      final res = await context.read<AuthProvider>().checkSubdomain(raw);
      if (!mounted) return;
      final available = res['available'] == true;
      setState(() {
        _checkingSubdomain = false;
        _subdomainAvailable = available;
        _subdomainStatusText = available
            ? 'Available: ${res['host'] ?? '$raw.${AppConstants.baseDomain}'}'
            : (res['reason']?.toString() ?? 'Subdomain unavailable');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingSubdomain = false;
        _subdomainAvailable = null;
        _subdomainStatusText = 'Could not check availability right now.';
      });
    }
  }

  void _submitRegister() async {
    final schoolName = _regSchoolNameController.text.trim();
    final adminName = _regAdminNameController.text.trim();
    final email = _regEmailController.text.trim();
    final password = _regPasswordController.text.trim();
    final desiredSubdomain = _regSubdomainController.text.trim().toLowerCase();
    final customDomain = _regCustomDomainController.text.trim().toLowerCase();

    if (schoolName.isEmpty ||
        adminName.isEmpty ||
        email.isEmpty ||
        password.isEmpty) {
      EduFlowToast.showError(
        context,
        'Please fill in all required registration fields.',
      );
      return;
    }

    if (password.length < 6) {
      EduFlowToast.showError(
        context,
        'Password must be at least 6 characters.',
      );
      return;
    }

    if (desiredSubdomain.isNotEmpty &&
        (!RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,46}[a-z0-9])?$')
                .hasMatch(desiredSubdomain) ||
            desiredSubdomain.contains('--'))) {
      EduFlowToast.showError(
        context,
        'Subdomain may use lowercase letters, numbers, and single hyphens only.',
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final success = await auth.registerSchool(
      schoolName: schoolName,
      adminName: adminName,
      email: email,
      password: password,
      desiredSubdomain: desiredSubdomain.isNotEmpty ? desiredSubdomain : null,
      customDomain: customDomain.isNotEmpty ? customDomain : null,
      institutionType: _selectedInstitutionType,
      boardAffiliation: _regBoardController.text.trim().isEmpty
          ? null
          : _regBoardController.text.trim(),
    );

    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else if (success && mounted && customDomain.isNotEmpty) {
      EduFlowToast.showSuccess(
        context,
        'Institution registered! Verify DNS records for $customDomain in Settings.',
      );
    } else if (!success && mounted) {
      EduFlowToast.showError(
        context,
        auth.errorMessage ?? 'Institution registration failed.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: Center(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: (_showForm || auth.sessionNotice != null)
                ? _buildFormCard(auth, isDark)
                : _buildWelcomeView(auth, isDark),
          ),
        ),
      ),
    );
  }

  /// Exact Welcome / Onboarding Screen from the Figma Mockup (1st phone in image)
  Widget _buildWelcomeView(AuthProvider auth, bool isDark) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 3D School Building Graphic
        const SchoolBuildingIllustration(size: 190),
        const SizedBox(height: 28),

        // EduFlow Book Logo Mark
        const EduFlowLogo(size: 56),
        const SizedBox(height: 14),

        // App Name
        Text(
          'EduFlow',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : const Color(0xFF152238),
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Smart School Management',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 36),

        // Welcome Tagline
        Text(
          'Welcome to EduFlow',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF152238),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          "Let's build a better learning\nexperience together",
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF94A3B8),
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 36),

        // "Get Started ->" Gradient Pill Button
        EduFlowPillButton(
          label: 'Get Started  ›',
          isFullWidth: true,
          height: 52,
          onPressed: () => setState(() => _showForm = true),
        ),
        const SizedBox(height: 14),

        // "Skip for now" / Sign In
        TextButton(
          onPressed: () => setState(() => _showForm = true),
          child: const Text(
            'Skip for now',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            ),
          ),
        ),
      ],
    );
  }

  /// Sign In / Register Card
  Widget _buildFormCard(AuthProvider auth, bool isDark) {
    final isTenantScoped = AppConstants.isTenantScopedDomain;
    final ctx = auth.tenantContext;
    final resolvedSchoolName = (ctx != null &&
            ctx['scoped'] == true &&
            (ctx['name'] ?? '').toString().isNotEmpty)
        ? ctx['name'].toString()
        : null;

    return EduFlowCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!isTenantScoped || Navigator.of(context).canPop())
                IconButton(
                  icon: const EduFlowIcon(Icons.chevron_left_rounded, size: 24),
                  onPressed: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop(false);
                    } else {
                      setState(() => _showForm = false);
                    }
                  },
                ),
              Expanded(
                child: Text(
                  isTenantScoped
                      ? (resolvedSchoolName ?? 'Sign In')
                      : 'Sign In / Register',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const EduFlowLogo(size: 28),
            ],
          ),
          const SizedBox(height: 18),

          if (!isTenantScoped) ...[
            // Tab Selector: Sign In vs Register
            Container(
              decoration: BoxDecoration(
                color: isDark ? Colors.black26 : const Color(0xFFEEF0F3),
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(4),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
                labelStyle:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                tabs: const [
                  Tab(text: 'Sign In'),
                  Tab(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Register School'))),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Tab Content Views
          if (isTenantScoped)
            _buildSignInTab(auth)
          else
            AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                return _tabController.index == 0
                    ? _buildSignInTab(auth)
                    : _buildRegisterTab(auth);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSignInTab(AuthProvider auth) {
    final isTenantScoped = AppConstants.isTenantScopedDomain;
    final detectedHost = auth.detectedTenantHost ?? AppConstants.currentWebHost;
    final ctx = auth.tenantContext;
    final isUnverifiedCustom =
        ctx != null && ctx['unverified_custom_domain'] == true;
    final resolvedSchoolName = (ctx != null &&
            ctx['scoped'] == true &&
            (ctx['name'] ?? '').toString().isNotEmpty)
        ? ctx['name'].toString()
        : null;

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.previewCredentials != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Private QA preview only. Do not enter real account credentials.'),
                  TextButton(
                    key: const ValueKey('fill-preview-credentials'),
                    onPressed: () {
                      final credentials = widget.previewCredentials!;
                      _emailController.text = credentials.email;
                      _passwordController.text = credentials.password;
                    },
                    child: const Text('Fill sample credentials'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (auth.sessionNotice != null) ...[
            Container(
              key: const Key('session-notice'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                auth.sessionNotice!,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (isTenantScoped) ...[
            Container(
              key: const Key('tenant-domain-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isUnverifiedCustom
                    ? Colors.amber.withValues(alpha: 0.14)
                    : AppConstants.primaryIndigo.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isUnverifiedCustom
                      ? Colors.amber.shade600.withValues(alpha: 0.5)
                      : AppConstants.primaryIndigo.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  EduFlowIcon(
                    isUnverifiedCustom
                        ? Icons.warning_amber_rounded
                        : Icons.verified_outlined,
                    size: 18,
                    color: isUnverifiedCustom
                        ? Colors.amber.shade800
                        : AppConstants.primaryIndigo,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          resolvedSchoolName != null
                              ? 'Institution Portal: $resolvedSchoolName'
                              : 'Institution Portal',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          isUnverifiedCustom
                              ? '$detectedHost (DNS verification pending)'
                              : detectedHost,
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            TextField(
              controller: _slugController,
              decoration: InputDecoration(
                labelText: 'Institution Subdomain (Optional)',
                hintText: 'e.g. greenwood',
                prefixIcon: const EduFlowIcon(Icons.domain_outlined, size: 20),
                suffixText: '.${AppConstants.baseDomain}',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _openFindSchoolDialog,
                icon: const EduFlowIcon(Icons.search_rounded, size: 15),
                label: const Text('Find my school',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(height: 4),
          ],
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: 'Email Address',
              hintText: 'you@institution.edu',
              prefixIcon: const EduFlowIcon(Icons.email_outlined, size: 20),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const EduFlowIcon(Icons.lock_outline, size: 20),
              suffixIcon: StudentPasswordEye(
                  hidden: _obscurePassword,
                  enabled: true,
                  toggle: () =>
                      setState(() => _obscurePassword = !_obscurePassword)),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            onSubmitted: (_) => _submitLogin(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _openForgotPasswordDialog,
              child: const Text('Forgot password?'),
            ),
          ),
          const SizedBox(height: 10),
          EduFlowPillButton(
            label: auth.isLoading ? 'Signing In...' : 'Sign In to Campus  ›',
            isFullWidth: true,
            onPressed: auth.isLoading ? null : _submitLogin,
          ),
        ],
      ),
    );
  }

  /// Sends a reset link. The server answers the same whether or not the address
  /// has an account, so the dialog says "if that address has an account".
  Future<void> _openForgotPasswordDialog() async {
    final controller =
        TextEditingController(text: _emailController.text.trim());
    var sending = false;
    await showEduFlowModal<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => EduFlowFormSheet(
          title: 'Reset your password',
          icon: Icons.lock_outline,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('We will email a link to set a new password.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email on the account',
                  prefixIcon: EduFlowIcon(Icons.mail_outline, size: 20),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: sending
                  ? null
                  : () async {
                      final email = controller.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        return;
                      }
                      setDialogState(() => sending = true);
                      try {
                        await ApiService()
                            .post('/auth/forgot-password', {'email': email});
                      } catch (_) {
                        // Same answer either way: do not reveal whether it worked.
                      }
                      if (!mounted) return;
                      Navigator.pop(dialogContext);
                      showEduFlowToast(
                        context,
                        'If that address has an account, a reset link is on its way.',
                      );
                    },
              child: Text(sending ? 'Sending...' : 'Send link'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Widget _buildRegisterTab(AuthProvider auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _regSchoolNameController,
          decoration: InputDecoration(
            labelText: 'Institution Name *',
            hintText: 'e.g. Greenwood International Academy',
            prefixIcon: const EduFlowIcon(Icons.school_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _selectedInstitutionType,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Institution Category',
            prefixIcon: const EduFlowIcon(Icons.category_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          items: _institutionTypes.map((type) {
            return DropdownMenuItem<String>(
              value: type['value'],
              child: Text(
                type['label']!,
                style: const TextStyle(fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedInstitutionType = val);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regBoardController,
          decoration: InputDecoration(
            labelText: 'Board / Affiliation (optional)',
            prefixIcon: const EduFlowIcon(Icons.verified_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regAdminNameController,
          decoration: InputDecoration(
            labelText: 'Administrator Name *',
            hintText: 'e.g. Dr. Vikramaditya Rao',
            prefixIcon: const EduFlowIcon(Icons.person_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Administrator Work Email *',
            hintText: 'admin@school.edu',
            prefixIcon: const EduFlowIcon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPasswordController,
          obscureText: _obscureRegPassword,
          decoration: InputDecoration(
            labelText: 'Password *',
            hintText: 'Min 6 characters',
            prefixIcon: const EduFlowIcon(Icons.lock_outline, size: 20),
            suffixIcon: StudentPasswordEye(
                hidden: _obscureRegPassword,
                enabled: true,
                toggle: () =>
                    setState(() => _obscureRegPassword = !_obscureRegPassword)),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regSubdomainController,
          onChanged: (_) {
            if (_subdomainAvailable != null || _subdomainStatusText != null) {
              setState(() {
                _subdomainAvailable = null;
                _subdomainStatusText = null;
              });
            }
          },
          decoration: InputDecoration(
            labelText: 'Custom Subdomain (Optional)',
            hintText: 'e.g. greenwood',
            prefixIcon: const EduFlowIcon(Icons.link, size: 20),
            suffixText: '.${AppConstants.baseDomain}',
            suffixIcon: _checkingSubdomain
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : TextButton(
                    onPressed: _checkSubdomainAvailability,
                    child: const Text('Check', style: TextStyle(fontSize: 12)),
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        if (_subdomainStatusText != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              EduFlowIcon(
                _subdomainAvailable == true
                    ? Icons.check_circle_outline
                    : _subdomainAvailable == false
                        ? Icons.error_outline
                        : Icons.info_outline,
                size: 14,
                color: _subdomainAvailable == true
                    ? Colors.green
                    : _subdomainAvailable == false
                        ? Colors.red
                        : Colors.grey,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _subdomainStatusText!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _subdomainAvailable == true
                        ? Colors.green
                        : _subdomainAvailable == false
                            ? Colors.red
                            : Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () =>
                setState(() => _showCustomDnsField = !_showCustomDnsField),
            icon: EduFlowIcon(
              _showCustomDnsField ? Icons.expand_less : Icons.dns_outlined,
              size: 16,
            ),
            label: Text(
              _showCustomDnsField
                  ? 'Hide custom domain (DNS)'
                  : 'Use your own custom domain (DNS)',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
        if (_showCustomDnsField) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _regCustomDomainController,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'Custom Domain (Optional)',
              hintText: 'e.g. portal.myschool.edu',
              helperText:
                  'You can verify CNAME & TXT DNS records in Settings after registration.',
              helperMaxLines: 2,
              prefixIcon: const EduFlowIcon(Icons.dns_outlined, size: 20),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ],
        const SizedBox(height: 20),
        EduFlowPillButton(
          label: auth.isLoading ? 'Registering...' : 'Register Institution  ›',
          isFullWidth: true,
          onPressed: auth.isLoading ? null : _submitRegister,
        ),
      ],
    );
  }
}
