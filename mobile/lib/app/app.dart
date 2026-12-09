import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design_system/app_theme.dart';
import '../core/networking/socket_service.dart';
import '../core/notifications/push_service.dart';
import 'router.dart';

class FounderMatchApp extends ConsumerStatefulWidget {
  const FounderMatchApp({super.key});
  @override
  ConsumerState<FounderMatchApp> createState() => _FounderMatchAppState();
}

class _FounderMatchAppState extends ConsumerState<FounderMatchApp> {
  @override
  void initState() {
    super.initState();
    // Eagerly create long-lived services.
    ref.read(socketServiceProvider);
    ref.read(pushServiceProvider).init(ref.read(routerProvider));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FounderMatch AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
