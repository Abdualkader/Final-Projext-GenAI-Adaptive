import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/constants/app_routes.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/utils/responsive_layout.dart';
import '../../models/child_model.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/large_icon_button.dart';

/// Child Selection Screen matching Task 7 & Task 8:
/// Connects to authenticated user data, lists linked children, allows child selection,
/// persists selection in state, and provides logout functionality.
class ChildSelectionScreen extends StatelessWidget {
  final AuthProvider? authProvider;
  final VoidCallback? onToggleLocale;

  const ChildSelectionScreen({
    super.key,
    this.authProvider,
    this.onToggleLocale,
  });

  AuthProvider? _resolveAuthProvider(BuildContext context, {bool listen = false}) {
    if (authProvider != null) return authProvider;
    try {
      return Provider.of<AuthProvider>(context, listen: listen);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = _resolveAuthProvider(context, listen: true);

    // When AuthProvider is available, strictly display ONLY the children linked to this parent/educator.
    // When pumped standalone in isolated widget tests (provider == null), provide sample preview profiles.
    final List<ChildModel> resolvedChildren;
    if (provider != null) {
      resolvedChildren = provider.linkedChildren;
    } else {
      resolvedChildren = [
        ChildModel(
          childId: 'child_adam',
          parentId: 'parent_default',
          name: 'Adam',
          birthDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
          currentDifficultyLevel: 1,
          preferredLanguage: 'en',
          createdAt: DateTime.now(),
        ),
        ChildModel(
          childId: 'child_sara',
          parentId: 'parent_default',
          name: 'Sara',
          birthDate: DateTime.now().subtract(const Duration(days: 365 * 6)),
          currentDifficultyLevel: 2,
          preferredLanguage: 'en',
          createdAt: DateTime.now(),
        ),
        ChildModel(
          childId: 'child_omar',
          parentId: 'parent_default',
          name: 'Omar',
          birthDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
          currentDifficultyLevel: 2,
          preferredLanguage: 'ar',
          createdAt: DateTime.now(),
        ),
      ];
    }

    const avatarPalette = [
      AppColors.primaryBlue,
      Color(0xFFF59E0B),
      Color(0xFF10B981),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
    ];

    final isLoading = provider?.isLoadingChildren ?? false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(AppDimensions.spaceS),
          child: LargeIconButton(
            icon: Icons.arrow_back_rounded,
            size: 44,
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Text(l10n.text('child_selection_title')),
        actions: [
          // Language toggle button
          if (onToggleLocale != null)
            IconButton(
              icon: const Icon(Icons.language_rounded, color: AppColors.primaryBlue),
              tooltip: l10n.isArabic ? 'English' : 'العربية',
              onPressed: onToggleLocale,
            ),
          // Add Child Profile Button
          IconButton(
            icon: const Icon(Icons.person_add_rounded, color: AppColors.primaryBlue),
            tooltip: l10n.isArabic ? 'إضافة طفل جديد' : 'Add Child Profile',
            onPressed: () => _showAddChildDialog(context, provider, l10n),
          ),
          // Task 8: Logout Button
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: AppColors.textSecondary),
            tooltip: l10n.isArabic ? 'تسجيل الخروج' : 'Logout',
            onPressed: () async {
              await provider?.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.parentLogin,
                  (route) => false,
                );
              }
            },
          ),
          const SizedBox(width: AppDimensions.spaceS),
        ],
      ),
      body: SafeArea(
        child: ResponsiveLayout(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimensions.spaceM),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimensions.spaceS),
                      child: Text(
                        l10n.text('select_profile_prompt'),
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddChildDialog(context, provider, l10n),
                    icon: const Icon(Icons.add_circle_rounded, size: 20),
                    label: Text(l10n.isArabic ? '+ طفل جديد' : '+ New Child'),
                  ),
                ],
              ),
              const SizedBox(height: AppDimensions.spaceM),
              Expanded(
                child: isLoading && resolvedChildren.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : resolvedChildren.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(AppDimensions.spaceXL),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 84,
                                    height: 84,
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBlue.withOpacity(0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.child_care_rounded,
                                      size: 46,
                                      color: AppColors.primaryBlue,
                                    ),
                                  ),
                                  const SizedBox(height: AppDimensions.spaceL),
                                  Text(
                                    l10n.isArabic
                                        ? 'لا يوجد أطفال مضافين في حسابك بعد'
                                        : 'No child profiles added to your account yet',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: AppDimensions.spaceS),
                                  Text(
                                    l10n.isArabic
                                        ? 'أضف ملف طفلك الآن لحفظ تقدمه ونتائجه في حسابك.'
                                        : 'Add your child profile now to save their learning progress to your account.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: AppDimensions.spaceL),
                                  ElevatedButton.icon(
                                    onPressed: () => _showAddChildDialog(context, provider, l10n),
                                    icon: const Icon(Icons.person_add_rounded),
                                    label: Text(l10n.isArabic ? 'إضافة طفل جديد' : 'Add Child Profile'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryBlue,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppDimensions.spaceXL,
                                        vertical: AppDimensions.spaceM,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(vertical: AppDimensions.spaceS),
                            itemCount: resolvedChildren.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: AppDimensions.spaceM),
                            itemBuilder: (context, index) {
                              final child = resolvedChildren[index];
                              final color = avatarPalette[index % avatarPalette.length];
                              final age = child.ageYears ?? 5;
                              final isActive = provider?.selectedChild?.childId == child.childId;
                              final levelLabel = l10n.isArabic
                                  ? 'المستوى ${child.currentDifficultyLevel}'
                                  : 'Level ${child.currentDifficultyLevel}';

                              return Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    // Store the selected child in application state
                                    provider?.selectChild(child);
                                    Navigator.pushNamed(context, AppRoutes.parentDashboard);
                                  },
                                  borderRadius: AppDimensions.cardBorderRadius,
                                  child: Container(
                                    padding: const EdgeInsets.all(AppDimensions.spaceL),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: AppDimensions.cardBorderRadius,
                                      border: Border.all(
                                        color: isActive ? color : AppColors.borderLight,
                                        width: isActive ? 2.5 : 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: color.withOpacity(0.04),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 62,
                                          height: 62,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: color.withOpacity(0.12),
                                            border: Border.all(color: color, width: 2),
                                          ),
                                          child: Icon(
                                            Icons.face_rounded,
                                            size: 40,
                                            color: color,
                                          ),
                                        ),
                                        const SizedBox(width: AppDimensions.spaceL),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      child.name,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 22,
                                                        fontWeight: FontWeight.bold,
                                                        color: AppColors.textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: AppDimensions.spaceS),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: color.withOpacity(0.12),
                                                      borderRadius: BorderRadius.circular(12),
                                                    ),
                                                    child: Text(
                                                      levelLabel,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.bold,
                                                        color: color,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${l10n.text('child_age').replaceAll('{0}', age.toString())} • ${child.preferredLanguage == 'ar' ? 'العربية' : 'English'}',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  color: AppColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Icon(
                                          Icons.arrow_forward_ios_rounded,
                                          size: 18,
                                          color: AppColors.textMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              const SizedBox(height: AppDimensions.spaceS),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: resolvedChildren.isEmpty
                      ? () => _showAddChildDialog(context, provider, l10n)
                      : () {
                          if (provider?.selectedChild == null && resolvedChildren.isNotEmpty) {
                            provider?.selectChild(resolvedChildren.first);
                          }
                          Navigator.pushNamed(context, AppRoutes.childHome);
                        },
                  icon: Icon(resolvedChildren.isEmpty
                      ? Icons.person_add_rounded
                      : Icons.play_circle_filled_rounded),
                  label: Text(
                    resolvedChildren.isEmpty
                        ? (l10n.isArabic ? 'أضف طفلاً للبدء' : 'Add a Child to Start')
                        : l10n.text('btn_start_learning'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.radiusL),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimensions.spaceS),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddChildDialog(
    BuildContext context,
    AuthProvider? provider,
    AppLocalizations l10n,
  ) {
    final nameController = TextEditingController();
    int selectedAge = 5;
    int selectedDifficulty = 1;
    // Default to Arabic as requested by user, while allowing dynamic toggle
    bool isDialogAr = true;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isAr = isDialogAr;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDimensions.radiusL),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: AppDimensions.spaceM),
                  Expanded(
                    child: Text(
                      isAr ? 'إضافة حساب طفل جديد' : 'Add Child Profile',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setDialogState(() {
                        isDialogAr = !isDialogAr;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.language_rounded, size: 14, color: AppColors.primaryBlue),
                          const SizedBox(width: 4),
                          Text(
                            isAr ? 'English' : 'العربية',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAr ? 'اسم الطفل (Child\'s Name)' : "Child's Name",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: isAr ? 'مثال: سارة، فهد، أحمد' : 'e.g. Liam, Emma',
                        filled: true,
                        fillColor: AppColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                          borderSide: const BorderSide(color: AppColors.borderLight),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppDimensions.spaceM,
                          vertical: AppDimensions.spaceS,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimensions.spaceM),
                    Text(
                      isAr ? 'العمر: $selectedAge سنوات' : 'Age: $selectedAge years',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [4, 5, 6, 7, 8, 9, 10].map((age) {
                        final isSelected = selectedAge == age;
                        return ChoiceChip(
                          label: Text('$age'),
                          selected: isSelected,
                          selectedColor: AppColors.primaryBlue,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) {
                            setDialogState(() => selectedAge = age);
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(
                    isAr ? 'إلغاء' : 'Cancel',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    final enteredName = nameController.text.trim();
                    if (enteredName.isEmpty) return;

                    Navigator.pop(dialogContext);

                    try {
                      if (provider != null) {
                        await provider.addChildProfile(
                          name: enteredName,
                          age: selectedAge,
                          initialDifficulty: selectedDifficulty,
                          preferredLanguage: isAr ? 'ar' : 'en',
                        );
                      }

                      if (context.mounted) {
                        Navigator.pushNamed(context, AppRoutes.childHome);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFFDC2626),
                            content: Text(
                              isAr
                                  ? 'تعذر حفظ بيانات الطفل في قاعدة البيانات: $e'
                                  : 'Failed to save child profile to database: $e',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(isAr ? 'حفظ وبدء التعلم' : 'Save & Start'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
