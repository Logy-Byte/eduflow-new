import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'eduflow_date_picker.dart';
import '../core/api_service.dart';
import 'eduflow_icon.dart';
import 'eduflow_search_select.dart';

DateTime? studentBirthDate(dynamic raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '');
  return date == null ? null : DateUtils.dateOnly(date);
}

String studentDateValue(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

/// The create and edit forms share the same date and demographic controls
/// and send API-native values, not local display strings.
class StudentPersonalFields extends StatelessWidget {
  const StudentPersonalFields({
    super.key,
    required this.birthDate,
    required this.gender,
    required this.bloodGroup,
    required this.onBirthDate,
    required this.onGender,
    required this.onBloodGroup,
    this.enabled = true,
    this.allowClearDate = false,
  });
  final DateTime? birthDate;
  final String? gender, bloodGroup;
  final ValueChanged<DateTime?> onBirthDate;
  final ValueChanged<String?> onGender, onBloodGroup;
  final bool enabled, allowClearDate;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final groups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
    if (bloodGroup != null &&
        bloodGroup!.isNotEmpty &&
        !groups.contains(bloodGroup)) {
      groups.add(bloodGroup!);
    }
    final genderValues = <String, String>{
      'male': 'Male',
      'female': 'Female',
      'other': 'Other',
    };
    final genderValue = genderValues.containsKey(gender) ? gender : null;
    final field = InkWell(
      key: const ValueKey('student-date-of-birth'),
      borderRadius: BorderRadius.circular(12),
      onTap: !enabled
          ? null
          : () async {
              FocusScope.of(context).unfocus();
              final result = await showEduFlowDatePicker(
                context: context,
                initialDate: birthDate ??
                    DateTime(today.year - 12, today.month, today.day),
                firstDate: DateTime(1900),
                lastDate: today,
                initialDatePickerMode: DatePickerMode.year,
                helpText: 'Choose date of birth',
              );
              if (result != null && context.mounted) onBirthDate(result);
            },
      child: InputDecorator(
        decoration: InputDecoration(
          enabled: enabled,
          labelText: 'Date of birth (optional)',
          prefixIcon: const EduFlowIcon(Icons.cake_outlined, size: 20),
          suffixIcon: allowClearDate && birthDate != null
              ? IconButton(
                  tooltip: 'Clear date of birth',
                  onPressed: enabled ? () => onBirthDate(null) : null,
                  icon: const EduFlowIcon(Icons.close_rounded))
              : const EduFlowIcon(Icons.calendar_today_rounded, size: 18),
        ),
        child: Text(birthDate == null
            ? 'Choose a date'
            : DateFormat('dd MMM yyyy').format(birthDate!)),
      ),
    );
    final genderField = EduFlowSearchSelect<String>(
      key: const ValueKey('student-gender'),
      value: genderValue,
      decoration: const InputDecoration(
          labelText: 'Gender (optional)',
          prefixIcon: EduFlowIcon(Icons.wc_rounded, size: 20)),
      hint: const Text('Select gender'),
      items: [
        for (final e in genderValues.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value))
      ],
      onChanged: enabled ? onGender : null,
    );
    final bloodField = EduFlowSearchSelect<String>(
      key: const ValueKey('student-blood-group'),
      value:
          bloodGroup != null && groups.contains(bloodGroup) ? bloodGroup : null,
      decoration: const InputDecoration(
          labelText: 'Blood group (optional)',
          prefixIcon: EduFlowIcon(Icons.bloodtype_outlined, size: 20)),
      hint: const Text('Select blood group'),
      items: [
        for (final g in groups) DropdownMenuItem(value: g, child: Text(g))
      ],
      onChanged: enabled ? onBloodGroup : null,
    );
    return LayoutBuilder(builder: (context, box) {
      final pair = box.maxWidth >= 490 &&
          MediaQuery.textScalerOf(context).scale(14) <= 18;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        field,
        const SizedBox(height: 14),
        if (pair)
          Row(children: [
            Expanded(child: genderField),
            const SizedBox(width: 12),
            Expanded(child: bloodField)
          ])
        else ...[genderField, const SizedBox(height: 14), bloodField],
      ]);
    });
  }
}

/// An older server ignores unknown update fields. Don't claim an address
/// was saved if the response did not affirm the new value.
void verifyStudentAddressUpdate(Map<String, dynamic> values, dynamic response) {
  if (values.containsKey('address') &&
      (response is! Map ||
          !response.containsKey('address') ||
          (response['address'] ?? '').toString().trim() !=
              (values['address'] ?? '').toString().trim())) {
    throw ApiException(
        'The server did not confirm the address update. Refresh before retrying; other changed fields may already be saved.',
        409);
  }
}
