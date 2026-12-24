import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';

/// The page a third party opens to check a certificate, with no account.
///
/// Reachable at /verify/<code> or ?verify=<code>, and checked before any
/// authenticated path so a bank, an employer or another school can use it.
/// It reads one public endpoint and shows only what that endpoint returns:
/// whether the certificate is valid, what it is, who it was issued to and by
/// which institution. It never shows anything else about the student.
class PublicCertificateScreen extends StatefulWidget {
  const PublicCertificateScreen({super.key, required this.code});

  final String code;

  @override
  State<PublicCertificateScreen> createState() => _PublicCertificateScreenState();
}

class _PublicCertificateScreenState extends State<PublicCertificateScreen> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res =
          await ApiService().get('/certificates/verify/${widget.code.trim()}');
      if (!mounted) return;
      setState(() {
        _result = res is Map ? Map<String, dynamic>.from(res) : null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _isLoading = false;
      });
    }
  }

  static String _date(dynamic value) {
    if (value == null) return '';
    final text = value.toString();
    return text.length >= 10 ? text.substring(0, 10) : text;
  }

  static String _label(dynamic type) {
    final raw = (type ?? '').toString().replaceAll('_', ' ');
    if (raw.isEmpty) return 'Certificate';
    return raw
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = _result;
    final valid = result?['valid'] == true;
    final status = (result?['status'] ?? '').toString();
    final notFound = _error != null;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B1220) : const Color(0xFFF5F7FB),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _isLoading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                notFound
                                    ? Icons.help_outline
                                    : (valid
                                        ? Icons.verified_rounded
                                        : Icons.gpp_bad_rounded),
                                color: notFound
                                    ? Colors.orange
                                    : (valid ? Colors.green : Colors.red),
                                size: 28,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  notFound
                                      ? 'No certificate found for this code'
                                      : (valid
                                          ? 'This certificate is valid'
                                          : 'This certificate is not valid'),
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            notFound
                                ? 'The code "${widget.code}" does not match any certificate. Check the code printed on the document and try again.'
                                : (valid
                                    ? 'The institution named below issued this certificate, and it has not been revoked.'
                                    : 'The institution revoked this certificate, or it is no longer current. Do not rely on it.'),
                            style: TextStyle(
                                fontSize: 12.5,
                                color: isDark
                                    ? Colors.white70
                                    : Colors.black54),
                          ),
                          if (result != null) ...[
                            const SizedBox(height: 20),
                            const Divider(),
                            const SizedBox(height: 8),
                            _row('Institution',
                                '${result['institution_name'] ?? ''}'),
                            _row('Certificate', _label(result['certificate_type'])),
                            if (result['title'] != null)
                              _row('Title', '${result['title']}'),
                            _row('Number',
                                '${result['certificate_number'] ?? ''}'),
                            _row('Issued to',
                                '${result['recipient_name'] ?? ''}'),
                            _row('Issued on', _date(result['issued_date'])),
                            if (result['valid_until'] != null)
                              _row('Valid until', _date(result['valid_until'])),
                            _row('Status', status.toUpperCase()),
                            if (result['revoked_reason'] != null &&
                                '${result['revoked_reason']}'.isNotEmpty)
                              _row('Reason', '${result['revoked_reason']}'),
                          ],
                          if (notFound) ...[
                            const SizedBox(height: 16),
                            Text(
                              _error ?? '',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54),
                            ),
                          ],
                          const SizedBox(height: 20),
                          Text(
                            'This page shows only what the issuing school recorded for this code. For anything else, contact the school.',
                            style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : Colors.black45),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Check again'),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
