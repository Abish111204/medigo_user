import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:flutter_animate/flutter_animate.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final primaryColor = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text(translations.aboutMediGo),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // 1. "About" Card
          _buildInfoCard(
            context: context,
            icon: Icons.info_outline,
            title: translations.about,
            content: translations.aboutMediGoContent,
            iconColor: primaryColor,
          ),
          const SizedBox(height: 16),
          
          // 2. "Mission" Card
          _buildInfoCard(
            context: context,
            icon: Icons.rocket_launch_outlined,
            title: translations.mission,
            content: translations.missionContent,
            iconColor: Colors.orange.shade700,
          ),
          const SizedBox(height: 16),

          // 3. "Vision" Card
          _buildInfoCard(
            context: context,
            icon: Icons.visibility_outlined,
            title: translations.vision,
            content: translations.visionContent,
            iconColor: Colors.green.shade700,
          ),
        ]
        .animate(interval: 50.ms) // Animate all children
        .fadeIn(duration: 400.ms)
        .slideY(begin: 0.2, end: 0, curve: Curves.easeOut),
      ),
    );
  }

  // Helper widget to build the animated cards
  Widget _buildInfoCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String content,
    required Color iconColor,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 28),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const Divider(height: 24),
            Text(
              content,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(height: 1.5, color: Colors.grey[700]),
            ),
          ],
        ),
      ),
    );
  }
}