part of 'tracking_bloc.dart';

abstract class TrackingState extends Equatable {
  const TrackingState();
  @override
  List<Object?> get props => [];
}

class TrackingInitial extends TrackingState {
  const TrackingInitial();
}

class TrackingLoading extends TrackingState {
  const TrackingLoading();
}

class TrackingLoaded extends TrackingState {
  final Map<String, dynamic> data;
  final String? notice;
  final String? actionError;
  final String? shareUrl;

  /// Increments every time a share link is produced. The share token is stored
  /// on the ride, so asking twice returns the same URL — the URL alone cannot
  /// tell the screen that a new request finished.
  final int shareRequestId;
  const TrackingLoaded(this.data,
      {this.notice, this.actionError, this.shareUrl, this.shareRequestId = 0});
  @override
  List<Object?> get props =>
      [data, notice, actionError, shareUrl, shareRequestId];
  TrackingLoaded copyWith({
    Map<String, dynamic>? data,
    String? notice,
    String? actionError,
    String? shareUrl,
    int? shareRequestId,
  }) {
    return TrackingLoaded(
      data ?? this.data,
      notice: notice == null ? this.notice : notice,
      actionError: actionError == null ? this.actionError : actionError,
      shareUrl: shareUrl == null ? this.shareUrl : shareUrl,
      shareRequestId: shareRequestId ?? this.shareRequestId,
    );
  }
}

class TrackingFailure extends TrackingState {
  final String message;
  const TrackingFailure(this.message);
  @override
  List<Object?> get props => [message];
}
