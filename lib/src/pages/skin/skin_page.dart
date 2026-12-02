import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tencent_chat_i18n_tool/tencent_chat_i18n_tool.dart';
import 'package:tencent_cloud_chat_demo/src/provider/theme.dart';
import 'package:tencent_cloud_chat_demo/src/widgets/keeda_components.dart';
import 'package:tencent_cloud_chat_demo/utils/app_colors.dart';
import 'package:tencent_cloud_chat_demo/utils/theme.dart';
import 'package:tencent_cloud_chat_uikit/theme/color.dart';
import 'package:tencent_cloud_chat_uikit/ui/utils/screen_utils.dart';

class SkinPage extends StatelessWidget {
  const SkinPage({Key? key}) : super(key: key);

  Widget _buildPreview(Color primary, Color lightPrimary, String themeName) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Container(
        height: 132,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [lightPrimary, primary],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 20,
              top: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    TIM_t('当前皮肤'),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onPrimaryWeak,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    themeName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 20,
              bottom: 18,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.onPrimaryFaint,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.onPrimary.withOpacity(0.35),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check,
                        size: 14, color: AppColors.onPrimary),
                    const SizedBox(width: 4),
                    Text(
                      TIM_t('使用中'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDarkModeSection(
    BuildContext context,
    DefaultThemeData themeData,
    Color primary,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              TIM_t('夜间模式'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.weakTextOf(context),
              ),
            ),
          ),
          KCard(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: DarkModeType.values.map((mode) {
                final selected = themeData.darkMode == mode;
                return Expanded(
                  child: Material(
                    color: selected ? primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => themeData.darkMode = mode,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        alignment: Alignment.center,
                        child: Text(
                          mode.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.normal,
                            color: selected
                                ? AppColors.onPrimary
                                : AppColors.weakTextOf(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeCard(
    BuildContext context,
    ThemeType type,
    ThemeType selected,
    Color primary,
  ) {
    final base = DefTheme.defaultTheme[type]!;
    final light = base.lightPrimaryColor ?? CommonColor.lightPrimaryColor;
    final dark = base.primaryColor ?? CommonColor.primaryColor;
    final isSelected = selected == type;
    final name = TIM_t(DefTheme.defaultThemeName[type] ?? '');

    return GestureDetector(
      onTap: () {
        if (!isSelected) {
          Provider.of<DefaultThemeData>(context, listen: false)
              .currentThemeType = type;
        }
      },
      child: Container(
        height: 128,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, dark],
          ),
          border: Border.all(
            color: isSelected ? primary : Colors.transparent,
            width: isSelected ? 2 : 0,
          ),
        ),
        child: Stack(
          children: [
            if (isSelected)
              const Positioned(
                top: 10,
                right: 10,
                child: Icon(Icons.check_circle,
                    size: 22, color: AppColors.onPrimary),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.28),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(15),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, bool isWide) {
    final themeData = Provider.of<DefaultThemeData>(context);
    final theme = themeData.theme;
    final primary = theme.primaryColor ?? CommonColor.primaryColor;
    final lightPrimary = theme.lightPrimaryColor ?? CommonColor.lightPrimaryColor;
    final themeName =
        TIM_t(DefTheme.defaultThemeName[themeData.currentThemeType] ?? '');

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _buildPreview(primary, lightPrimary, themeName),
        _buildDarkModeSection(context, themeData, primary),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            TIM_t('主题色'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.weakTextOf(context),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = isWide ? 180.0 : (constraints.maxWidth - 16) / 2;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: ThemeType.values
                    .map(
                      (type) => SizedBox(
                        width: width,
                        child: _buildThemeCard(
                          context,
                          type,
                          themeData.currentThemeType,
                          primary,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide =
        TUIKitScreenUtils.getFormFactor(context) == DeviceType.Desktop;

    if (isWide) return _content(context, true);

    return Scaffold(
      backgroundColor: AppColors.surfaceOf(context),
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.surfaceOf(context),
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.onSurfaceOf(context)),
        title: Text(
          TIM_t('更换皮肤'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceOf(context),
          ),
        ),
      ),
      body: _content(context, false),
    );
  }
}
