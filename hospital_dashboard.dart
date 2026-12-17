import 'package:flutter/material.dart';
import '../hospital/hospital_responder_portal.dart';

class HospitalDashboard extends StatelessWidget {
  const HospitalDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return const HospitalResponderPortal(
      responderStaffId: 'HOSP-ADMIN-01',
      responderName: 'Hospital Administrator & Triage Officer',
    );
  }
}

