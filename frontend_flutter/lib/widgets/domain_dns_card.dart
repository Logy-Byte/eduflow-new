import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_toast.dart';

/// Modal sheet to set or update the institution's custom DNS domain.
Future<String?> showCustomDomainForm(BuildContext context, {String? current}) {
  final ctrl = TextEditingController(text: current ?? '');
  final key = GlobalKey<FormState>();
  return showEduFlowModal<String>(
    context: context,
    builder: (ctx) => EduFlowFormSheet(
      title: 'Custom Domain (DNS)',
      subtitle:
          'Point your institution domain (e.g. portal.myschool.edu) to EduFlow',
      icon: Icons.dns_outlined,
      body: Form(
        key: key,
        child: TextFormField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Custom Domain',
            hintText: 'e.g. portal.myschool.edu',
            helperText:
                'To remove a configured domain, use Remove in DNS settings.',
            prefixIcon: EduFlowIcon(Icons.language_outlined, size: 20),
          ),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) {
            final t = (v ?? '').trim().toLowerCase();
            if (t.isEmpty) return 'Enter a custom domain';
            final cleaned = t
                .replaceFirst(RegExp(r'^https?://'), '')
                .split('/')
                .first
                .split(':')
                .first;
            if (!cleaned.contains('.') || cleaned.length > 253) {
              return 'Enter a valid domain such as portal.myschool.edu';
            }
            if (cleaned == AppConstants.baseDomain ||
                cleaned.endsWith('.${AppConstants.baseDomain}')) {
              return 'Use a domain outside ${AppConstants.baseDomain}';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(ctx, ctrl.text.trim().toLowerCase());
          },
          icon: const EduFlowIcon(Icons.save_outlined),
          label: const Text('Save'),
        ),
      ],
    ),
  );
}

class DomainDnsCard extends StatefulWidget {
  const DomainDnsCard({super.key});

  @override
  State<DomainDnsCard> createState() => _DomainDnsCardState();
}

class _DomainDnsCardState extends State<DomainDnsCard> {
  Map<String, dynamic>? _dnsInfo;
  bool _saving = false;
  bool _verifying = false;
  String? _verificationNote;

  @override
  void initState() {
    super.initState();
    _loadDns();
  }

  Future<void> _loadDns() async {
    try {
      final res = await ApiService().get('/organization/dns');
      if (!mounted) return;
      if (res is Map) {
        setState(() => _dnsInfo = Map<String, dynamic>.from(res));
      }
    } catch (_) {
      // Fallback to AuthProvider.org fields when offline or in widget tests
    }
  }

  void _copyValue(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    EduFlowToast.show(context, '$label copied to clipboard.');
  }

  Future<void> _configureDomain(
      AuthProvider auth, String? currentDomain) async {
    final domain = await showCustomDomainForm(context, current: currentDomain);
    if (domain == null ||
        domain.trim().isEmpty ||
        !mounted ||
        !auth.hasPermission('settings.manage')) return;
    setState(() {
      _saving = true;
      _verificationNote = null;
    });
    try {
      final res = await ApiService().put('/organization/dns', {
        'custom_domain': domain,
      });
      if (!mounted) return;
      if (res is Map) {
        setState(() => _dnsInfo = Map<String, dynamic>.from(res));
      }
      await auth.refreshOrgProfile();
      if (!mounted) return;
      EduFlowToast.show(
        context,
        'Custom domain saved. Add the DNS records below and verify.',
      );
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _verifyDns(AuthProvider auth) async {
    if (!auth.hasPermission('settings.manage')) return;
    setState(() {
      _verifying = true;
      _verificationNote = null;
    });
    try {
      final res = await ApiService().post('/organization/dns/verify');
      if (!mounted) return;
      if (res is Map) {
        final map = Map<String, dynamic>.from(res);
        final verification = map['verification'] is Map
            ? Map<String, dynamic>.from(map['verification'] as Map)
            : <String, dynamic>{};
        final verified =
            map['dns_verified'] == true || verification['verified'] == true;
        final message = verification['message']?.toString();
        setState(() {
          _dnsInfo = map;
          _verificationNote = message;
        });
        await auth.refreshOrgProfile();
        if (!mounted) return;
        if (verified) {
          EduFlowToast.show(context, message ?? 'DNS verified successfully.');
        } else {
          EduFlowToast.showError(
              context, message ?? 'DNS records not detected yet.');
        }
      }
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final org = auth.org;
    final canManage = auth.hasPermission('settings.manage');
    final isMobile = MediaQuery.of(context).size.width < 600;

    final slug = _dnsInfo?['subdomain']?.toString() ?? org?.slug ?? '';
    final subdomainHost = _dnsInfo?['subdomain_host']?.toString() ??
        '$slug.${AppConstants.baseDomain}';
    final customDomain =
        (_dnsInfo != null ? _dnsInfo!['custom_domain'] : org?.customDomain)
            ?.toString();
    final dnsVerified = _dnsInfo != null
        ? _dnsInfo!['dns_verified'] == true
        : (org?.dnsVerified ?? false);
    final txtHost = _dnsInfo?['txt_host']?.toString() ??
        (customDomain != null && customDomain.isNotEmpty
            ? '_eduflow-verify.$customDomain'
            : null);
    final txtValue =
        (_dnsInfo != null ? _dnsInfo!['txt_value'] : org?.dnsVerificationToken)
            ?.toString();
    final cnameTarget = _dnsInfo?['cname_target']?.toString() ?? subdomainHost;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const EduFlowIcon(Icons.dns_outlined, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Domain & DNS Settings',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                if (canManage)
                  TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _configureDomain(auth, customDomain),
                    icon: EduFlowIcon(
                      customDomain == null || customDomain.isEmpty
                          ? Icons.add
                          : Icons.edit_outlined,
                      size: 16,
                    ),
                    label: Text(
                      customDomain == null || customDomain.isEmpty
                          ? 'Add domain'
                          : 'Edit',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _dnsRow(
              label: 'EduFlow Subdomain',
              value: subdomainHost,
              onCopy: slug.isNotEmpty
                  ? () => _copyValue('Subdomain', 'https://$subdomainHost')
                  : null,
            ),
            const Divider(height: 16),
            Row(
              children: [
                Text(
                  'Custom Domain',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        (customDomain == null || customDomain.isEmpty)
                            ? 'Not configured'
                            : customDomain,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      if (customDomain != null && customDomain.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (dnsVerified ? Colors.green : Colors.orange)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            dnsVerified ? 'VERIFIED' : 'PENDING DNS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: dnsVerified
                                  ? Colors.green.shade700
                                  : Colors.orange.shade800,
                            ),
                          ),
                        ),
                      if (dnsVerified &&
                          customDomain != null &&
                          customDomain.isNotEmpty)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            final urlStr =
                                _dnsInfo?['custom_domain_url']?.toString() ??
                                    'https://$customDomain';
                            final uri = Uri.tryParse(urlStr);
                            if (uri != null) {
                              await launchUrl(uri,
                                  mode: LaunchMode.externalApplication);
                            }
                          },
                          icon: const EduFlowIcon(Icons.open_in_new, size: 14),
                          label: const Text('Open Site',
                              style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (customDomain != null && customDomain.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color:
                        Theme.of(context).dividerColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Required DNS Records',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add these records at your DNS provider, then click Verify DNS.',
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 10),
                    _recordTile(
                      type: 'CNAME',
                      name: customDomain,
                      value: cnameTarget,
                      onCopy: () => _copyValue('CNAME target', cnameTarget),
                    ),
                    if (txtHost != null &&
                        txtValue != null &&
                        txtValue.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _recordTile(
                        type: 'TXT',
                        name: txtHost,
                        value: txtValue,
                        onCopy: () => _copyValue('TXT value', txtValue),
                      ),
                    ],
                    if (_verificationNote != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _verificationNote!,
                        style: TextStyle(
                          fontSize: 12,
                          color: dnsVerified
                              ? Colors.green.shade700
                              : Colors.orange.shade800,
                        ),
                      ),
                    ],
                    if (canManage) ...[
                      const SizedBox(height: 12),
                      Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed:
                                    _verifying ? null : () => _verifyDns(auth),
                                icon: _verifying
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const EduFlowIcon(Icons.verified_outlined,
                                        size: 16),
                                label: Text(
                                    _verifying ? 'Verifying...' : 'Verify DNS'),
                              ),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor:
                                        Theme.of(context).colorScheme.error,
                                    foregroundColor:
                                        Theme.of(context).colorScheme.onError),
                                onPressed: _saving || _verifying
                                    ? null
                                    : () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title: const Text(
                                                'Remove custom domain?'),
                                            content: Text(
                                                'Remove $customDomain? Users will need to use the EduFlow subdomain until another custom domain is configured.'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, false),
                                                  child: const Text('Cancel')),
                                              FilledButton.icon(
                                                  style: FilledButton.styleFrom(
                                                      backgroundColor:
                                                          Theme.of(ctx)
                                                              .colorScheme
                                                              .error,
                                                      foregroundColor:
                                                          Theme.of(ctx)
                                                              .colorScheme
                                                              .onError),
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, true),
                                                  icon: const EduFlowIcon(
                                                      Icons.delete_outline),
                                                  label: const Text(
                                                      'Remove domain')),
                                            ],
                                          ),
                                        );
                                        if (confirmed != true ||
                                            !mounted ||
                                            !auth.hasPermission(
                                                'settings.manage')) return;
                                        setState(() => _saving = true);
                                        try {
                                          final res = await ApiService()
                                              .put('/organization/dns', {
                                            'custom_domain': null,
                                          });
                                          if (!mounted) return;
                                          if (res is Map) {
                                            setState(() {
                                              _dnsInfo =
                                                  Map<String, dynamic>.from(
                                                      res);
                                              _verificationNote = null;
                                            });
                                          }
                                          await auth.refreshOrgProfile();
                                          if (!mounted) return;
                                          EduFlowToast.show(context,
                                              'Custom domain removed.');
                                        } catch (e) {
                                          if (!mounted) return;
                                          EduFlowToast.showError(
                                              context, friendlyError(e));
                                        } finally {
                                          if (mounted)
                                            setState(() => _saving = false);
                                        }
                                      },
                                icon: const EduFlowIcon(Icons.delete_outline,
                                    size: 16),
                                label: const Text('Remove'),
                              ),
                            ],
                          )),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dnsRow({
    required String label,
    required String value,
    VoidCallback? onCopy,
  }) {
    final labelText = Text(
      label,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 13,
      ),
    );
    Widget valueLine({required bool narrow}) => Row(
          children: [
            Expanded(
              child: Text(
                value,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                softWrap: true,
                textAlign: narrow ? TextAlign.start : TextAlign.end,
              ),
            ),
            if (onCopy != null)
              IconButton(
                tooltip: 'Copy',
                icon: const EduFlowIcon(Icons.copy_outlined, size: 16),
                onPressed: onCopy,
              ),
          ],
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(13) > 16;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelText,
              valueLine(narrow: true),
            ],
          );
        }
        return Row(
          children: [
            Flexible(flex: 2, child: labelText),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: valueLine(narrow: false)),
          ],
        );
      },
    );
  }

  Widget _recordTile({
    required String type,
    required String name,
    required String value,
    required VoidCallback onCopy,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            type,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Name: $name',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              Text(
                'Value: $value',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Copy value',
          icon: const EduFlowIcon(Icons.copy_outlined, size: 16),
          visualDensity: VisualDensity.compact,
          onPressed: onCopy,
        ),
      ],
    );
  }
}
