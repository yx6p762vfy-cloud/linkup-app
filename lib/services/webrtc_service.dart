// lib/services/webrtc_service.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

typedef OnRemoteStream = void Function(MediaStream stream);
typedef OnCallEnded = void Function();
typedef OnConnectionState = void Function(RTCPeerConnectionState state);

class WebRTCService {
  static final WebRTCService _instance = WebRTCService._internal();
  factory WebRTCService() => _instance;
  WebRTCService._internal();

  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  // ── État de l'appel ────────────────────────────────────────
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RealtimeChannel? _signalingChannel;
  String? _currentCallId;
  bool _isCaller = false;
  bool _isVideo = false;

  // ── Callbacks ──────────────────────────────────────────────
  OnRemoteStream? onRemoteStream;
  OnCallEnded? onCallEnded;
  OnConnectionState? onConnectionState;
  VoidCallback? onCallAnswered;

  // ── Serveurs STUN/TURN ─────────────────────────────────────
  static const _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
    ],
  };

  MediaStream? get localStream => _localStream;
  MediaStream? get remoteStream => _remoteStream;
  String? get currentCallId => _currentCallId;
  bool get isInCall => _peerConnection != null;

  // ── Initialiser le média local ─────────────────────────────
  Future<MediaStream> initLocalStream({required bool isVideo}) async {
    _isVideo = isVideo;
    final constraints = {
      'audio': true,
      'video': isVideo
          ? {
              'facingMode': 'user',
              'width': {'ideal': 1280},
              'height': {'ideal': 720},
            }
          : false,
    };
    _localStream = await navigator.mediaDevices.getUserMedia(constraints);
    return _localStream!;
  }

  // ── Créer la PeerConnection ────────────────────────────────
  Future<void> _createPeerConnection() async {
    _peerConnection = await createPeerConnection(_iceServers);

    // Ajouter les tracks locaux
    _localStream?.getTracks().forEach((track) {
      _peerConnection!.addTrack(track, _localStream!);
    });

    // Réception du stream distant
    _peerConnection!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        onRemoteStream?.call(_remoteStream!);
      }
    };

    // ICE candidates → envoyer via Supabase
    _peerConnection!.onIceCandidate = (candidate) {
      if (candidate.candidate != null && _currentCallId != null) {
        _sendSignal(
          type: 'ice_candidate',
          payload: {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        );
      }
    };

    // État de la connexion
    _peerConnection!.onConnectionState = (state) {
      onConnectionState?.call(state);
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        onCallEnded?.call();
      }
    };
  }

  // ── Initier un appel (caller) ──────────────────────────────
  Future<String> startCall({
    required String toUserId,
    required bool isVideo,
  }) async {
    _currentCallId = const Uuid().v4();
    _isCaller = true;

    await initLocalStream(isVideo: isVideo);
    await _createPeerConnection();
    _subscribeToSignals(toUserId: toUserId);

    // Créer l'offer SDP
    final offer = await _peerConnection!.createOffer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': isVideo,
    });
    await _peerConnection!.setLocalDescription(offer);

    // Envoyer l'offer via Supabase
    await _supabase.from('call_signals').insert({
      'call_id': _currentCallId,
      'from_user_id': _userId,
      'to_user_id': toUserId,
      'type': 'offer',
      'payload': {'sdp': offer.sdp, 'type': offer.type},
      'is_video': isVideo,
    });

    return _currentCallId!;
  }

  // ── Répondre à un appel (callee) ───────────────────────────
  Future<void> answerCall({
    required String callId,
    required String fromUserId,
    required Map<String, dynamic> offerPayload,
    required bool isVideo,
  }) async {
    _currentCallId = callId;
    _isCaller = false;
    _isVideo = isVideo;

    await initLocalStream(isVideo: isVideo);
    await _createPeerConnection();
    _subscribeToSignals(toUserId: fromUserId);

    // Appliquer l'offer reçu
    final offer = RTCSessionDescription(
      offerPayload['sdp'],
      offerPayload['type'],
    );
    await _peerConnection!.setRemoteDescription(offer);

    // Créer l'answer
    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);

    // Envoyer l'answer
    await _supabase.from('call_signals').insert({
      'call_id': callId,
      'from_user_id': _userId,
      'to_user_id': fromUserId,
      'type': 'answer',
      'payload': {'sdp': answer.sdp, 'type': answer.type},
      'is_video': isVideo,
    });

    // Notifier que l'appel est répondu
    onCallAnswered?.call();
  }

  // ── S'abonner aux signaux Supabase Realtime ────────────────
  void _subscribeToSignals({required String toUserId}) {
    _signalingChannel = _supabase
        .channel('call_$_currentCallId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'call_signals',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'call_id',
            value: _currentCallId!,
          ),
          callback: (payload) => _handleSignal(payload.newRecord),
        )
        .subscribe();
  }

  // ── Traiter un signal reçu ─────────────────────────────────
  Future<void> _handleSignal(Map<String, dynamic> record) async {
    final type = record['type'] as String;
    final fromId = record['from_user_id'] as String;
    final payload = record['payload'] as Map<String, dynamic>;

    // Ignorer ses propres signaux
    if (fromId == _userId) return;

    switch (type) {
      case 'answer':
        if (_peerConnection != null) {
          final answer = RTCSessionDescription(payload['sdp'], payload['type']);
          await _peerConnection!.setRemoteDescription(answer);
          onCallAnswered?.call();
        }
        break;

      case 'ice_candidate':
        if (_peerConnection != null) {
          final candidate = RTCIceCandidate(
            payload['candidate'],
            payload['sdpMid'],
            payload['sdpMLineIndex'],
          );
          await _peerConnection!.addCandidate(candidate);
        }
        break;

      case 'hangup':
      case 'reject':
        await endCall();
        onCallEnded?.call();
        break;
    }
  }

  // ── Envoyer un signal ──────────────────────────────────────
  Future<void> _sendSignal({
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    try {
      // Récupérer le destinataire depuis la table si non fourni
      final signals = await _supabase
          .from('call_signals')
          .select('from_user_id, to_user_id')
          .eq('call_id', _currentCallId!)
          .limit(1)
          .single();

      final to = _userId == signals['from_user_id']
          ? signals['to_user_id']
          : signals['from_user_id'];

      await _supabase.from('call_signals').insert({
        'call_id': _currentCallId,
        'from_user_id': _userId,
        'to_user_id': to,
        'type': type,
        'payload': payload,
        'is_video': _isVideo,
      });
    } catch (e) {
      debugPrint('WebRTC sendSignal error: $e');
    }
  }

  // ── Raccrocher ─────────────────────────────────────────────
  Future<void> endCall() async {
    if (_currentCallId != null) {
      try {
        await _sendSignal(type: 'hangup', payload: {});
      } catch (_) {}
    }
    await _cleanup();
  }

  // ── Rejeter un appel entrant ───────────────────────────────
  Future<void> rejectCall({
    required String callId,
    required String fromUserId,
  }) async {
    try {
      await _supabase.from('call_signals').insert({
        'call_id': callId,
        'from_user_id': _userId,
        'to_user_id': fromUserId,
        'type': 'reject',
        'payload': {},
      });
    } catch (_) {}
    await _cleanup();
  }

  // ── Contrôles pendant l'appel ──────────────────────────────
  void toggleMute(bool muted) {
    _localStream?.getAudioTracks().forEach((t) => t.enabled = !muted);
  }

  void toggleVideo(bool enabled) {
    _localStream?.getVideoTracks().forEach((t) => t.enabled = enabled);
  }

  Future<void> switchCamera() async {
    final tracks = _localStream?.getVideoTracks();
    if (tracks != null && tracks.isNotEmpty) {
      await Helper.switchCamera(tracks[0]);
    }
  }

  void toggleSpeaker(bool speaker) {
    Helper.setSpeakerphoneOn(speaker);
  }

  // ── Nettoyage ──────────────────────────────────────────────
  Future<void> _cleanup() async {
    _signalingChannel?.unsubscribe();
    _signalingChannel = null;

    _localStream?.getTracks().forEach((t) => t.stop());
    _localStream?.dispose();
    _localStream = null;

    _remoteStream?.dispose();
    _remoteStream = null;

    await _peerConnection?.close();
    _peerConnection = null;

    _currentCallId = null;
    _isCaller = false;
  }

  // ── Écouter les appels entrants (depuis main_screen) ───────
  static Stream<Map<String, dynamic>> incomingCallStream() {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    final ctrl = StreamController<Map<String, dynamic>>.broadcast();

    supabase
        .channel('incoming_calls_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'call_signals',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'to_user_id',
            value: userId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record['type'] == 'offer') {
              ctrl.add(record);
            }
          },
        )
        .subscribe();

    return ctrl.stream;
  }
}
