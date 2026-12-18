import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../activities/providers/activity_provider.dart';
import '../../activities/models/activity.dart';
import '../../activities/models/activity_enums.dart';
import '../../finances/screens/modern_finance_screen.dart';
import 'activity_list_screen.dart';
import '../../budgets/pages/budgets_list_page.dart';
import '../../daily_explorer/screens/daily_dashboard_screen.dart';
import '../../daily_explorer/providers/daily_explorer_provider.dart';
import '../../calendar/pages/calendar_page.dart';
import '../../../core/theme/app_theme.dart';
import 'package:image_picker/image_picker.dart';
import '../widgets/activity_form_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../profile/providers/user_provider.dart';
import '../../documents/providers/document_provider.dart' as library_docs;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  late PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<Widget> get _screens => [
    const DailyDashboardScreen(), // New Daily Explorer as the main screen
    const ActivityListScreen(),
    const ModernFinanceScreen(),
    BudgetsListPage(),
    const CalendarPage(),
  ];

  Future<void> _updateActivityStatus(Activity activity, ActivityStatus newStatus) async {
    final updatedActivity = activity.copyWith(status: newStatus);
    await context.read<ActivityProvider>().updateActivity(updatedActivity);
  }

  Widget _buildAppDrawer(BuildContext context) {
    return Drawer(
      child: Column(
        children: [
          // Modern Header
          Container(
            height: 200,
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Builder(builder: (context) {
                      final profile = context.watch<UserProvider>();
                      final imagePath = profile.profileImagePath;
                      return CircleAvatar(
                        radius: 30,
                        backgroundColor: Colors.white24,
                        backgroundImage:
                            imagePath != null ? FileImage(File(imagePath)) : null,
                        child: imagePath == null
                            ? const Icon(Icons.person, size: 35, color: Colors.white)
                            : null,
                      );
                    }),
                    const SizedBox(height: 12),
                    Builder(builder: (context) {
                      final user = context.watch<AuthProvider>().user;
                      final name = (user?['name'] as String?)?.trim();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name == null || name.isEmpty ? 'My Activity' : name,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            user?['email'] as String? ?? 'Your personal companion',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
          
          // Navigation Items
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildDrawerItem(
                  context,
                  icon: Icons.explore,
                  title: 'Daily Explorer',
                  subtitle: 'Travel companion & activities',
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _selectedIndex = 0);
                  },
                  isSelected: _selectedIndex == 0,
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.task_alt,
                  title: 'Tasks & Activities',
                  subtitle: 'Manage your daily tasks',
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _selectedIndex = 1);
                  },
                  isSelected: _selectedIndex == 1,
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.account_balance_wallet,
                  title: 'Finances',
                  subtitle: 'Track income & expenses',
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _selectedIndex = 2);
                  },
                  isSelected: _selectedIndex == 2,
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.pie_chart,
                  title: 'Budgets & Trips',
                  subtitle: 'Plan your travel budget',
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _selectedIndex = 3);
                  },
                  isSelected: _selectedIndex == 3,
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.calendar_today,
                  title: 'Calendar',
                  subtitle: 'Schedule & events',
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _selectedIndex = 4);
                  },
                  isSelected: _selectedIndex == 4,
                ),
                
                const Divider(height: 32),
                
                // Additional Features
                _buildDrawerItem(
                  context,
                  icon: Icons.monitor_heart_outlined,
                  title: 'Health & Training',
                  subtitle: 'Readiness, training load, jet lag',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/health');
                  },
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.folder_outlined,
                  title: 'Documents',
                  subtitle: 'Manage your files',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/documents');
                  },
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.analytics_outlined,
                  title: 'Analytics',
                  subtitle: 'View insights & reports',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/analytics');
                  },
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.settings_outlined,
                  title: 'Settings',
                  subtitle: 'App preferences',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/settings');
                  },
                ),
                _buildDrawerItem(
                  context,
                  icon: Icons.logout,
                  title: 'Sign out',
                  subtitle: 'Log out of this device',
                  onTap: () {
                    Navigator.pop(context);
                    context.read<AuthProvider>().signOut();
                  },
                ),
              ],
            ),
          ),
          
          // Footer
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).dividerColor,
                  width: 0.5,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Version 1.0.0',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _showAboutDialog(context);
                  },
                  child: const Text('About'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isSelected = false,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isSelected ? AppTheme.primaryBlue.withOpacity(0.1) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isSelected 
                ? AppTheme.primaryBlue.withOpacity(0.2)
                : AppTheme.primaryBlue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: isSelected ? AppTheme.primaryBlue : AppTheme.textSecondary,
            size: 20,
          ),
        ),
        title: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: isSelected
                ? AppTheme.primaryBlue
                : Theme.of(context).colorScheme.onSurface,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        onTap: onTap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _buildAppDrawer(context),
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed, // This allows more than 3 tabs
        currentIndex: _selectedIndex,
        selectedItemColor: AppTheme.primaryBlue,
        unselectedItemColor: AppTheme.textSecondary,
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 8,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            activeIcon: Icon(Icons.explore),
            label: 'Explorer',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.task_outlined),
            activeIcon: Icon(Icons.task),
            label: 'Tasks',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.account_balance_wallet_outlined),
            activeIcon: Icon(Icons.account_balance_wallet),
            label: 'Finances',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.pie_chart_outline),
            activeIcon: Icon(Icons.pie_chart),
            label: 'Budgets',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today_outlined),
            activeIcon: Icon(Icons.calendar_today),
            label: 'Calendar',
          ),
        ],
      ),
      floatingActionButton: _buildContextualFAB(context),
    );
  }

  // Navigation item for Explorer
  // Add buttons for other features
  // Context-specific action methods
  void _showExplorerActions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Explorer Actions',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Capture and explore your activities',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildActionButton(
                        context,
                        icon: Icons.camera_alt,
                        label: 'Take Photo',
                        color: Colors.purple,
                        onTap: () {
                          Navigator.pop(context);
                          _capturePhoto(this.context);
                        },
                      ),
                      _buildActionButton(
                        context,
                        icon: Icons.location_on,
                        label: 'Add Location',
                        color: Colors.red,
                        onTap: () {
                          Navigator.pop(context);
                          _refreshLocation(this.context);
                        },
                      ),
                      _buildActionButton(
                        context,
                        icon: Icons.note_add,
                        label: 'Quick Note',
                        color: Colors.orange,
                        onTap: () {
                          Navigator.pop(context);
                          _showAddEventDialog(this.context);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Gets a fresh GPS fix and the weather for it, then says which location
  /// is in use. If GPS is not available it offers the permission settings.
  Future<void> _refreshLocation(BuildContext context) async {
    final explorer = context.read<DailyExplorerProvider>();
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Finding your location...')),
    );
    await explorer.refreshLocationAndWeather();
    final place = explorer.currentLocation?.address ?? 'home';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        explorer.isUsingGps
            ? const SnackBar(content: Text('Location updated from GPS'))
            : SnackBar(
                content: Text('GPS is not available, using $place. '
                    'Allow location access to use GPS.'),
                action: SnackBarAction(
                  label: 'Settings',
                  onPressed: explorer.openLocationPermissionSettings,
                ),
              ),
      );
  }

  Widget? _buildContextualFAB(BuildContext context) {
    // Tasks, Finances and Budgets have their own add buttons inside the tab.
    // A second button here overlapped them and opened '/form-demo', a route
    // that does not exist, so tapping it crashed (after "added successfully").
    switch (_selectedIndex) {
      case 0: // Explorer - Show camera/capture button
        return FloatingActionButton(
          onPressed: () => _showExplorerActions(context),
          backgroundColor: Colors.purple,
          tooltip: 'Capture Activity',
          child: const Icon(Icons.camera_alt),
        );
      case 4: // Calendar - Show add event button
        return FloatingActionButton(
          onPressed: () => _showAddEventDialog(context),
          backgroundColor: Colors.orange,
          tooltip: 'Add Event',
          child: const Icon(Icons.event),
        );
      default:
        return null;
    }
  }

  void _showAddEventDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const ActivityFormDialog(),
    );
  }

  Future<void> _capturePhoto(BuildContext context) async {
    final docs = context.read<library_docs.DocumentProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await ImagePicker()
          .pickImage(source: ImageSource.camera, imageQuality: 85);
      if (picked == null) return;
      final doc = await docs.addFile(picked.path);
      messenger.showSnackBar(
        SnackBar(content: Text('Saved ${doc.description} to Documents')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not take a photo: $e')),
      );
    }
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 80,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: color,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

}

class TaskTile extends StatelessWidget {
  final Activity task;
  const TaskTile(this.task, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(task.title),
      subtitle: Text(task.description),
      trailing: Text(task.status.toString().split('.').last),
      onTap: () => showStatusDialog(context, task),
      onLongPress: () => showTaskHistoryDialog(context, task),
    );
  }
}

Future<void> showStatusDialog(BuildContext context, Activity task) async {
  final statuses = ActivityStatus.values;
  final statusColors = {
    ActivityStatus.active: Colors.blue,
    ActivityStatus.completed: Colors.green,
    ActivityStatus.archived: Colors.grey,
  };
  final statusIcons = {
    ActivityStatus.active: Icons.play_circle,
    ActivityStatus.completed: Icons.check_circle,
    ActivityStatus.archived: Icons.archive,
  };

  final selected = await showModalBottomSheet<ActivityStatus>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 16),
        const Text(
          'Change Task Status',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        const SizedBox(height: 8),
        ...statuses.map((status) {
          final isCurrent = status == task.status;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isCurrent ? statusColors[status]!.withOpacity(0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: Icon(
                statusIcons[status],
                color: statusColors[status],
              ),
              title: Text(
                status.toString().split('.').last,
                style: TextStyle(
                  color: statusColors[status],
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              trailing: isCurrent
                  ? Icon(Icons.check_circle, color: statusColors[status])
                  : null,
              onTap: () => Navigator.pop(context, status),
            ),
          );
        }),
        const SizedBox(height: 16),
      ],
    ),
  );

  if (selected != null && selected != task.status) {
    if (context.mounted) {
      final homeState = context.findAncestorStateOfType<_HomeScreenState>();
      if (homeState != null) {
        await homeState._updateActivityStatus(task, selected);
        // Optionally show a snackbar for feedback
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Status changed to ${selected.toString().split('.').last}'),
            backgroundColor: statusColors[selected],
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }
  }
}

Future<void> showTaskHistoryDialog(BuildContext context, Activity task) async {
  final provider = context.read<ActivityProvider>();
  final history = await provider.getActivityHistory(task.id);

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('History for "${task.title}"'),
      content: SizedBox(
        width: double.maxFinite,
        child: history.isEmpty
            ? const Text('No history yet.')
            : ListView.builder(
                shrinkWrap: true,
                itemCount: history.length,
                itemBuilder: (context, index) {
                  final entry = history[index];
                  return ListTile(
                    leading: Icon(Icons.history, color: Colors.blueGrey),
                    title: Text(entry.action),
                    subtitle: Text(entry.description),
                    trailing: Text(
                      entry.timestamp.toLocal().toString().split('.').first,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  );
                },
              ),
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