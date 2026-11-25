import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_logo.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';

class LoginScreen extends StatefulWidget {
  final bool startAtForm;

  const LoginScreen({super.key, this.startAtForm = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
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
  final _regBoardController = TextEditingController();
  bool _obscureRegPassword = true;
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
    _showForm = widget.startAtForm;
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
    _regBoardController.dispose();
    super.dispose();
  }

  void _submitLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final slug = _slugController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your email and password.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final success = await auth.login(email, password, slug.isNotEmpty ? slug : null);
    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Login failed. Please check your credentials.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  void _submitRegister() async {
    final schoolName = _regSchoolNameController.text.trim();
    final adminName = _regAdminNameController.text.trim();
    final email = _regEmailController.text.trim();
    final password = _regPasswordController.text.trim();
    final desiredSubdomain = _regSubdomainController.text.trim();

    if (schoolName.isEmpty || adminName.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all required registration fields.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password must be at least 6 characters.'),
          backgroundColor: Colors.red,
        ),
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
      institutionType: _selectedInstitutionType,
      boardAffiliation: _regBoardController.text.trim().isEmpty ? null : _regBoardController.text.trim(),
    );

    if (success && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Institution registration failed.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: Center(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _showForm ? _buildFormCard(auth, isDark) : _buildWelcomeView(auth, isDark),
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
            color: isDark ? Colors.white : const Color(0xFF1E1B4B),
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
            color: isDark ? Colors.white : const Color(0xFF1E1B4B),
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
    return EduFlowCard(
      padding: const EdgeInsets.all(26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                onPressed: () => setState(() => _showForm = false),
              ),
              const Expanded(
                child: Text(
                  'Sign In / Register',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              const EduFlowLogo(size: 28),
            ],
          ),
          const SizedBox(height: 18),

          // Tab Selector: Sign In vs Register
          Container(
            decoration: BoxDecoration(
              color: isDark ? Colors.black26 : const Color(0xFFF1F3F9),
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
              labelColor: const Color(0xFF5038ED),
              unselectedLabelColor: Colors.grey.shade600,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              tabs: const [
                Tab(text: 'Sign In'),
                Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Register School'))),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Tab Content Views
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (auth.sessionNotice != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              auth.sessionNotice!,
              style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _slugController,
          decoration: InputDecoration(
            labelText: 'Institution Subdomain',
            hintText: 'e.g. greenwood',
            prefixIcon: const Icon(Icons.domain_outlined, size: 20),
            suffixText: '.${AppConstants.baseDomain}',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Email Address',
            hintText: 'you@institution.edu',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          onSubmitted: (_) => _submitLogin(),
        ),
        const SizedBox(height: 22),
        EduFlowPillButton(
          label: auth.isLoading ? 'Signing In...' : 'Sign In to Campus  ›',
          isFullWidth: true,
          onPressed: auth.isLoading ? null : _submitLogin,
        ),
      ],
    );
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
            prefixIcon: const Icon(Icons.school_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _selectedInstitutionType,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Institution Category',
            prefixIcon: const Icon(Icons.category_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
            prefixIcon: const Icon(Icons.verified_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regAdminNameController,
          decoration: InputDecoration(
            labelText: 'Administrator Name *',
            hintText: 'e.g. Dr. Vikramaditya Rao',
            prefixIcon: const Icon(Icons.person_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Administrator Work Email *',
            hintText: 'admin@school.edu',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPasswordController,
          obscureText: _obscureRegPassword,
          decoration: InputDecoration(
            labelText: 'Password *',
            hintText: 'Min 6 characters',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureRegPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscureRegPassword = !_obscureRegPassword),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regSubdomainController,
          decoration: InputDecoration(
            labelText: 'Custom Subdomain (Optional)',
            hintText: 'e.g. greenwood',
            prefixIcon: const Icon(Icons.link, size: 20),
            suffixText: '.${AppConstants.baseDomain}',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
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
