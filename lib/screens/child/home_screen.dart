import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_dimensions.dart';
import '../../core/constants/app_routes.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/utils/responsive_layout.dart';
import '../../providers/auth_provider.dart';
import '../../providers/category_provider.dart';
import '../../repositories/mock_data_repository.dart';
import '../../services/audio_service.dart';
import '../../widgets/category_card.dart';

/// Child Home Screen reimagined as a modern, wide-screen Web Application:
/// Features a sleek Top Web Navbar, Hero Banner, 4-column responsive learning grid,
/// interactive AI games showcase, progress highlights, and professional web footer.
class HomeScreen extends StatefulWidget {
  final VoidCallback onToggleLocale;

  const HomeScreen({
    super.key,
    required this.onToggleLocale,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentNavIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final categoryProvider =
          Provider.of<CategoryProvider?>(context, listen: false);
      if (categoryProvider != null && categoryProvider.categories.isEmpty) {
        categoryProvider.loadCategories();
      }
    });
  }

  String _formatGreeting(AppLocalizations l10n, String? name) {
    final cleanName = name?.trim();
    final hasValidName = cleanName != null &&
        cleanName.isNotEmpty &&
        cleanName.toLowerCase() != 'adam' &&
        cleanName != 'طفل' &&
        cleanName != 'زائر' &&
        cleanName.toLowerCase() != 'guest';

    if (hasValidName) {
      return l10n.isArabic ? 'أهلاً يا $cleanName! 👋' : 'Hello, $cleanName! 👋';
    }
    return l10n.isArabic ? 'أهلاً! 👋' : 'Hello! 👋';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final categoryProvider =
        Provider.of<CategoryProvider?>(context, listen: true);
    final categories = (categoryProvider != null &&
            categoryProvider.categories.isNotEmpty)
        ? categoryProvider.categories
        : MockDataRepository.getCategories();

    final authProvider = Provider.of<AuthProvider?>(context, listen: true);
    final activeChildName = authProvider?.selectedChild?.name;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWebWidth = constraints.maxWidth >= 768;

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: SafeArea(
            child: Column(
              children: [
                // Modern Web Navigation Bar pinned at top for Web/Desktop
                if (isWebWidth)
                  _buildWebNavBar(
                    context: context,
                    l10n: l10n,
                    childName: activeChildName,
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: ResponsiveLayout(
                      maxWidth: AppDimensions.maxWebWidth,
                      padding: EdgeInsets.symmetric(
                        horizontal: isWebWidth ? AppDimensions.spaceL : AppDimensions.spaceM,
                        vertical: isWebWidth ? AppDimensions.spaceM : AppDimensions.spaceS,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Mobile-only Header when on narrow screens
                          if (!isWebWidth) ...[
                            _buildMobileHeader(
                              context: context,
                              l10n: l10n,
                              childName: activeChildName,
                            ),
                            const SizedBox(height: AppDimensions.spaceM),
                          ],

                          // Web Hero Banner with Sunshine & Motivational Prompt
                          _buildWebHeroBanner(context, l10n),
                          const SizedBox(height: AppDimensions.spaceXL),

                          // Section: Learning Paths (4-column responsive grid on Web)
                          _buildSectionHeader(
                            title: l10n.isArabic ? 'مسارات التعلم الأساسية' : 'Core Learning Paths',
                            subtitle: l10n.isArabic
                                ? 'استكشف المفردات والحروف والأرقام مع النطق الصوتي التفاعلي'
                                : 'Explore vocabulary, letters, numbers, and colors with interactive audio',
                            icon: Icons.menu_book_rounded,
                            iconColor: AppColors.primaryBlue,
                          ),
                          const SizedBox(height: AppDimensions.spaceM),

                          // Responsive Grid (4 columns on Desktop Web, 2 on Mobile)
                          _buildCategoryGrid(
                            context: context,
                            categories: categories,
                            isArabic: l10n.isArabic,
                            maxWidth: constraints.maxWidth,
                          ),
                          const SizedBox(height: AppDimensions.spaceXXL),

                          // Section: AI Interactive Games Showcase
                          _buildSectionHeader(
                            title: l10n.isArabic ? 'الألعاب التعليمية والذكاء الاصطناعي 🎮' : 'Interactive AI Educational Games 🎮',
                            subtitle: l10n.isArabic
                                ? 'أنشطة ذكية مهدئة مصممة لتعزيز الحصيلة اللغوية والذاكرة البصرية بدون أي توتر حسي'
                                : 'Engaging, sensory-calm activities powered by AI to build vocabulary and cognitive retention',
                            icon: Icons.sports_esports_rounded,
                            iconColor: const Color(0xFF10B981),
                          ),
                          const SizedBox(height: AppDimensions.spaceM),
                          _buildGamesShowcase(context, l10n, isWebWidth),
                          const SizedBox(height: AppDimensions.spaceXXL),

                          // Section: Learning Progress & Motivation Highlights
                          _buildProgressSummaryBanner(context, l10n, isWebWidth),
                          const SizedBox(height: AppDimensions.spaceXXL),

                          // Professional Web Footer
                          _buildWebFooter(context, l10n),
                          const SizedBox(height: AppDimensions.spaceL),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Mobile Bottom Bar is only shown on small mobile screens
          bottomNavigationBar: isWebWidth ? null : _buildMobileBottomNav(l10n),
        );
      },
    );
  }

  /// Modern full-width Web Navigation Bar
  Widget _buildWebNavBar({
    required BuildContext context,
    required AppLocalizations l10n,
    required String? childName,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: AppDimensions.maxWebWidth),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.spaceL,
            vertical: 8,
          ),
          child: Row(
            children: [
              // Platform Brand Identity (Clean & Compact)
              InkWell(
                onTap: () => setState(() => _currentNavIndex = 0),
                borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.auto_stories_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.isArabic ? 'منصة نُمو الذكية' : 'ASD Learning Assistant',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),

              // Center Web Navigation Links
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildWebNavLink(
                    index: 0,
                    icon: Icons.home_outlined,
                    label: l10n.text('nav_home'),
                    onTap: () => setState(() => _currentNavIndex = 0),
                  ),
                  const SizedBox(width: 4),
                  _buildWebNavLink(
                    index: 1,
                    icon: Icons.sports_esports_rounded,
                    label: l10n.text('nav_games'),
                    onTap: () {
                      setState(() => _currentNavIndex = 1);
                      _showGameCategoryChooser(context, l10n);
                    },
                  ),
                  const SizedBox(width: 4),
                  _buildWebNavLink(
                    index: 2,
                    icon: Icons.emoji_events_rounded,
                    label: l10n.text('nav_progress'),
                    onTap: () {
                      setState(() => _currentNavIndex = 2);
                      Navigator.pushNamed(context, AppRoutes.parentDashboard);
                    },
                  ),
                  const SizedBox(width: 4),
                  _buildWebNavLink(
                    index: 3,
                    icon: Icons.person_rounded,
                    label: l10n.text('nav_profile'),
                    onTap: () {
                      setState(() => _currentNavIndex = 3);
                      Navigator.pushNamed(context, AppRoutes.parentChildSelection);
                    },
                  ),
                ],
              ),
              const Spacer(),

              // Right Actions: Child Profile Pill, Language Toggle, and Parent Portal
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Child Greeting Chip
                  InkWell(
                    onTap: () {
                      Navigator.pushNamed(context, AppRoutes.parentChildSelection);
                    },
                    borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircleAvatar(
                            radius: 12,
                            backgroundColor: Color(0xFFE0E7FF),
                            child: Icon(
                              Icons.face_rounded,
                              size: 16,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatGreeting(l10n, childName),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Language Switcher Button (with required tooltip for tests)
                  IconButton(
                    onPressed: widget.onToggleLocale,
                    icon: const Icon(
                      Icons.language_rounded,
                      color: AppColors.primaryBlue,
                      size: 22,
                    ),
                    tooltip: l10n.text('language'),
                  ),
                  const SizedBox(width: 2),

                  // Parent & Educator Portal Button
                  IconButton(
                    onPressed: () {
                      Navigator.pushNamed(context, AppRoutes.parentLogin);
                    },
                    icon: const Icon(
                      Icons.admin_panel_settings_rounded,
                      color: AppColors.primaryBlue,
                      size: 22,
                    ),
                    tooltip: l10n.text('parent_portal'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Web Navbar navigation link button
  Widget _buildWebNavLink({
    required int index,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final isSelected = _currentNavIndex == index;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFEEF2FF) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFF334155),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact header for small mobile screens
  Widget _buildMobileHeader({
    required BuildContext context,
    required AppLocalizations l10n,
    required String? childName,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spaceM,
        vertical: AppDimensions.spaceS,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXL),
        border: Border.all(color: AppColors.borderLight, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(context, AppRoutes.parentChildSelection);
            },
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primaryLight,
                border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.face_rounded,
                  size: 30,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppDimensions.spaceM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatGreeting(l10n, childName),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  l10n.text('greeting_subtitle'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.onToggleLocale,
            icon: const Icon(Icons.language_rounded, color: AppColors.primaryBlue),
            tooltip: l10n.text('language'),
          ),
          IconButton(
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.parentLogin);
            },
            icon: const Icon(Icons.admin_panel_settings_rounded, color: AppColors.primaryBlue),
            tooltip: l10n.text('parent_portal'),
          ),
        ],
      ),
    );
  }

  /// Web Hero Banner with Sunshine & Motivational Prompt
  Widget _buildWebHeroBanner(BuildContext context, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.spaceXL),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFEFF6FF),
            Color(0xFFF5F3FF),
            Color(0xFFFFFFFF),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Sensory Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                    border: Border.all(color: const Color(0xFFC7D2FE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 14, color: Color(0xFF6366F1)),
                      const SizedBox(width: 6),
                      Text(
                        l10n.isArabic
                            ? 'بيئة تفاعلية هادئة حسيّاً ومكيّفة بالذكاء الاصطناعي'
                            : 'Sensory-Calm & Adaptive AI Environment',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4338CA),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Main Daily Prompt Headline (Required by tests: home_prompt)
                Text(
                  l10n.text('home_prompt'),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.4,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),

                // Subtitle description
                Text(
                  l10n.isArabic
                      ? 'اختر مسارك التعليمي المفضل لتنمية مهارات القراءة ونطق الكلمات بالذكاء الاصطناعي مع التوجيه اللطيف.'
                      : 'Choose your favorite learning path to develop reading and speech skills through gentle AI-driven practice.',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF475569),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),

                // Action Buttons Row
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {
                        AudioService().speakText(
                          l10n.text('home_prompt'),
                          language: l10n.isArabic ? 'ar' : 'en',
                        );
                      },
                      icon: const Icon(Icons.volume_up_rounded, size: 20),
                      label: Text(l10n.text('btn_listen')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showGameCategoryChooser(context, l10n),
                      icon: const Icon(Icons.sports_esports_rounded, size: 20, color: Color(0xFF10B981)),
                      label: Text(
                        l10n.isArabic ? 'الألعاب التعليمية 🎮' : 'Educational Games 🎮',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimensions.spaceL),

          // Right Graphic: Friendly Sunshine
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF59E0B).withOpacity(0.2),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.wb_sunny_rounded,
                size: 58,
                color: Color(0xFFD97706),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Section Header with Web Styling
  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 36, right: 36),
          child: Text(
            subtitle,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
            ),
          ),
        ),
      ],
    );
  }

  /// Responsive Category Grid (4 cards in one row on Desktop Web)
  Widget _buildCategoryGrid({
    required BuildContext context,
    required List<dynamic> categories,
    required bool isArabic,
    required double maxWidth,
  }) {
    // 4 columns on Web (>=900), 2 on tablet/mobile
    final int crossAxisCount = maxWidth >= 900 ? 4 : 2;
    final double childAspectRatio = maxWidth >= 900 ? 0.95 : 1.05;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: AppDimensions.spaceM,
        mainAxisSpacing: AppDimensions.spaceM,
        childAspectRatio: childAspectRatio,
      ),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return CategoryCard(
          category: category,
          isArabic: isArabic,
          onTap: () {
            AudioService().speakText(
              category.localizedName(isArabic),
              language: isArabic ? 'ar' : 'en',
            );
            Navigator.pushNamed(
              context,
              AppRoutes.childLearning,
              arguments: category.id,
            );
          },
        );
      },
    );
  }

  /// Interactive AI Educational Games Showcase Cards directly on the Web
  Widget _buildGamesShowcase(BuildContext context, AppLocalizations l10n, bool isWeb) {
    final games = [
      _GameShowcaseData(
        title: l10n.isArabic ? 'اختبار الذكاء التكيفي 🎯' : 'Adaptive AI Quiz 🎯',
        description: l10n.isArabic
            ? 'أسئلة مولدة ذكياً تتكيف تلقائياً مع مستوى الطفل وسرعة استجابته مع تعزيز إيجابي.'
            : 'AI-generated questions tailored in real time to your child’s pace with positive feedback.',
        icon: Icons.psychology_rounded,
        color: const Color(0xFF4F46E5),
        badgeText: l10n.isArabic ? 'ذكاء اصطناعي' : 'Adaptive AI',
        onPlay: () {
          _showGameCategoryChooser(context, l10n);
        },
      ),
      _GameShowcaseData(
        title: l10n.isArabic ? 'لعبة المطابقة الذكية 🧩' : 'AI Matching Game 🧩',
        description: l10n.isArabic
            ? 'ربط الصور بالكلمات والنطق الصوتي لتعزيز الذاكرة البصرية والسمعية.'
            : 'Match pictures with phonetics and words to build cognitive visual and audio memory.',
        icon: Icons.extension_rounded,
        color: const Color(0xFF10B981),
        badgeText: l10n.isArabic ? 'ذاكرة بصرية' : 'Memory Pair',
        onPlay: () {
          _showGameCategoryChooser(context, l10n, initialMode: 1);
        },
      ),
      _GameShowcaseData(
        title: l10n.isArabic ? 'فرقعة الفقاعات الحسية 🫧' : 'Sensory Bubble Pop 🫧',
        description: l10n.isArabic
            ? 'لعبة تفاعلية مهدئة لتطوير التآزر البصري الحركي ومكافأة التعلم الممتع.'
            : 'Calming tactile activity to build fine-motor coordination and reward learning achievements.',
        icon: Icons.bubble_chart_rounded,
        color: const Color(0xFF8B5CF6),
        badgeText: l10n.isArabic ? 'مهدئ حسي' : 'Calm Sensory',
        onPlay: () {
          _showGameCategoryChooser(context, l10n, initialMode: 2);
        },
      ),
    ];

    if (isWeb) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: games
            .map(
              (g) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _buildSingleGameWebCard(g, l10n),
                ),
              ),
            )
            .toList(),
      );
    }

    return Column(
      children: games
          .map(
            (g) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSingleGameWebCard(g, l10n),
            ),
          )
          .toList(),
    );
  }

  Widget _buildSingleGameWebCard(_GameShowcaseData game, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.spaceL),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: game.color.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: game.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Icon(game.icon, color: game.color, size: 28),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: game.color.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text(
                  game.badgeText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: game.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            game.title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            game.description,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: game.onPlay,
              style: ElevatedButton.styleFrom(
                backgroundColor: game.color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 0,
              ),
              child: Text(
                l10n.isArabic ? 'ابدأ اللعب الآن 🚀' : 'Play Activity 🚀',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Learning Progress Highlights & Motivation Bar
  Widget _buildProgressSummaryBanner(BuildContext context, AppLocalizations l10n, bool isWeb) {
    return Container(
      padding: const EdgeInsets.all(AppDimensions.spaceXL),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: isWeb
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.stars_rounded, color: Color(0xFFF59E0B), size: 24),
                          const SizedBox(width: 8),
                          Text(
                            l10n.isArabic ? 'متابعة التطور والتقدم التعليمي' : 'Learning Growth & Highlights',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.isArabic
                            ? 'تابع أداء الطفل ونقاط القوة والكلمات المتقنة مع تحليلات الذكاء الاصطناعي التكيفية.'
                            : 'Monitor vocabulary mastery, session duration, and adaptive AI insights.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, AppRoutes.parentDashboard);
                  },
                  icon: const Icon(Icons.analytics_rounded, size: 18),
                  label: Text(
                    l10n.isArabic ? 'عرض لوحة التقارير 📊' : 'View Full Reports 📊',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.isArabic ? 'متابعة التطور والتقدم التعليمي' : 'Learning Growth & Highlights',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.isArabic
                      ? 'تحليلات ذكية لأداء الطفل ونقاط القوة'
                      : 'AI-driven insights on vocabulary and learning pace',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, AppRoutes.parentDashboard);
                  },
                  icon: const Icon(Icons.analytics_rounded, size: 18),
                  label: Text(
                    l10n.isArabic ? 'عرض لوحة التقارير 📊' : 'View Full Reports 📊',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Web Application Footer
  Widget _buildWebFooter(BuildContext context, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spaceL,
        vertical: AppDimensions.spaceL,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.spa_rounded, color: Color(0xFF10B981), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    l10n.isArabic
                        ? '🌿 مصمم وفق معايير الوصول والراحة الحسية لمصابي طيف التوحد (ASD)'
                        : '🌿 Sensory-friendly design compliant with autism accessibility standards',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
              ),
              Text(
                'v1.0.0 (Web Edition)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade400,
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0xFFF1F5F9)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.isArabic
                    ? '© 2026 منصة نمو الذكية لتعليم القراءة. جميع الحقوق محفوظة.'
                    : '© 2026 ASD Learning Assistant. All rights reserved.',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF94A3B8),
                ),
              ),
              InkWell(
                onTap: () {
                  Navigator.pushNamed(context, AppRoutes.parentSettings);
                },
                child: Text(
                  l10n.isArabic ? 'إعدادات الوصول والراحة الحسية ⚙️' : 'Sensory & Accessibility Settings ⚙️',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Mobile Bottom Navigation Bar (rendered exclusively on narrow mobile screens)
  Widget _buildMobileBottomNav(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.spaceL,
        vertical: AppDimensions.spaceS,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusXL),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildMobileNavItem(
            index: 0,
            icon: Icons.home_outlined,
            label: l10n.text('nav_home'),
            onTap: () => setState(() => _currentNavIndex = 0),
          ),
          _buildMobileNavItem(
            index: 1,
            icon: Icons.sports_esports_rounded,
            label: l10n.text('nav_games'),
            onTap: () {
              setState(() => _currentNavIndex = 1);
              _showGameCategoryChooser(context, l10n);
            },
          ),
          _buildMobileNavItem(
            index: 2,
            icon: Icons.emoji_events_rounded,
            label: l10n.text('nav_progress'),
            onTap: () {
              setState(() => _currentNavIndex = 2);
              Navigator.pushNamed(context, AppRoutes.parentDashboard);
            },
          ),
          _buildMobileNavItem(
            index: 3,
            icon: Icons.person_rounded,
            label: l10n.text('nav_profile'),
            onTap: () {
              setState(() => _currentNavIndex = 3);
              Navigator.pushNamed(context, AppRoutes.parentChildSelection);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMobileNavItem({
    required int index,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final isSelected = _currentNavIndex == index;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusM),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.spaceM,
            vertical: AppDimensions.spaceS,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 26,
                color: isSelected ? AppColors.primaryBlue : AppColors.textMuted,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? AppColors.primaryBlue : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGameCategoryChooser(
    BuildContext context,
    AppLocalizations l10n, {
    int initialMode = 0,
  }) {
    int selectedGameMode = initialMode; // 0: AI Quiz, 1: AI Match Game, 2: Bubble Pop

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final isArabic = l10n.isArabic;

            void launchGame(String catId) {
              Navigator.pop(ctx);
              if (selectedGameMode == 0) {
                Navigator.pushNamed(context, AppRoutes.childQuiz, arguments: {
                  'categoryId': catId,
                  'full': true,
                  'useAi': true,
                });
              } else if (selectedGameMode == 1) {
                Navigator.pushNamed(context, AppRoutes.childMatchingGame, arguments: {
                  'categoryId': catId,
                });
              } else {
                Navigator.pushNamed(context, AppRoutes.childBubbleGame, arguments: {
                  'categoryId': catId,
                });
              }
            }

            return Container(
              padding: const EdgeInsets.all(AppDimensions.spaceL),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimensions.radiusXL)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isArabic ? 'ألعاب التعلم الذكية 🎮' : 'AI Educational Games! 🎮',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spaceM),

                  // Mode Toggle
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedGameMode = 0;
                              });
                            },
                            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: selectedGameMode == 0 ? AppColors.primaryBlue : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.quiz_rounded,
                                    size: 16,
                                    color: selectedGameMode == 0 ? Colors.white : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isArabic ? 'اختبار 🎯' : 'Quiz 🎯',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: selectedGameMode == 0 ? Colors.white : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedGameMode = 1;
                              });
                            },
                            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: selectedGameMode == 1 ? const Color(0xFF10B981) : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.extension_rounded,
                                    size: 16,
                                    color: selectedGameMode == 1 ? Colors.white : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isArabic ? 'مطابقة 🧩' : 'Match 🧩',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: selectedGameMode == 1 ? Colors.white : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedGameMode = 2;
                              });
                            },
                            borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: selectedGameMode == 2 ? const Color(0xFF8B5CF6) : Colors.transparent,
                                borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.bubble_chart_rounded,
                                    size: 16,
                                    color: selectedGameMode == 2 ? Colors.white : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isArabic ? 'فقاعات 🫧' : 'Bubbles 🫧',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: selectedGameMode == 2 ? Colors.white : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.spaceL),

                  Text(
                    isArabic ? 'اختر الفئة للبدء:' : 'Choose a category to start:',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppDimensions.spaceM),

                  _buildGameOption(
                    title: isArabic
                        ? '🌟 مغامرة شاملة (اختبار كافة المهارات معا)'
                        : '🌟 Comprehensive Adventure (All Skills)',
                    icon: Icons.auto_awesome_rounded,
                    color: const Color(0xFFE11D48),
                    onTap: () => launchGame('all'),
                  ),
                  const SizedBox(height: AppDimensions.spaceM),

                  Row(
                    children: [
                      Expanded(
                        child: _buildGameOption(
                          title: l10n.text('category_animals'),
                          icon: Icons.pets_rounded,
                          color: const Color(0xFF10B981),
                          onTap: () => launchGame('animals'),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceM),
                      Expanded(
                        child: _buildGameOption(
                          title: l10n.text('category_colours'),
                          icon: Icons.palette_rounded,
                          color: const Color(0xFF3B82F6),
                          onTap: () => launchGame('colours'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spaceM),
                  Row(
                    children: [
                      Expanded(
                        child: _buildGameOption(
                          title: l10n.text('category_numbers'),
                          icon: Icons.looks_one_rounded,
                          color: const Color(0xFFF59E0B),
                          onTap: () => launchGame('numbers'),
                        ),
                      ),
                      const SizedBox(width: AppDimensions.spaceM),
                      Expanded(
                        child: _buildGameOption(
                          title: l10n.text('category_letters'),
                          icon: Icons.text_fields_rounded,
                          color: const Color(0xFF8E24AA),
                          onTap: () => launchGame('letters'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimensions.spaceL),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildGameOption({
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(AppDimensions.radiusL),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimensions.radiusL),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppDimensions.spaceL,
            horizontal: AppDimensions.spaceM,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 36, color: color),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameShowcaseData {
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final String badgeText;
  final VoidCallback onPlay;

  _GameShowcaseData({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.badgeText,
    required this.onPlay,
  });
}
