import 'package:flutter/material.dart';
import 'hospital_responder_portal.dart';

/// Open-access direct entry to Community & Responder Triage Portal.
/// The dedicated login wall has been completely removed to allow instant,
/// frictionless access for family members, ASHA workers, volunteers, and hospital staff.
class HospitalLoginScreen extends StatelessWidget {
  final String responderStaffId;
  final String responderName;

  const HospitalLoginScreen({
    super.key,
    this.responderStaffId = 'COMMUNITY-DUTY-108',
    this.responderName = 'Community Responder',
  });

  @override
  Widget build(BuildContext context) {
    return HospitalResponderPortal(
      responderStaffId: responderStaffId,
      responderName: responderName,
    );
  }
}
