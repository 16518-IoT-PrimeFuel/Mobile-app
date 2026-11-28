import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/role_routing.dart';
import '../../../shared/theme/fulltank_theme.dart';
import '../../auth/application/auth_providers.dart';
import 'operator_widgets.dart';

class OperatorAccountPage extends ConsumerWidget {
  const OperatorAccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).session;
    final preview = isGuestSession(session);
    return OperatorScaffold(
      title: 'Cuenta',
      tab: OperatorTab.account,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: FullTankColors.border),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: FullTankColors.primarySoft,
                  child: Icon(
                    Icons.person_outline,
                    color: FullTankColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session?.username ?? '—',
                        style: const TextStyle(
                          color: FullTankColors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        preview ? 'Operario · vista previa' : 'Operario',
                        style: const TextStyle(color: FullTankColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signOut(),
              icon: const Icon(Icons.logout),
              label: Text(
                preview ? 'Salir de la vista previa' : 'Cerrar sesión',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: FullTankColors.error,
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
