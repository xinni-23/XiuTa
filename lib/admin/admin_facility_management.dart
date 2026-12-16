import 'package:flutter/material.dart';
import 'package:mad_assignment_xiuta/accounts/account_widgets.dart';
import 'package:mad_assignment_xiuta/admin/facility_category.dart';
import 'package:mad_assignment_xiuta/admin/facility_location.dart';
import 'package:mad_assignment_xiuta/admin/maintenance_service.dart';
import 'package:mad_assignment_xiuta/app_colors.dart';
import 'package:provider/provider.dart';

// Main facility management page inside the admin home navigation page.
class FacilityManagementPage extends StatefulWidget {
  final VoidCallback onProfile;

  const FacilityManagementPage({super.key, required this.onProfile});

  @override
  State<FacilityManagementPage> createState() =>
      _FacilityManagementPageState();
}

class _FacilityManagementPageState extends State<FacilityManagementPage> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MaintenanceProvider>();

    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxHeight < 420 || MediaQuery.orientationOf(context) == Orientation.landscape;
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Use the same header as the other admin pages.
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: SizedBox(
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Center(child: XiuTaPageLogo()),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: widget.onProfile,
                      tooltip: 'Admin profile',
                      icon: const Icon(
                        Icons.account_circle_outlined,
                        color: XiuTaColors.primaryStrong,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Management',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: XiuTaColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Manage campus facilities and issue categories.',
                  style: TextStyle(
                    fontSize: 13,
                    color: XiuTaColors.secondaryInk,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: XiuTaColors.pinkPale,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _tabButton('Facility Locations', 0),
                      const SizedBox(width: 4),
                      _tabButton('Categories', 1),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (provider.isLoading || provider.isSaving)
            const LinearProgressIndicator(
              minHeight: 2,
              color: XiuTaColors.primaryStrong,
            ),
          if (provider.isOffline || provider.facilityBannerMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Icon(
                    provider.isOffline ? Icons.cloud_off_outlined : Icons.info_outline,
                    color: XiuTaColors.secondaryInk,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      provider.facilityBannerMessage ?? 'Offline mode: showing cached data.',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: provider.isLoading || provider.isSaving
                        ? null
                        : () async { await provider.loadFacilities(); },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          // Child pages own their scrollable lists and CRUD actions.
          if (compact)
            _selectedTab == 0
                ? const FacilityLocationPage(scrollWithParent: true)
                : const FacilityCategoryPage(scrollWithParent: true)
          else Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: const [
                FacilityLocationPage(),
                FacilityCategoryPage(),
              ],
            ),
          ),
        ],
      );
      if (!compact) return content;
      return RefreshIndicator(
        onRefresh: provider.loadFacilities,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: content,
        ),
      );
    });
  }

  Widget _tabButton(String label, int index) {
    final isSelected = _selectedTab == index;

    return Expanded(
      child: Semantics(
        selected: isSelected,
        button: true,
        child: Material(
          color: isSelected ? XiuTaColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => setState(() => _selectedTab = index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? Colors.white : XiuTaColors.primaryStrong,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
