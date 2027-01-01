import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../app_theme.dart';
import '../connectivity/connectivity_cubit.dart';

/// Banner status koneksi yang muncul otomatis di bagian atas shell saat offline
/// atau sesaat setelah kembali online.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ConnectivityCubit, ConnectivityState>(
      builder: (context, state) {
        final showOffline = !state.isOnline;
        final showReconnected = state.isOnline && state.justReconnected;
        final isVisible = showOffline || showReconnected;

        return AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: isVisible
              ? Container(
                  width: double.infinity,
                  color: showOffline ? AppTheme.ink : AppTheme.olive,
                  padding: EdgeInsets.only(
                    top: MediaQuery.of(context).padding.top + 6,
                    bottom: 8,
                    left: 16,
                    right: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        showOffline
                            ? Icons.cloud_off_rounded
                            : Icons.cloud_done_rounded,
                        size: 14,
                        color: showOffline ? AppTheme.peach : AppTheme.mint,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          showOffline
                              ? 'Mode Offline • Perubahan disimpan lokal & otomatis sync'
                              : 'Kembali Online • Menyinkronkan perubahan...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }
}

/// Badge kecil untuk menandai memo yang dibuat/diedit saat offline
/// dan sedang menunggu sinkronisasi otomatis ke Firestore.
class PendingSyncBadge extends StatelessWidget {
  const PendingSyncBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.peach,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_upload_outlined,
            size: 11,
            color: AppTheme.caramel,
          ),
          SizedBox(width: 4),
          Text(
            'Menunggu sync',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: AppTheme.caramel,
            ),
          ),
        ],
      ),
    );
  }
}
