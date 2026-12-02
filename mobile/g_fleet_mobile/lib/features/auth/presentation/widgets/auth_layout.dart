import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/widgets/automotive_entry.dart';

/// Scrollable form shared by the customer authentication screens.
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.title,
    required this.description,
    required this.formKey,
    required this.children,
  });

  final String title;
  final String description;
  final GlobalKey<FormState> formKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const panelText = Color(0xFFCBD5E1);
    const panelError = Color(0xFFFFB4AB);
    final panelBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppTheme.inputRadius),
      borderSide: const BorderSide(color: panelText),
    );
    final panelTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        onSurface: AppTheme.white,
        onSurfaceVariant: panelText,
        error: panelError,
      ),
      textTheme: theme.textTheme.apply(
        bodyColor: AppTheme.white,
        displayColor: AppTheme.white,
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        fillColor: const Color(0xFF25313D),
        labelStyle: const TextStyle(color: panelText),
        floatingLabelStyle: const TextStyle(color: AppTheme.white),
        prefixIconColor: panelText,
        suffixIconColor: panelText,
        border: panelBorder,
        enabledBorder: panelBorder,
        focusedBorder: panelBorder.copyWith(
          borderSide: const BorderSide(color: AppTheme.white, width: 2),
        ),
        errorBorder: panelBorder.copyWith(
          borderSide: const BorderSide(color: panelError),
        ),
        focusedErrorBorder: panelBorder.copyWith(
          borderSide: const BorderSide(color: panelError, width: 2),
        ),
        helperStyle: const TextStyle(color: panelText),
        errorStyle: const TextStyle(color: panelError),
      ),
      textButtonTheme: TextButtonThemeData(
        style: theme.textButtonTheme.style?.copyWith(
          foregroundColor: const WidgetStatePropertyAll(AppTheme.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: theme.outlinedButtonTheme.style?.copyWith(
          foregroundColor: const WidgetStatePropertyAll(AppTheme.white),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFCBD5E1)),
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: AutomotiveEntry(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppTheme.pagePadding),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppTheme.formMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AutomotiveBrand(),
                    const SizedBox(height: AppTheme.sectionSpacing),
                    Container(
                      padding: const EdgeInsets.all(AppTheme.pagePadding),
                      decoration: BoxDecoration(
                        color: AppTheme.navy,
                        borderRadius: BorderRadius.circular(
                          AppTheme.cardRadius,
                        ),
                        border: Border.all(color: const Color(0xFF344252)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: AppTheme.white,
                            ),
                          ),
                          const SizedBox(height: AppTheme.smallSpacing),
                          Text(
                            description,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: const Color(0xFFCBD5E1),
                            ),
                          ),
                          const SizedBox(height: AppTheme.sectionSpacing),
                          Theme(
                            data: panelTheme,
                            child: Form(
                              key: formKey,
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: AppTheme.fieldSpacing,
                                children: children,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Informational only: no account, session, or recovery request is created.
void showBackendNotice(BuildContext context, {bool recovery = false}) {
  FocusScope.of(context).unfocus();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          recovery
              ? 'Password recovery is not connected yet. No reset email has been sent.'
              : 'Authentication will be available after backend integration.',
        ),
      ),
    );
}
