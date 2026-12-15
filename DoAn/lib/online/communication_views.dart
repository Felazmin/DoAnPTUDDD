import '../widgets/design.dart';
import '../push/push_views.dart';
import 'realtime_sync.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../chat/demo_voice.dart';
import '../chat/voice_devices.dart';
import '../screens/auth_screen.dart';
import '../screens/finance_screen.dart' show ProofPicker;
import '../screens/voice_record_dialog.dart';
import '../screens/customer_social_screen.dart';
import '../screens/customer_venue_detail_screen.dart';
import '../widgets/venue_image.dart';
import 'engagement_views.dart';
import 'shift_work_views.dart';
import 'venue_management_views.dart';
import 'synced_booking_views.dart';
import 'online_api.dart';
import 'communication_sync.dart';

final communicationRoutes = RouteObserver<ModalRoute<void>>();

String communicationDate(dynamic raw) {
  final d = DateTime.tryParse('$raw')?.toUtc().add(const Duration(hours: 7));
  if (d == null) {
    return 'Chưa rõ thời gian';
  }
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)} · ${two(d.day)}/${two(d.month)}/${d.year}';
}

String communicationRole(dynamic role) => switch (role) {
  'owner' => 'Chủ sân',
  'employee' => 'Nhân viên',
  'admin' => 'Quản trị viên',
  _ => 'Người chơi',
};

class _CommunicationLifecycle extends WidgetsBindingObserver {
  _CommunicationLifecycle(this.changed);
  final void Function(AppLifecycleState) changed;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => changed(state);
}

mixin CommunicationRoute<T extends StatefulWidget> on State<T>
    implements RouteAware {
  LiveRefreshBinding? _live;
  DemoSession get session;
  late final sync = session.bookingSync!;
  late final String? actor = sync.user?.id;
  late final int epoch = sync.sessionEpoch;
  late final lifecycle = _CommunicationLifecycle(didChangeAppLifecycleState);
  Timer? poll;
  bool busy = false;
  String? error;
  bool get allowed =>
      mounted &&
      actor != null &&
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch;
  bool get current =>
      allowed &&
      (ModalRoute.of(context)?.isCurrent ?? false) &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);
  void startRoute(Future<void> Function() refresh) {
    session.communication?.retain();
    _live = LiveRefreshBinding(
      sync.realtime,
      active: () => current,
      refresh: () => perform(refresh),
      isBusy: () => busy,
      scopes: const {'communication', 'directory'},
    );
    session.addListener(accountChanged);
    WidgetsBinding.instance.addObserver(lifecycle);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (allowed) {
        unawaited(perform(refresh));
      }
    });
    poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (current && !busy) {
        unawaited(perform(refresh));
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) communicationRoutes.subscribe(this, route);
  }

  @override
  void didPush() {}
  @override
  void didPop() {}
  @override
  void didPushNext() {}
  @override
  void didPopNext() {}

  void accountChanged() {
    if (mounted) setState(() {});
  }

  Future<void> perform(Future<void> Function() action) async {
    if (!allowed || busy) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (allowed) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget signedOut(String title) => Scaffold(
    backgroundColor: const Color(0xFFF4F8F6),
    appBar: AppBar(
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Vui lòng đăng nhập lại để xem dữ liệu riêng tư.'),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AuthScreen(session: session)),
              ),
              child: const Text('Đăng nhập'),
            ),
          ],
        ),
      ),
    ),
  );
  List<Widget> status() => [
    if (busy) const LinearProgressIndicator(),
    if (error != null)
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text(error!, style: const TextStyle(color: Colors.red)),
      ),
  ];
  @override
  void dispose() {
    _live?.dispose();
    session.communication?.release();
    communicationRoutes.unsubscribe(this);
    poll?.cancel();
    session.removeListener(accountChanged);
    WidgetsBinding.instance.removeObserver(lifecycle);
    super.dispose();
  }

  void didChangeAppLifecycleState(AppLifecycleState state) {}
}

class ServerChatListScreen extends StatefulWidget {
  const ServerChatListScreen({
    super.key,
    required this.session,
    this.legacyContact,
    this.pickImage,
    this.createVoiceRecorder,
    this.createVoicePlayer,
  });
  final DemoSession session;
  final String? legacyContact;
  final Future<Uint8List?> Function()? pickImage;
  final DemoVoiceRecorder Function()? createVoiceRecorder;
  final DemoVoicePlayer Function()? createVoicePlayer;
  @override
  State<ServerChatListScreen> createState() => _ServerChatListState();
}

class _ServerChatListState extends State<ServerChatListScreen>
    with CommunicationRoute<ServerChatListScreen> {
  @override
  DemoSession get session => widget.session;
  final search = TextEditingController();
  List<Map<String, dynamic>> rows = [];
  int page = 1, total = 0, through = 0;
  bool directory = false, unread = false, aliasChecked = false;
  String? openingPeer, openingRequest;
  Map<String, Object?>? readCommand;
  @override
  void initState() {
    super.initState();
    directory = widget.legacyContact != null;
    startRoute(load);
  }

  Future<void> load() async {
    final result = await sync.api.communication(
      'GET',
      directory
          ? 'users?page=$page&search=${Uri.encodeQueryComponent(search.text)}'
          : 'conversations?page=$page&search=${Uri.encodeQueryComponent(search.text)}&unread=$unread',
    );
    if (!allowed) {
      return;
    }
    setState(() {
      rows = communicationItems(result);
      total = result['total'] as int? ?? 0;
      through = result['throughSequence'] as int? ?? 0;
    });
    if (!directory) {
      session.communication?.updateCounts(chats: result['unread'] as int? ?? 0);
    }
    if (directory && widget.legacyContact == 'minh-phat' && !aliasChecked) {
      final alias = rows
          .where((r) => r['legacyKey'] == 'minh-phat')
          .firstOrNull;
      if (alias != null) {
        aliasChecked = true;
        await open(alias);
      } else if (page * 20 < total && search.text.isEmpty) {
        page++;
        await load();
      } else {
        aliasChecked = true;
        page = 1;
      }
    }
  }

  Future<void> open(Map<String, dynamic> row) async {
    String id;
    if (directory) {
      if (openingPeer != null && openingPeer != row['id']) {
        throw const OnlineFailure('Thử lại cuộc trò chuyện đang mở trước.');
      }
      openingPeer ??= row['id'] as String;
      openingRequest ??= communicationId();
      final conversation = await sync.api.communication(
        'POST',
        'conversations',
        {'requestId': openingRequest, 'peerId': openingPeer},
      );
      if (!allowed) {
        return;
      }
      id = conversation['id'] as String;
      openingPeer = openingRequest = null;
    } else {
      id = row['id'] as String;
    }
    if (!mounted || !current) {
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServerChatDetailScreen(
          session: session,
          conversationId: id,
          pickImage: widget.pickImage,
          createVoiceRecorder: widget.createVoiceRecorder,
          createVoicePlayer: widget.createVoicePlayer,
        ),
      ),
    );
    if (allowed) await load();
  }

  Future<void> markAll() async {
    readCommand ??= {
      'requestId': communicationId(),
      'throughSequence': through,
    };
    await sync.api.communication('POST', 'conversations/read-all', readCommand);
    if (!allowed) {
      return;
    }
    readCommand = null;
    await load();
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return signedOut('Tin nhắn');
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F6),
      appBar: AppBar(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(directory ? 'Chọn người dùng' : 'Tin nhắn'),
        actions: [
          IconButton(
            tooltip: directory ? 'Cuộc trò chuyện' : 'Tìm người dùng',
            onPressed: busy || openingPeer != null
                ? null
                : () {
                    setState(() {
                      directory = !directory;
                      page = 1;
                    });
                    unawaited(perform(load));
                  },
            icon: Icon(directory ? Icons.chat : Icons.person_add_alt),
          ),
          if (!directory)
            IconButton(
              tooltip: 'Đánh dấu tất cả đã đọc',
              onPressed: busy ? null : () => perform(markAll),
              icon: const Icon(Icons.done_all),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: search,
              maxLength: 100,
              decoration: const InputDecoration(
                hintText: 'Tìm người hoặc cuộc trò chuyện',
                counterText: '',
                prefixIcon: Icon(Icons.search, color: AppColors.green),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(24)),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) {
                page = 1;
                unawaited(perform(load));
              },
            ),
          ),
          if (!directory)
            CheckboxListTile(
              title: const Text('Chỉ tin chưa đọc'),
              value: unread,
              onChanged: busy
                  ? null
                  : (v) {
                      setState(() {
                        unread = v!;
                        page = 1;
                      });
                      unawaited(perform(load));
                    },
            ),
          ...status(),
          Expanded(
            child: ListView(
              children: [
                if (rows.isEmpty && !busy)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Chưa có cuộc trò chuyện. Tìm người để bắt đầu kết nối.',
                    ),
                  ),
                for (final r in rows)
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      leading: _ContactAvatar(
                        name:
                            '${directory ? r['name'] : (r['peer'] as Map?)?['name'] ?? 'Người dùng'}',
                      ),
                      title: Text(
                        '${directory ? r['name'] : (r['peer'] as Map?)?['name'] ?? 'Người dùng'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: (r['unread'] as int? ?? 0) > 0
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        directory
                            ? communicationRole(r['role'])
                            : _messagePreview(r['lastMessage']),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: !directory && (r['unread'] as int? ?? 0) > 0
                          ? Badge(
                              backgroundColor: AppColors.green,
                              label: Text(
                                (r['unread'] as int) > 99
                                    ? '99+'
                                    : '${r['unread']}',
                              ),
                            )
                          : const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: Color(0xFF96A69F),
                            ),
                      onTap: busy ? null : () => perform(() => open(r)),
                    ),
                  ),
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: busy || page <= 1
                    ? null
                    : () {
                        page--;
                        unawaited(perform(load));
                      },
                child: const Text('Trang trước'),
              ),
              Text('Trang $page'),
              TextButton(
                onPressed: busy || page * 20 >= total
                    ? null
                    : () {
                        page++;
                        unawaited(perform(load));
                      },
                child: const Text('Trang sau'),
              ),
              IconButton(
                tooltip: 'Tải lại',
                onPressed: busy ? null : () => perform(load),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }
}

class ServerChatDetailScreen extends StatefulWidget {
  const ServerChatDetailScreen({
    super.key,
    required this.session,
    required this.conversationId,
    this.pickImage,
    this.createVoiceRecorder,
    this.createVoicePlayer,
  });
  final DemoSession session;
  final String conversationId;
  final Future<Uint8List?> Function()? pickImage;
  final DemoVoiceRecorder Function()? createVoiceRecorder;
  final DemoVoicePlayer Function()? createVoicePlayer;
  @override
  State<ServerChatDetailScreen> createState() => _ServerChatDetailState();
}

class _ServerChatDetailState extends State<ServerChatDetailScreen>
    with CommunicationRoute<ServerChatDetailScreen> {
  @override
  DemoSession get session => widget.session;
  final timeline = ChatTimeline();
  final text = TextEditingController();
  final scroll = ScrollController();
  final files = <String, Uint8List>{};
  late final DemoVoicePlayer player =
      (widget.createVoicePlayer ?? NativeVoicePlayer.new)();
  StreamSubscription<void>? completed;
  Uint8List? attachment;
  bool voice = false, hasOlder = false, loadingNewer = false;
  ChatDraft? pending;
  String? playing;
  int audioEpoch = 0, marked = 0;
  Map<String, dynamic>? conversation;
  String get path => 'conversations/${widget.conversationId}';
  @override
  void initState() {
    super.initState();
    completed = player.completed.listen((_) {
      if (allowed) setState(() => playing = null);
    });
    scroll.addListener(_visible);
    startRoute(load);
  }

  @override
  void accountChanged() {
    if (!allowed) {
      audioEpoch++;
      files.clear();
      attachment = null;
      pending = null;
      unawaited(player.stop().catchError((_) {}));
    }
    super.accountChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      audioEpoch++;
      unawaited(player.stop().catchError((_) {}));
      if (mounted) setState(() => playing = null);
    }
  }

  @override
  void didPushNext() {
    audioEpoch++;
    unawaited(player.stop().catchError((_) {}));
    if (mounted) setState(() => playing = null);
  }

  Future<void> load({bool older = false}) async {
    final first = timeline.messages.isEmpty;
    final cursor = first
        ? ''
        : older
        ? '&before=${timeline.oldestFetched}'
        : '&after=${timeline.latestFetched}';
    final info = await sync.api.communication('GET', path);
    if (!allowed) {
      return;
    }
    final result = await sync.api.communication(
      'GET',
      '$path/messages?limit=50$cursor',
    );
    if (!allowed) {
      return;
    }
    final atBottom = !scroll.hasClients || scroll.position.extentAfter < 24;
    setState(() {
      conversation = info;
      timeline.merge(result);
      if (older || first) hasOlder = result['hasMore'] == true;
      loadingNewer = !older && !first && result['hasMore'] == true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!current) {
        return;
      }
      if (!older && atBottom && scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
      _visible();
    });
  }

  void _visible() {
    // Metadata lastSequence may be ahead of this page. Only the fetched bottom
    // displayed on this current route is eligible for a read acknowledgement.
    if (!current || !scroll.hasClients || scroll.position.extentAfter > 24) {
      return;
    }
    final through = timeline.latestFetched;
    if (through <= marked) {
      return;
    }
    marked = through;
    unawaited(
      sync.api
          .communication('POST', '$path/read', {
            'requestId': communicationId(),
            'throughSequence': through,
          })
          .then((_) {
            if (allowed) {
              unawaited(session.communication?.refresh());
            }
          })
          .catchError((Object e) {
            if (allowed) {
              marked = 0;
              setState(() => error = '$e');
            }
          }),
    );
  }

  Future<void> send() async {
    pending ??= ChatDraft(
      text: text.text.trim(),
      bytes: attachment,
      voice: voice,
    );
    final result = await pending!.send(sync.api, widget.conversationId);
    if (!allowed) {
      return;
    }
    setState(() {
      timeline.merge({
        'items': [result],
      });
      pending = null;
      attachment = null;
      text.clear();
    });
    await load();
  }

  Future<void> pick() async {
    final bytes = await (widget.pickImage ?? ProofPicker.pick)();
    if (!allowed || bytes == null) {
      return;
    }
    ChatDraft(text: '', bytes: bytes);
    setState(() {
      attachment = bytes;
      voice = false;
    });
  }

  Future<void> record() async {
    await player.stop();
    if (!mounted || !allowed) {
      return;
    }
    final bytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) => VoiceRecordDialog(
        session: session,
        actor: session.user!.identifier,
        recorder: (widget.createVoiceRecorder ?? NativeVoiceRecorder.new)(),
        player: (widget.createVoicePlayer ?? NativeVoicePlayer.new)(),
      ),
    );
    if (!allowed || bytes == null) {
      return;
    }
    setState(() {
      attachment = bytes;
      voice = true;
    });
  }

  Future<void> play(Map<String, dynamic> m) async {
    final generation = ++audioEpoch;
    await player.stop();
    if (!current) {
      return;
    }
    if (playing == m['id']) {
      setState(() => playing = null);
      return;
    }
    final id = m['attachmentId'] as String;
    final bytes = files[id] ?? await sync.api.readChatFile(id);
    if (!current || generation != audioEpoch) {
      return;
    }
    voiceDurationMillis(bytes);
    files[id] = bytes;
    await player.play(bytes);
    if (!current || generation != audioEpoch) {
      await player.stop();
      return;
    }
    setState(() => playing = m['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return signedOut('Tin nhắn');
    }
    final frozen = pending != null;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          audioEpoch++;
          unawaited(player.stop().catchError((_) {}));
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F8F6),
        appBar: AppBar(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Row(
            children: [
              _ContactAvatar(
                name:
                    '${(conversation?['peer'] as Map?)?['name'] ?? 'Người dùng'}',
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${(conversation?['peer'] as Map?)?['name'] ?? 'Cuộc trò chuyện'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Tải tin mới',
              onPressed: busy ? null : () => perform(load),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              ...status(),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (hasOlder)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(() => load(older: true)),
                        child: const Text('Tải tin cũ hơn'),
                      ),
                    for (final m in timeline.messages)
                      Align(
                        alignment: m['outgoing'] == true
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          key: ValueKey(m['id']),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .85,
                          ),
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: m['outgoing'] == true
                                ? AppColors.green
                                : Colors.white,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(20),
                              topRight: const Radius.circular(20),
                              bottomLeft: Radius.circular(
                                m['outgoing'] == true ? 20 : 5,
                              ),
                              bottomRight: Radius.circular(
                                m['outgoing'] == true ? 5 : 20,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ((m['text'] as String? ?? '').isNotEmpty)
                                Text(
                                  m['text'] as String,
                                  style: TextStyle(
                                    color: m['outgoing'] == true
                                        ? Colors.white
                                        : AppColors.ink,
                                    height: 1.4,
                                  ),
                                ),
                              if (m['kind'] == 'image')
                                _PrivateChatImage(
                                  api: sync.api,
                                  id: m['attachmentId'] as String,
                                  valid: () => allowed,
                                ),
                              if (m['kind'] == 'voice')
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    IconButton(
                                      tooltip: playing == m['id']
                                          ? 'Dừng phát'
                                          : 'Phát ghi âm',
                                      onPressed: busy
                                          ? null
                                          : () => perform(() => play(m)),
                                      icon: Icon(
                                        playing == m['id']
                                            ? Icons.stop
                                            : Icons.play_arrow,
                                      ),
                                    ),
                                    Text(
                                      voiceClock(
                                        (m['voiceMillis'] as num?)?.toInt() ??
                                            0,
                                      ),
                                    ),
                                  ],
                                ),
                              Text(
                                communicationDate(m['createdAt']),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: m['outgoing'] == true
                                      ? Colors.white70
                                      : AppColors.muted,
                                ),
                              ),
                              if (m['outgoing'] == true)
                                Text(
                                  timeline.peerReadThrough >=
                                          (m['sequence'] as num)
                                      ? 'Đã đọc'
                                      : 'Đã gửi',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.white70,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (loadingNewer)
                      TextButton(
                        onPressed: busy ? null : () => perform(load),
                        child: const Text('Tải tiếp tin mới'),
                      ),
                  ],
                ),
              ),
              if (attachment != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        voice
                            ? 'Ghi âm ${voiceClock(voiceDurationMillis(attachment!))}'
                            : 'Ảnh đã chọn',
                      ),
                      if (!frozen)
                        IconButton(
                          tooltip: 'Bỏ tệp',
                          onPressed: busy
                              ? null
                              : () => setState(() => attachment = null),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                ),
              if (frozen)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Giữ nguyên nội dung để thử lại cùng yêu cầu.'),
                ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Chọn ảnh',
                      color: AppColors.green,
                      onPressed: busy || frozen ? null : () => perform(pick),
                      icon: const Icon(Icons.image_outlined),
                    ),
                    IconButton(
                      tooltip: 'Ghi âm',
                      color: AppColors.green,
                      onPressed: busy || frozen ? null : () => perform(record),
                      icon: const Icon(Icons.mic_none_rounded),
                    ),
                    Expanded(
                      child: TextField(
                        controller: text,
                        enabled: !busy && !frozen,
                        maxLength: 2000,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Nhập tin nhắn',
                          hintMaxLines: 1,
                          counterText: '',
                          filled: true,
                          fillColor: Color(0xFFF0F5F2),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(24)),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton.filled(
                      tooltip: frozen ? 'Thử gửi lại' : 'Gửi',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: busy ? null : () => perform(send),
                      icon: Icon(frozen ? Icons.refresh : Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    audioEpoch++;
    unawaited(completed?.cancel());
    unawaited(player.dispose().catchError((_) {}));
    text.dispose();
    scroll.dispose();
    files.clear();
    super.dispose();
  }
}

class _PrivateChatImage extends StatefulWidget {
  const _PrivateChatImage({
    required this.api,
    required this.id,
    required this.valid,
  });
  final OnlineApi api;
  final String id;
  final bool Function() valid;
  @override
  State<_PrivateChatImage> createState() => _PrivateChatImageState();
}

class _PrivateChatImageState extends State<_PrivateChatImage> {
  late Future<Uint8List> file = widget.api.readChatFile(widget.id);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: file,
    builder: (context, snap) {
      if (!widget.valid()) {
        return const SizedBox.shrink();
      }
      if (snap.hasError) {
        return TextButton(
          onPressed: () =>
              setState(() => file = widget.api.readChatFile(widget.id)),
          child: const Text('Không tải được ảnh · Thử lại'),
        );
      }
      if (!snap.hasData) {
        return const SizedBox(
          height: 80,
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return Image.memory(
        snap.data!,
        height: 180,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Text('Ảnh không hợp lệ.'),
      );
    },
  );
}

Future<void> setVenueFavorite(
  BuildContext context,
  DemoSession session,
  String venueId,
) async {
  if (session.bookingSync == null) {
    session.toggleFavorite(venueId);
    return;
  }
  final state = session.communication!;
  if (!state.authenticated) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AuthScreen(session: session)),
    );
    return;
  }
  final actor = state.actor, epoch = state.epoch;
  try {
    await state.setFavorite(venueId, !session.isFavorite(appFavorite(venueId)));
  } catch (e) {
    if (context.mounted && state.valid(actor, epoch)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class ServerFavoriteVenuesScreen extends StatefulWidget {
  const ServerFavoriteVenuesScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerFavoriteVenuesScreen> createState() => _ServerFavoritesState();
}

class _ServerFavoritesState extends State<ServerFavoriteVenuesScreen>
    with CommunicationRoute<ServerFavoriteVenuesScreen> {
  @override
  DemoSession get session => widget.session;
  @override
  void initState() {
    super.initState();
    startRoute(() => session.communication!.refresh());
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return signedOut('Sân yêu thích');
    }
    final state = session.communication!;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F6),
      appBar: AppBar(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Sân yêu thích'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: busy ? null : () => perform(state.refresh),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...status(),
          if (state.error != null) Text(state.error!),
          if (state.loading) const LinearProgressIndicator(),
          if (state.favorites.isEmpty)
            const Text('Bạn chưa lưu sân yêu thích.'),
          for (final id in state.favorites)
            Builder(
              builder: (context) {
                final venue = session.currentVenues
                    .where(
                      (v) =>
                          canonicalFavorite(v.id) == id &&
                          (v.isImported ||
                              sync.venues.any((remote) => remote.id == id)),
                    )
                    .firstOrNull;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (venue != null) ...[
                          VenueImage(
                            venue: venue,
                            width: double.infinity,
                            height: 140,
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(venue?.name ?? 'Sân không còn khả dụng'),
                        if (venue != null)
                          Text('${venue.addressLabel}\n${venue.priceLabel}'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (venue != null)
                              TextButton(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CustomerVenueDetailScreen(
                                      session: session,
                                      venueId: venue.id,
                                    ),
                                  ),
                                ),
                                child: const Text('Xem chi tiết'),
                              ),
                            TextButton(
                              onPressed:
                                  state.favoriteCommands[id]?.busy == true
                                  ? null
                                  : () =>
                                        setVenueFavorite(context, session, id),
                              child: Text(
                                state.favoriteCommands.containsKey(id)
                                    ? 'Thử lại'
                                    : 'Bỏ yêu thích',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

Widget? noticeDestination(DemoSession session, Map<String, dynamic> row) {
  final id = row['referenceId'] as String?;
  final kind = row['referenceKind'];
  Widget? target;
  if (id != null && id.isNotEmpty) {
    target = switch (kind) {
      'chat' || 'conversation' => ServerChatDetailScreen(
        session: session,
        conversationId: id,
      ),
      'booking' => SyncedBookingDetail(session: session, id: id),
      'social' ||
      'socialOrder' ||
      'social-order' => ServerSocialOrderDetail(session: session, id: id),
      'socialEvent' ||
      'social-event' => ServerSocialEventDetail(session: session, id: id),
      'tournament' || 'tournamentOrder' || 'tournament-order' =>
        ServerTournamentOrderDetail(session: session, id: id),
      'tournamentEvent' || 'tournament-event' => ServerTournamentEventDetail(
        session: session,
        id: id,
      ),
      'venue' => ServerVenueDetail(session: session, id: id),
      'support' || 'ticket' => ServerSupportDetail(session: session, id: id),
      'shift' ||
      'shiftChange' ||
      'shift-change' => ServerShiftWorkScreen(session: session),
      'engagement' ||
      'post' ||
      'group' ||
      'review' => ServerNoticeEngagementReference(
        session: session,
        id: id,
        kind: '$kind',
      ),
      _ => null,
    };
  }
  return target;
}

class ServerNoticeInboxScreen extends StatefulWidget {
  const ServerNoticeInboxScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerNoticeInboxScreen> createState() => _ServerNoticesState();
}

class _ServerNoticesState extends State<ServerNoticeInboxScreen>
    with CommunicationRoute<ServerNoticeInboxScreen> {
  @override
  DemoSession get session => widget.session;
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic>? preferences;
  int page = 1, total = 0, through = 0;
  bool unread = false;
  Map<String, Object?>? command;
  String? commandPath, commandMethod;
  final deleted = <String>{};
  @override
  void initState() {
    super.initState();
    startRoute(load);
  }

  Future<void> load() async {
    final result = await sync.api.communication(
      'GET',
      'notices?page=$page&state=${unread ? 'unread' : 'all'}',
    );
    if (!allowed) {
      return;
    }
    Map<String, dynamic>? prefs;
    try {
      prefs = await sync.api.communication('GET', 'preferences');
    } catch (e) {
      if (allowed) {
        error = 'Cài đặt nhắc lịch: $e';
      }
    }
    if (!allowed) {
      return;
    }
    setState(() {
      rows = communicationItems(result)
          .where((r) => !deleted.contains(r['id']))
          .toList();
      total = result['total'] as int? ?? 0;
      through = result['throughSequence'] as int? ?? 0;
      preferences = prefs;
    });
    session.communication?.updateCounts(notices: result['unread'] as int? ?? 0);
  }

  Future<void> write(
    String method,
    String path,
    Map<String, Object?> body,
  ) async {
    command ??= {'requestId': communicationId(), ...body};
    commandPath ??= path;
    commandMethod ??= method;
    try {
      await sync.api.communication(commandMethod!, commandPath!, command);
    } on OnlineFailure catch (e) {
      if (allowed && !e.uncertain) {
        command = null;
        commandPath = commandMethod = null;
      }
      rethrow;
    }
    if (!allowed) {
      return;
    }
    if (commandPath!.endsWith('/delete')) {
      deleted.add(commandPath!.split('/')[1]);
    }
    command = null;
    commandPath = commandMethod = null;
    await load();
  }

  Future<void> remove(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa thông báo?'),
        content: const Text(
          'Thông báo đã xóa sẽ không xuất hiện lại trong lịch sử.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!allowed || confirmed != true) {
      return;
    }
    await perform(() => write('POST', 'notices/${row['id']}/delete', {}));
  }

  Future<void> open(Map<String, dynamic> row) async {
    await write('POST', 'notices/${row['id']}/read', {'read': true});
    if (!mounted || !current) {
      return;
    }
    final target = noticeDestination(session, row);
    if (!mounted) {
      return;
    }
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nội dung không còn tồn tại hoặc không thể mở bằng tài khoản này.',
          ),
        ),
      );
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => target));
    if (allowed) await load();
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return signedOut('Thông báo');
    }
    final frozen = command != null, prefs = preferences;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F6),
      appBar: AppBar(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Thông báo'),
        actions: [
          IconButton(
            tooltip: 'Đọc tất cả thông báo đã tải danh sách',
            onPressed: busy || frozen
                ? null
                : () => perform(
                    () => write('POST', 'notices/read-all', {
                      'throughSequence': through,
                    }),
                  ),
            icon: const Icon(Icons.done_all),
          ),
          IconButton(
            tooltip: 'Tải lại',
            onPressed: busy ? null : () => perform(load),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Cập nhật của bạn',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Lịch đặt, hoạt động và những thông tin bạn quan tâm.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          ...status(),
          if (frozen)
            FilledButton(
              onPressed: busy
                  ? null
                  : () => perform(
                      () => write(commandMethod!, commandPath!, command!),
                    ),
              child: const Text('Thử lại yêu cầu đang chờ'),
            ),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ExpansionTile(
              leading: const Icon(Icons.tune_rounded, color: AppColors.green),
              title: const Text('Cài đặt thông báo'),
              childrenPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              children: [
                PushSettingsCard(session: session),
                if (prefs != null) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Nhắc lịch trong ứng dụng'),
                    value: prefs['enabled'] == true,
                    onChanged: busy || frozen
                        ? null
                        : (v) => perform(
                            () => write('PUT', 'preferences', {
                              'enabled': v,
                              'minutes': prefs['minutes'],
                              'revision': prefs['revision'],
                            }),
                          ),
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: prefs['minutes'] as int?,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Nhắc trước giờ chơi',
                    ),
                    items: [
                      for (final n in [1, 15, 30, 60])
                        DropdownMenuItem(value: n, child: Text('$n phút')),
                    ],
                    onChanged: busy || frozen
                        ? null
                        : (v) => perform(
                            () => write('PUT', 'preferences', {
                              'enabled': prefs['enabled'],
                              'minutes': v,
                              'revision': prefs['revision'],
                            }),
                          ),
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final selected in [false, true])
                ChoiceChip(
                  key: Key(
                    selected
                        ? 'notification-filter-unread'
                        : 'notification-filter-all',
                  ),
                  label: Text(selected ? 'Chưa đọc' : 'Tất cả'),
                  selected: unread == selected,
                  onSelected: busy || frozen
                      ? null
                      : (_) {
                          setState(() {
                            unread = selected;
                            page = 1;
                          });
                          unawaited(perform(load));
                        },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty && !busy)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Chưa có thông báo.'),
            ),
          for (final row in rows)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              color: row['readAt'] == null
                  ? const Color(0xFFE8F7EF)
                  : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: row['readAt'] == null
                      ? const Color(0xFFB8E5CE)
                      : const Color(0xFFE5EEE9),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.notifications_active_outlined,
                      color: AppColors.green,
                      size: 22,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${row['title'] ?? 'Thông báo'}',
                      style: TextStyle(
                        fontWeight: row['readAt'] == null
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    Text('${row['body'] ?? ''}'),
                    Text(
                      communicationDate(row['createdAt']),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: busy || frozen
                              ? null
                              : () => perform(() => open(row)),
                          child: const Text('Xem chi tiết'),
                        ),
                        TextButton(
                          onPressed: busy || frozen
                              ? null
                              : () => perform(
                                  () => write(
                                    'POST',
                                    'notices/${row['id']}/read',
                                    {'read': row['readAt'] == null},
                                  ),
                                ),
                          child: Text(
                            row['readAt'] == null
                                ? 'Đánh dấu đã đọc'
                                : 'Đánh dấu chưa đọc',
                          ),
                        ),
                        TextButton(
                          onPressed: busy || frozen ? null : () => remove(row),
                          child: const Text('Xóa'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: busy || page <= 1
                    ? null
                    : () {
                        page--;
                        unawaited(perform(load));
                      },
                child: const Text('Trang trước'),
              ),
              Text('Trang $page'),
              TextButton(
                onPressed: busy || page * 20 >= total
                    ? null
                    : () {
                        page++;
                        unawaited(perform(load));
                      },
                child: const Text('Trang sau'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Engagement links re-check access through the authorized list API; missing or
/// removed references are never replaced by a local demo record.
class ServerNoticeEngagementReference extends StatefulWidget {
  const ServerNoticeEngagementReference({
    super.key,
    required this.session,
    required this.id,
    required this.kind,
  });
  final DemoSession session;
  final String id, kind;
  @override
  State<ServerNoticeEngagementReference> createState() =>
      _NoticeEngagementState();
}

class _NoticeEngagementState extends State<ServerNoticeEngagementReference>
    with CommunicationRoute<ServerNoticeEngagementReference> {
  @override
  DemoSession get session => widget.session;
  Map<String, dynamic>? item;
  @override
  void initState() {
    super.initState();
    startRoute(load);
  }

  Future<void> load() async {
    final resource = widget.kind == 'group'
        ? 'groups'
        : widget.kind == 'review'
        ? 'reviews'
        : 'posts';
    var next = 1;
    Map<String, dynamic>? found;
    do {
      final result = await sync.api.engagementList(resource, page: next);
      if (!allowed) {
        return;
      }
      found = communicationItems(result)
          .where((r) => r['id'] == widget.id)
          .firstOrNull;
      if (found != null || next * 20 >= (result['total'] as int? ?? 0)) break;
      next++;
    } while (next <= 100);
    setState(() => item = found);
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return signedOut('Chi tiết thông báo');
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F6),
      appBar: AppBar(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Nội dung liên quan'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...status(),
          if (!busy && item == null)
            const Text(
              'Nội dung không còn tồn tại hoặc bạn không có quyền xem.',
            ),
          if (item != null) ...[
            Text('${item!['title'] ?? item!['name'] ?? 'Nội dung'}'),
            Text('${item!['body'] ?? item!['text'] ?? item!['message'] ?? ''}'),
          ],
        ],
      ),
    );
  }
}

class NotificationBellWidget extends StatefulWidget {
  const NotificationBellWidget({
    super.key,
    required this.session,
    this.foregroundColor,
  });
  final DemoSession session;
  final Color? foregroundColor;
  @override
  State<NotificationBellWidget> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBellWidget> {
  DemoSession get session => widget.session;
  @override
  void initState() {
    super.initState();
    session.communication?.retain();
  }

  @override
  void didUpdateWidget(covariant NotificationBellWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != session) {
      oldWidget.session.communication?.release();
      session.communication?.retain();
    }
  }

  @override
  void dispose() {
    session.communication?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => IconButton(
      key: const Key('header-notifications'),
      color: widget.foregroundColor,
      tooltip: 'Thông báo',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ServerNoticeInboxScreen(session: session),
        ),
      ),
      icon: Badge(
        isLabelVisible: (session.communication?.unreadNotices ?? 0) > 0,
        label: Text(
          (session.communication?.unreadNotices ?? 0) > 99
              ? '99+'
              : '${session.communication?.unreadNotices ?? 0}',
        ),
        child: const Icon(Icons.notifications_outlined),
      ),
    ),
  );
}

class CommunicationShortcuts extends StatelessWidget {
  const CommunicationShortcuts({
    super.key,
    required this.session,
    this.foregroundColor = Colors.white,
  });
  final DemoSession session;
  final Color foregroundColor;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('header-messages'),
          tooltip: 'Tin nhắn',
          color: foregroundColor,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServerChatListScreen(session: session),
            ),
          ),
          icon: Badge(
            isLabelVisible: session.unreadMessages > 0,
            label: Text(
              session.unreadMessages > 99 ? '99+' : '${session.unreadMessages}',
            ),
            child: const Icon(Icons.chat_bubble_outline_rounded),
          ),
        ),
        NotificationBellWidget(
          session: session,
          foregroundColor: foregroundColor,
        ),
        const SizedBox(width: 4),
      ],
    ),
  );
}

String _messagePreview(dynamic last) {
  if (last is! Map) return 'Bắt đầu cuộc trò chuyện';
  if (last['kind'] == 'image') return 'Đã gửi một ảnh';
  if (last['kind'] == 'voice') return 'Đã gửi tin nhắn thoại';
  final content = '${last['text'] ?? ''}'.trim();
  return content.isEmpty ? 'Bắt đầu cuộc trò chuyện' : content;
}

class _ContactAvatar extends StatelessWidget {
  const _ContactAvatar({required this.name, this.radius = 24});
  final String name;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = words.isEmpty
        ? '?'
        : words.length == 1
        ? words.first.characters.first
        : '${words.first.characters.first}${words.last.characters.first}';
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFDDF3E7),
      child: Text(
        initials.toUpperCase(),
        style: TextStyle(
          fontSize: radius * .62,
          color: const Color(0xFF087F49),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
