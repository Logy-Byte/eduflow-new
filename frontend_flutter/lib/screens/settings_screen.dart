import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<dynamic> _roles = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/users/roles');
      setState(() {
        _roles = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final org = auth.org;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Institution Settings & Access Governance', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // School Profile Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Institution Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          _infoRow('School Name', org?.name ?? 'Greenwood Academy'),
                          _infoRow('Subdomain Slug', '${org?.slug}.eduflow.in'),
                          _infoRow('Affiliation Board', org?.boardAffiliation ?? 'CBSE'),
                          _infoRow('Institution Type', (org?.institutionType ?? 'k12_school').toUpperCase()),
                          _infoRow('Active Subscription', '${org?.planName} (${org?.subscriptionStatus.toUpperCase()})'),
                          _infoRow('Currency & Timezone', '${org?.currency} (${org?.timezone})'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // RBAC Matrix
                  const Text('Role-Based Access Control (RBAC)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Built-in and custom roles governing API access and menu permissions.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                  const SizedBox(height: 12),

                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _roles.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final r = _roles[i];
                      final perms = (r['permissions'] as List<dynamic>?) ?? [];

                      return Card(
                        child: ExpansionTile(
                          leading: CircleAvatar(
                            backgroundColor: AppConstants.primaryLight,
                            child: const Icon(Icons.security, color: AppConstants.primaryIndigo, size: 20),
                          ),
                          title: Text(r['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${r['description']} • ${perms.length} Permissions'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: perms.map((p) {
                                  return Chip(
                                    label: Text(p.toString(), style: const TextStyle(fontSize: 10)),
                                    backgroundColor: AppConstants.primaryLight,
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}
