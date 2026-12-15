import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../widgets/design.dart';
import 'online_api.dart';
import 'account_views.dart';

class PickedMedia {
  const PickedMedia(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

Future<PickedMedia?> pickServerMedia(bool document) async {
  final file = await openFile(
    acceptedTypeGroups: [
      XTypeGroup(
        label: document ? 'Ảnh hoặc PDF' : 'Ảnh JPG/PNG',
        extensions: ['jpg', 'jpeg', 'png', if (document) 'pdf'],
        mimeTypes: ['image/jpeg', 'image/png', if (document) 'application/pdf'],
        uniformTypeIdentifiers: [
          'public.jpeg',
          'public.png',
          if (document) 'com.adobe.pdf',
        ],
      ),
    ],
  );
  if (file == null) {
    return null;
  }
  final pdf = file.name.toLowerCase().endsWith('.pdf');
  final limit = document && pdf ? 10 * 1024 * 1024 : 5 * 1024 * 1024;
  if (await file.length() > limit) {
    throw const OnlineFailure('Ảnh tối đa 5 MB, PDF tối đa 10 MB.');
  }
  final bytes = await file.readAsBytes();
  if (pdf) {
    await pdfrxFlutterInitialize();
    final doc = await PdfDocument.openData(
      bytes,
      sourceName: file.name,
      passwordProvider: () async => null,
    );
    try {
      if (doc.pages.isEmpty || doc.pages.length > 50) {
        throw const OnlineFailure(
          'PDF cần từ 1 đến 50 trang, không khóa mật khẩu.',
        );
      }
    } finally {
      await doc.dispose();
    }
  }
  return PickedMedia(file.name, bytes);
}

class ServerMediaImage extends StatefulWidget {
  const ServerMediaImage({
    super.key,
    required this.session,
    required this.id,
    this.width,
    this.height,
    this.fallback,
  });
  final DemoSession session;
  final String id;
  final double? width, height;
  final Widget? fallback;
  @override
  State<ServerMediaImage> createState() => _ServerMediaImageState();
}

class _ServerMediaImageState extends State<ServerMediaImage> {
  late Future<Uint8List> bytes = widget.session.bookingSync!.api.readMedia(
    widget.id,
  );
  @override
  void didUpdateWidget(ServerMediaImage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.session != widget.session) {
      bytes = widget.session.bookingSync!.api.readMedia(widget.id);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.height,
    child: FutureBuilder<Uint8List>(
      future: bytes,
      builder: (ctx, s) => s.hasData
          ? Image.memory(
              s.data!,
              fit: BoxFit.cover,
              cacheWidth:
                  ((widget.width ?? MediaQuery.sizeOf(context).width) *
                          MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(1, 1200),
              width: widget.width,
              height: widget.height,
              errorBuilder: (_, e, st) =>
                  widget.fallback ?? const Icon(Icons.broken_image_outlined),
            )
          : s.hasError
          ? widget.fallback ?? const Icon(Icons.broken_image_outlined)
          : const Center(child: CircularProgressIndicator()),
    ),
  );
}

class ServerAvatar extends StatelessWidget {
  const ServerAvatar({super.key, required this.session, this.size = 64});
  final DemoSession session;
  final double size;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (ctx, _) {
      final id = session.bookingSync?.user?.avatarFileId;
      final placeholder = ColoredBox(
        color: Colors.white,
        child: Center(
          child: Text(
            session.user?.initials ?? 'KH',
            style: TextStyle(
              color: AppColors.green,
              fontSize: size * .32,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: id == null
              ? placeholder
              : ServerMediaImage(
                  session: session,
                  id: id,
                  width: size,
                  height: size,
                  fallback: placeholder,
                ),
        ),
      );
    },
  );
}

class ServerMediaScreen extends StatefulWidget {
  const ServerMediaScreen({
    super.key,
    required this.session,
    this.venueId,
    this.picker,
  });
  final DemoSession session;
  final String? venueId;
  final Future<PickedMedia?> Function(bool document)? picker;
  @override
  State<ServerMediaScreen> createState() => _ServerMediaScreenState();
}

class _ServerMediaScreenState extends State<ServerMediaScreen> {
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  MediaCollection? data;
  bool get frozen =>
      widget.venueId != null &&
      widget.session.bookingSync!.managedVenues
              .where((v) => v.id == widget.venueId)
              .firstOrNull
              ?.reviewState ==
          'pending';
  bool busy = false, blocked = false;
  String? error, pendingId, pendingKind, pendingRevision;
  PickedMedia? pending;
  bool get same =>
      actor != null &&
      actor == widget.session.bookingSync!.user?.id &&
      epoch == widget.session.bookingSync!.sessionEpoch;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      load();
    });
  }

  Future<void> load() async {
    if (!same || busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final result = await widget.session.bookingSync!.api.mediaCollection(
        widget.venueId,
      );
      if (mounted && same) {
        setState(() {
          data = result;
          error = null;
          blocked = false;
          pending = null;
          pendingId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> upload(String kind) async {
    if (busy || !same || blocked || frozen || data == null) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    bool uploaded = false;
    try {
      if (pending == null) {
        final picked = await (widget.picker ?? pickServerMedia)(
          kind == 'document',
        );
        if (!mounted || !same || picked == null) {
          return;
        }
        pending = picked;
        pendingId = const Uuid().v4();
        pendingKind = kind;
        pendingRevision = data!.revision;
      }
      await widget.session.bookingSync!.api.uploadMedia(
        venue: widget.venueId,
        kind: pendingKind!,
        requestId: pendingId!,
        revision: pendingRevision!,
        name: pending!.name,
        bytes: pending!.bytes,
      );
      uploaded = true;
      pending = null;
      pendingId = null;
      if (!mounted || !same) {
        return;
      }
      if (widget.venueId == null) {
        await widget.session.reloadOnlineAccount();
      } else {
        await widget.session.bookingSync!.refresh();
      }
      if (mounted && same) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã tải tệp lên máy chủ.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          blocked =
              e is OnlineFailure && [401, 403, 404, 409].contains(e.status);
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            pendingId = null;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (uploaded && !blocked && mounted && same) {
      await load();
    }
  }

  Future<void> delete(OnlineMedia f) async {
    if (busy || !same || data == null) {
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tệp này?'),
        content: Text(f.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa tệp'),
          ),
        ],
      ),
    );
    if (!mounted || !same || yes != true) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.session.bookingSync!.api.deleteMedia(f, data!.revision);
      if (widget.venueId == null) {
        await widget.session.reloadOnlineAccount();
      } else {
        await widget.session.bookingSync!.refresh();
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (mounted && same) {
      final savedError = error;
      await load();
      if (mounted && savedError != null) {
        setState(() => error = savedError);
      }
    }
  }

  Future<void> cover(OnlineMedia f) async {
    if (busy || !same) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.session.bookingSync!.api.setMediaCover(
        widget.venueId!,
        f.id,
        data!.revision,
      );
      await widget.session.bookingSync!.refresh();
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (mounted && same) {
      final savedError = error;
      await load();
      if (mounted && savedError != null) {
        setState(() => error = savedError);
      }
    }
  }

  Widget tile(OnlineMedia f, {bool photo = false}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo)
            SizedBox(
              height: 160,
              child: ServerMediaImage(session: widget.session, id: f.id),
            ),
          Text(f.name),
          Text(
            '${(f.size / 1024).toStringAsFixed(0)} KB${data?.coverId == f.id ? ' · Ảnh bìa' : ''}',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                key: Key('media-view-${f.id}'),
                onPressed: busy
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ServerFileViewer(
                            session: widget.session,
                            file: f,
                          ),
                        ),
                      ),
                child: const Text('Xem tệp'),
              ),
              if (photo && widget.venueId != null && data?.coverId != f.id)
                TextButton(
                  key: Key('media-cover-${f.id}'),
                  onPressed: busy || frozen || pending != null
                      ? null
                      : () => cover(f),
                  child: const Text('Chọn làm ảnh bìa'),
                ),
              TextButton(
                key: Key('media-delete-${f.id}'),
                onPressed: busy || frozen || pending != null
                    ? null
                    : () => delete(f),
                child: const Text('Xóa'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (ctx, _) {
      if (!same) {
        return Scaffold(
          appBar: accountBar(ctx, 'Ảnh và tệp'),
          body: const Center(
            child: Text('Vui lòng đăng nhập lại để quản lý tệp.'),
          ),
        );
      }
      final avatar = widget.venueId == null;
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          appBar: accountBar(
            ctx,
            avatar ? 'Ảnh đại diện' : 'Ảnh sân & giấy tờ',
          ),
          body: RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) accountError(ctx, error!),
                Text(
                  avatar ? 'Ảnh JPG/PNG tối đa 5 MB. Ảnh mới sẽ thay ảnh cũ.' : 'Tối đa 10 ảnh sân JPG/PNG (5 MB/ảnh) và 5 giấy tờ JPG/PNG/PDF (PDF tối đa 10 MB).',
                ),
                if (frozen)
                  const Text(
                    'Hồ sơ đang chờ duyệt. Bạn có thể xem tệp; rút hồ sơ trước khi thay ảnh hoặc giấy tờ.',
                  ),
                if (data != null) ...[
                  FilledButton.icon(
                    key: const Key('media-upload-photo'),
                    onPressed: busy || blocked || frozen || pending != null
                        ? null
                        : () => upload('photo'),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(avatar ? 'Chọn ảnh đại diện' : 'Thêm ảnh sân'),
                  ),
                  if (avatar && data!.avatar != null)
                    tile(data!.avatar!, photo: true),
                  if (!avatar) ...[
                    const Text(
                      'Ảnh sân · Hiển thị công khai khi cơ sở đang mở',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    for (final f in data!.photos) tile(f, photo: true),
                    const Divider(height: 32),
                    const Text(
                      'Giấy tờ riêng tư',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const Text(
                      'Không hiển thị cho khách hàng hoặc nhân viên. Tải giấy tờ cần thiết, tránh gửi thông tin không liên quan.',
                    ),
                    OutlinedButton.icon(
                      key: const Key('media-upload-document'),
                      onPressed: busy || blocked || frozen || pending != null
                          ? null
                          : () => upload('document'),
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Thêm giấy tờ'),
                    ),
                    for (final f in data!.documents) tile(f),
                  ],
                ],
                if (pending != null && !blocked)
                  FilledButton(
                    key: const Key('media-retry-upload'),
                    onPressed: busy ? null : () => upload(pendingKind!),
                    child: const Text('Thử lại tệp đang tải'),
                  ),
                TextButton(
                  onPressed: busy ? null : load,
                  child: const Text('Tải lại danh sách'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class ServerFileViewer extends StatefulWidget {
  const ServerFileViewer({
    super.key,
    required this.session,
    required this.file,
  });
  final DemoSession session;
  final OnlineMedia file;
  @override
  State<ServerFileViewer> createState() => _ServerFileViewerState();
}

class _ServerFileViewerState extends State<ServerFileViewer> {
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  late Future<Uint8List> bytes = widget.session.bookingSync!.api.readMedia(
    widget.file.id,
  );
  @override
  Widget build(BuildContext ctx) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final allowed =
          actor != null &&
          actor == widget.session.bookingSync!.user?.id &&
          epoch == widget.session.bookingSync!.sessionEpoch;
      return Scaffold(
        appBar: accountBar(context, widget.file.name),
        body: !allowed
            ? const Center(child: Text('Phiên tài khoản đã thay đổi.'))
            : FutureBuilder<Uint8List>(
                future: bytes,
                builder: (ctx, s) {
                  if (s.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(s.error.toString()),
                          TextButton(
                            onPressed: () => setState(
                              () => bytes = widget.session.bookingSync!.api
                                  .readMedia(widget.file.id),
                            ),
                            child: const Text('Thử tải lại'),
                          ),
                        ],
                      ),
                    );
                  }
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return widget.file.pdf
                      ? PdfViewer.data(
                          s.data!,
                          sourceName:
                              'media-${widget.file.id}-${widget.file.revision}',
                          passwordProvider: () async => null,
                        )
                      : InteractiveViewer(
                          child: Center(
                            child: Image.memory(
                              s.data!,
                              errorBuilder: (_, e, st) =>
                                  const Text('Không đọc được ảnh.'),
                            ),
                          ),
                        );
                },
              ),
      );
    },
  );
}
