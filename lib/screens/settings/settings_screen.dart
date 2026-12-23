import 'package:flutter/material.dart';
import 'package:karnisiento/services/auth_service.dart';
import 'package:karnisiento/utils/app_colors.dart';
import 'package:karnisiento/widgets/app_bar.dart';
import 'package:karnisiento/widgets/ui_widgets.dart';
import 'package:provider/provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.showProfile = false,
  });

  final bool showProfile;

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final userName = authService.currentUserDisplayName ?? 'Guest';
    final userEmail = authService.currentUser?.email;
    final photoURL = authService.currentUserPhotoURL;

    return Scaffold(
      appBar: KarniAppBar(title: showProfile ? 'My Profile' : 'Settings'),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: showProfile
            ? [
                SectionCard(
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 44,
                        backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                        foregroundImage:
                            photoURL != null ? NetworkImage(photoURL) : null,
                        child: photoURL == null
                            ? Text(
                                userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        userName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Account information',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      const Divider(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.email_outlined, size: 21, color: AppColors.textMuted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Email address', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                const SizedBox(height: 3),
                                Text(userEmail?.trim().isNotEmpty == true ? userEmail! : 'Not provided'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ]
            : const [
                ListTile(
                  minVerticalPadding: 14,
                  leading:
                      Icon(Icons.person_outline, color: AppColors.primary),
                  title: Text(
                    'My Profile',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: Icon(Icons.chevron_right),
                ),
              ],
      ),
    );
  }
}
