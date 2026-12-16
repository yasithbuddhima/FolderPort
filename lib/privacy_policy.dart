import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

void showPrivacyPolicy(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const _PrivacyPolicyPage()),
  );
}

class _PrivacyPolicyPage extends StatefulWidget {
  const _PrivacyPolicyPage();

  @override
  State<_PrivacyPolicyPage> createState() => _PrivacyPolicyPageState();
}

class _PrivacyPolicyPageState extends State<_PrivacyPolicyPage> {
  late final _policy = rootBundle.loadString('docs/privacy-policy.md');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy policy')),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: FutureBuilder<String>(
            future: _policy,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const MessagePanel(
                  icon: Icons.description_outlined,
                  title: 'Couldn’t load the privacy policy',
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final sections = snapshot.data!.trim().split('\n\n').skip(1);
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                children: [
                  for (final section in sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 15),
                      child: section.startsWith('## ')
                          ? Text(
                              section.substring(3),
                              style: Theme.of(context).textTheme.titleMedium,
                            )
                          : SelectableText(
                              section,
                              style: const TextStyle(color: muted, height: 1.5),
                            ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
