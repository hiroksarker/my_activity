import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../auth/providers/auth_provider.dart';
import '../../daily_explorer/providers/daily_explorer_provider.dart';
import '../../daily_explorer/services/location_service.dart';
import '../services/storage_usage.dart';
import '../providers/theme_provider.dart';
import 'documentation_screen.dart';
import '../../profile/pages/profile_page.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/modern_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Account Section
          _buildSection(
            context,
            title: 'Account',
            children: [
              _buildSettingItem(
                context,
                icon: Icons.person,
                title: 'Profile',
                subtitle: 'Manage your profile information',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfilePage()),
                ),
              ),
              _buildSettingItem(
                context,
                icon: Icons.lock_outline,
                title: 'Change password',
                subtitle: 'Update the password for this account',
                onTap: () async {
                  final changed = await showDialog<bool>(
                    context: context,
                    builder: (_) => const ChangePasswordDialog(),
                  );
                  if (changed == true && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Password changed')),
                    );
                  }
                },
              ),
              _buildSettingItem(
                context,
                icon: Icons.logout,
                title: 'Sign out',
                subtitle: 'Log out of this device',
                onTap: () {
                  final auth = context.read<AuthProvider>();
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  auth.signOut();
                },
              ),
            ],
          ),
          
          // App Settings
          _buildSection(
            context,
            title: 'App Settings',
            children: [
              const _DeviceLocationTile(),
              _buildSettingItem(
                context,
                icon: Icons.palette,
                title: 'Theme',
                subtitle: 'Choose your preferred theme',
                onTap: () => _showThemeDialog(context),
              ),
            ],
          ),
          
          // Data & Storage
          _buildSection(
            context,
            title: 'Data & Storage',
            children: [
              _buildSettingItem(
                context,
                icon: Icons.storage,
                title: 'Storage',
                subtitle: 'See how much space the app uses',
                onTap: () => _showStorageDialog(context),
              ),
            ],
          ),
          
          // Support
          _buildSection(
            context,
            title: 'Support',
            children: [
              _buildSettingItem(
                context,
                icon: Icons.help,
                title: 'Help & Documentation',
                subtitle: 'Get help and view documentation',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const DocumentationScreen(),
                    ),
                  );
                },
              ),
              _buildSettingItem(
                context,
                icon: Icons.feedback,
                title: 'Send Feedback',
                subtitle: 'Help us improve the app',
                onTap: () => _showFeedbackDialog(context),
              ),
              _buildSettingItem(
                context,
                icon: Icons.info,
                title: 'About',
                subtitle: 'App version and information',
                onTap: () => _showAboutDialog(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppTheme.primaryBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ModernCard(
          margin: const EdgeInsets.only(bottom: 16),
          padding: EdgeInsets.zero,
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildSettingItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: AppTheme.primaryBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppTheme.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  void _showStorageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Storage'),
        content: FutureBuilder<StorageUsage>(
          future: StorageUsage.load(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text('Could not read storage: ${snapshot.error}');
            }
            final usage = snapshot.data;
            if (usage == null) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            Widget row(String label, int bytes, {bool bold = false}) {
              final style = bold
                  ? const TextStyle(fontWeight: FontWeight.bold)
                  : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: style)),
                    Text(StorageUsage.format(bytes), style: style),
                  ],
                ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('Databases (tasks, money, trips)', usage.databasesBytes),
                row('Saved files and photos', usage.filesBytes),
                const Divider(),
                row('Total', usage.totalBytes, bold: true),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  static const _issuesUrl = 'https://github.com/hiroksarker/my_activity/issues';

  void _showFeedbackDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Send feedback'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Found a bug or have an idea? Open an issue on GitHub:'),
            SizedBox(height: 12),
            SelectableText(_issuesUrl),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: _issuesUrl));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Link copied')),
                );
              }
            },
            child: const Text('Copy link'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
  void _showThemeDialog(BuildContext context) {
    final themeProvider = context.read<ThemeProvider>();
    const options = [
      (ThemeMode.system, Icons.brightness_auto, 'System Default'),
      (ThemeMode.light, Icons.light_mode, 'Light Theme'),
      (ThemeMode.dark, Icons.dark_mode, 'Dark Theme'),
    ];
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Choose Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (mode, icon, label) in options)
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                trailing: themeProvider.mode == mode
                    ? const Icon(Icons.check, color: Colors.green)
                    : null,
                onTap: () {
                  themeProvider.setMode(mode);
                  Navigator.pop(dialogContext);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'My Activity',
      applicationVersion: '1.0.0',
      applicationIcon: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppTheme.primaryBlue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.explore,
          color: AppTheme.primaryBlue,
          size: 32,
        ),
      ),
      children: [
        const Text(
          'A comprehensive personal activity and travel companion app with features for task management, financial tracking, travel planning, and daily exploration.',
        ),
        const SizedBox(height: 16),
        const Text(
          'Features:',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const Text('• Daily Explorer - Travel companion'),
        const Text('• Task & Activity Management'),
        const Text('• Financial Tracking'),
        const Text('• Budget & Trip Planning'),
        const Text('• Calendar Integration'),
        const Text('• Document Management'),
        const Text('• Analytics & Insights'),
      ],
    );
  }
}

/// "Use device location" switch. Off means weather and suggestions always use
/// the home location from `.env`.
class _DeviceLocationTile extends StatefulWidget {
  const _DeviceLocationTile();

  @override
  State<_DeviceLocationTile> createState() => _DeviceLocationTileState();
}

class _DeviceLocationTileState extends State<_DeviceLocationTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    LocationService.isDeviceLocationEnabled().then((value) {
      if (mounted) setState(() => _enabled = value);
    });
  }

  Future<void> _toggle(bool value) async {
    setState(() => _enabled = value);
    await LocationService.setDeviceLocationEnabled(value);
    if (!mounted) return;
    final explorer = context.read<DailyExplorerProvider>();
    await explorer.refreshLocationAndWeather();
    if (!mounted) return;
    if (value && !explorer.isUsingGps) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Location is off or not allowed. '
              'Using your home location for now.'),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: explorer.openLocationPermissionSettings,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppTheme.primaryBlue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(Icons.my_location, color: AppTheme.primaryBlue, size: 20),
      ),
      title: Text(
        'Use device location',
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: const Text('GPS for local weather and suggestions'),
      value: _enabled ?? true,
      onChanged: _enabled == null ? null : _toggle,
    );
  }
}
