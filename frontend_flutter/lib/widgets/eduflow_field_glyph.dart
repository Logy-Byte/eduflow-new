import 'package:flutter/material.dart';
import 'eduflow_icon.dart';

/// Shared, exact semantic labels for institution, geography and billing fields.
/// Field labels remain visible; icons never replace the meaning or status text.
class EduFlowFieldGlyph extends StatelessWidget {
  const EduFlowFieldGlyph(this.label, {super.key, this.size = 20, this.color});
  final String label;
  final double size;
  final Color? color;

  static String? nameFor(String label) => switch (label.trim().toLowerCase()) {
        'active institution boundary' ||
        'institution boundary' =>
          'InstitutionScope',
        'dns status' => 'DnsStatus',
        'tenant host' || 'parent host' || 'subdomain' => 'HostGlobe',
        'custom dns' => 'ServerStack01',
        'organization' || 'cluster resource centre' => 'Building03',
        'category' || 'school category' => 'Tag01',
        'subscription plan' => 'CreditCard',
        'plan & status' || 'plan status' => 'PlanStatus',
        'payment status' => 'PaymentStatus',
        'lifecycle state' => 'ShieldCheck',
        'primary contact' => 'Mail01',
        'tenant id' || 'udise code' || 'affiliation number' => 'IdCard',
        'state' => 'RegionMap',
        'district' => 'PinLocation01',
        'udise+ block' => 'GridView',
        'pin code' => 'Hashtag',
        'location' => 'Location01',
        'address' => 'Building01',
        'latitude' => 'Globe02',
        'longitude' => 'Globe',
        'name' => 'User',
        'mobile' => 'Phone',
        'management group' => 'UserGroup02',
        'board' => 'Certificate01',
        'medium of instruction' => 'Translation',
        'year established' => 'Calendar01',
        'status of building' => 'Building02',
        'building blocks in use' => 'Building04',
        'classrooms for instruction' => 'School',
        'in good condition' => 'CheckmarkCircle01',
        'need minor repair' || 'need major repair' => 'Tools',
        'boundary wall' => 'BoundaryWall',
        'electricity' => 'Bolt',
        'boys seats' || 'boys working' => 'MaleSymbol',
        'girls seats' || 'girls working' => 'FemaleSymbol',
        'cwsn friendly seats' ||
        'ramp for wheelchair access' =>
          'AccessibleFacility',
        'drinking water' => 'WaterDrop',
        'library' => 'Library',
        'ict lab' || 'computers for students' => 'ComputerPhoneSync',
        'internet' => 'Globe02',
        'playground' => 'FootballPitch',
        'furniture for every student' => 'Chair01',
        _ => null,
      };

  @override
  Widget build(BuildContext context) =>
      EduFlowGlyph(name: nameFor(label) ?? 'File01', size: size, color: color);
}
