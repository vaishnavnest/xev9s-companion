import 'package:material_ui/material_ui.dart';

import 'legal_document_page.dart';

/// Terms of Service screen routed from registration and help pages.
class TermsOfServicePage extends StatelessWidget {
  const TermsOfServicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentPage(
      title: 'Terms of Service',
      subtitle: 'XEV 9S Companion Connected Services',
      lastUpdated: 'November 2026',
      icon: Icons.description_outlined,
      sections: [
        LegalSection(
          title: '1. Acceptance of Terms',
          body: 'By creating an account or using the XEV 9S Companion application, you agree to comply with these Terms of Service and all applicable local laws governing connected vehicle operation.',
        ),
        LegalSection(
          title: '2. Connected Vehicle Services',
          body: 'The app provides remote telemetry, charging management, trip analytics, and remote vehicle controls. Feature availability depends on vehicle hardware, active connectivity, and regional coverage.',
        ),
        LegalSection(
          title: '3. Remote Commands & Safety',
          body: 'You are solely responsible for ensuring your vehicle is in a safe environment before issuing remote commands such as lock, unlock, climate pre-conditioning, or charging schedule changes.',
        ),
        LegalSection(
          title: '4. Account Security',
          body: 'Keep your login credentials confidential and notify support immediately if you suspect unauthorized access to your account or paired vehicle.',
        ),
        LegalSection(
          title: '5. Service Updates',
          body: 'We may update app features or these terms from time to time to improve reliability and security. Continued use of the service constitutes acceptance of updated terms.',
        ),
      ],
    );
  }
}

/// Privacy Policy screen routed from registration and help pages.
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentPage(
      title: 'Privacy Policy',
      subtitle: 'How XEV 9S Companion Protects Your Data',
      lastUpdated: 'November 2026',
      icon: Icons.privacy_tip_outlined,
      sections: [
        LegalSection(
          title: '1. Information We Collect',
          body: 'We collect account details you provide during registration (name, email, phone number) along with vehicle identifiers and telemetry needed to deliver companion features.',
        ),
        LegalSection(
          title: '2. Vehicle Telemetry & Location',
          body: 'Battery state of charge, charging session logs, trip summaries, and vehicle GPS coordinates are processed solely to display vehicle status, charging history, and location services.',
        ),
        LegalSection(
          title: '3. Data Security',
          body: 'All communications between the mobile app, vehicle telematics unit, and cloud services use encrypted transport and authenticated session tokens.',
        ),
        LegalSection(
          title: '4. Retention & Your Choices',
          body: 'You may review, update, or request deletion of your account data at any time through your Profile settings or by contacting XEV Connected Care.',
        ),
      ],
    );
  }
}
