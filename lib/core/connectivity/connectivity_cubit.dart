import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ConnectivityState {
  final bool isOnline;
  final bool justReconnected;

  const ConnectivityState({
    required this.isOnline,
    this.justReconnected = false,
  });

  ConnectivityState copyWith({
    bool? isOnline,
    bool? justReconnected,
  }) {
    return ConnectivityState(
      isOnline: isOnline ?? this.isOnline,
      justReconnected: justReconnected ?? this.justReconnected,
    );
  }
}

class ConnectivityCubit extends Cubit<ConnectivityState> {
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _reconnectedTimer;

  ConnectivityCubit({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity(),
        super(const ConnectivityState(isOnline: true)) {
    _init();
  }

  static bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  /// Helper ringan untuk mengecek status jaringan dari repository tanpa BuildContext.
  static Future<bool> checkOnlineNow() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return _hasConnection(results);
    } catch (_) {
      return true;
    }
  }

  Future<void> _init() async {
    try {
      final initial = await _connectivity.checkConnectivity();
      if (!isClosed) {
        emit(ConnectivityState(isOnline: _hasConnection(initial)));
      }
    } catch (_) {}

    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      if (isClosed) return;
      final onlineNow = _hasConnection(results);
      final wasOffline = !state.isOnline;

      if (onlineNow && wasOffline) {
        _reconnectedTimer?.cancel();
        emit(const ConnectivityState(isOnline: true, justReconnected: true));
        _reconnectedTimer = Timer(const Duration(seconds: 3), () {
          if (!isClosed && state.isOnline && state.justReconnected) {
            emit(const ConnectivityState(isOnline: true, justReconnected: false));
          }
        });
      } else if (!onlineNow && state.isOnline) {
        _reconnectedTimer?.cancel();
        emit(const ConnectivityState(isOnline: false, justReconnected: false));
      }
    });
  }

  @override
  Future<void> close() {
    _reconnectedTimer?.cancel();
    _subscription?.cancel();
    return super.close();
  }
}
