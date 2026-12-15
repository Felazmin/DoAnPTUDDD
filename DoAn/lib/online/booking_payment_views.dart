import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'online_api.dart';
import 'media_views.dart';
import 'booking_presentation.dart';

String paymentError(Object e) =>
    e is OnlineFailure ? e.message : 'Chưa kết nối được máy chủ. Hãy thử lại.';

class ServerBankAccountScreen extends StatefulWidget {
  const ServerBankAccountScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerBankAccountScreen> createState() => _BankState();
}

class _BankState extends State<ServerBankAccountScreen> {
  final bank = TextEditingController(),
      holder = TextEditingController(),
      account = TextEditingController();
  final form = GlobalKey<FormState>();
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  String revision = '', error = '';
  bool busy = false, loaded = false, enabled = true;
  bool get same =>
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch &&
      sync.user?.owner == true;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    bank.dispose();
    holder.dispose();
    account.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final a = await sync.api.ownerBankAccount();
      if (mounted && same) {
        setState(() {
          bank.text = a['bank'] as String;
          holder.text = a['holder'] as String;
          account.text = a['account'] as String;
          revision = a['revision'] as String;
          enabled = a['enabled'] == true;
          loaded = true;
          error = '';
        });
      }
    } catch (e) {
      if (mounted && same) setState(() => error = paymentError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!same || busy || !loaded || !form.currentState!.validate()) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Lưu tài khoản nhận chuyển khoản?'),
        content: Text(
          '${bank.text.trim()}\n${holder.text.trim()}\n${account.text.trim()}\nThông tin mới áp dụng cho lịch được tạo sau khi lưu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (!mounted || !same || yes != true) return;
    setState(() => busy = true);
    try {
      final a = await sync.api.saveOwnerBankAccount({
        'bank': bank.text.trim(),
        'holder': holder.text.trim(),
        'account': account.text.trim(),
        'enabled': enabled,
        'revision': revision,
      });
      if (mounted && same) {
        setState(() {
          revision = a['revision'] as String;
          error = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã lưu thông tin nhận chuyển khoản.')),
        );
      }
    } catch (e) {
      if (mounted && same) setState(() => error = paymentError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (c, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Tài khoản nhận thanh toán'),
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
      ),
      body: !same
          ? const Center(child: Text('Vui lòng đăng nhập tài khoản chủ sân.'))
          : Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Khách chọn chuyển khoản sẽ nhận thông tin ngân hàng này. Chủ sân cần tự kiểm tra giao dịch thực nhận trước khi xác nhận thanh toán.',
                  ),
                  if (busy) const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('server-bank-name'),
                    controller: bank,
                    enabled: loaded && !busy,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Ngân hàng',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v?.trim().length ?? 0) < 2
                        ? 'Nhập tên ngân hàng'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('server-bank-holder'),
                    controller: holder,
                    enabled: loaded && !busy,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Tên chủ tài khoản',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v?.trim().length ?? 0) < 2
                        ? 'Nhập tên chủ tài khoản'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('server-bank-account'),
                    controller: account,
                    enabled: loaded && !busy,
                    maxLength: 30,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Số tài khoản',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        RegExp(r'^[0-9]{6,30}$').hasMatch(v?.trim() ?? '')
                        ? null
                        : 'Số tài khoản gồm 6–30 chữ số',
                  ),
                  SwitchListTile(
                    title: const Text('Cho phép khách chuyển khoản'),
                    value: enabled,
                    onChanged: !loaded || busy
                        ? null
                        : (v) => setState(() => enabled = v),
                  ),
                  const Text(
                    'Ngân hàng do chủ sân cung cấp; ứng dụng chưa xác minh sở hữu hoặc tự đối soát ngân hàng. Lịch cũ giữ nguyên thông tin đã nhận khi đặt.',
                  ),
                  if (error.isNotEmpty)
                    Text(error, style: const TextStyle(color: Colors.red)),
                  if (error.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : load,
                      child: const Text('Tải lại thông tin'),
                    ),
                  FilledButton(
                    key: const Key('server-bank-save'),
                    onPressed: busy || !loaded ? null : save,
                    child: const Text('Lưu thông tin'),
                  ),
                ],
              ),
            ),
    ),
  );
}

class BookingPaymentPanel extends StatefulWidget {
  const BookingPaymentPanel({
    super.key,
    required this.session,
    required this.booking,
    this.picker,
  });
  final DemoSession session;
  final OnlineBooking booking;
  final Future<PickedMedia?> Function(bool)? picker;
  @override
  State<BookingPaymentPanel> createState() => _PaymentPanelState();
}

class _PaymentPanelState extends State<BookingPaymentPanel> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool busy = false;
  String? error, uploadId, uploadRevision;
  PickedMedia? file;
  Map<String, Object?>? reviewInput;
  bool get same =>
      actor != null && sync.user?.id == actor && sync.sessionEpoch == epoch;
  Future<void> upload() async {
    if (!same || busy) return;
    try {
      if (file == null) {
        final chosen = await (widget.picker ?? pickServerMedia)(false);
        if (!mounted || !same || chosen == null) return;
        if (chosen.bytes.isEmpty || chosen.bytes.length > 5 * 1024 * 1024) {
          throw const OnlineFailure('Chọn ảnh JPG/PNG tối đa 5 MB.');
        }
        file = chosen;
        uploadId = const Uuid().v4();
        uploadRevision = widget.booking.revision;
      }
      setState(() {
        busy = true;
        error = null;
      });
      await sync.api.bookingUploadProof(
        widget.booking.id,
        uploadId!,
        uploadRevision!,
        PickedPaymentUpload(file!.name, file!.bytes),
      );
      if (!mounted || !same) return;
      setState(() {
        file = null;
        uploadId = null;
        uploadRevision = null;
      });
      await sync.refresh();
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = paymentError(e);
          if (e is OnlineFailure && !e.uncertain) {
            file = null;
            uploadId = null;
            uploadRevision = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review(bool approve) async {
    if (!same || busy) return;
    if (reviewInput == null) {
      final decisionRevision = widget.booking.revision;
      final note = TextEditingController();
      final form = GlobalKey<FormState>();
      final text = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            approve
                ? 'Xác nhận đã nhận chuyển khoản?'
                : 'Yêu cầu gửi lại minh chứng',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    approve
                        ? 'Chỉ xác nhận sau khi kiểm tra đã nhận đủ ${bookingMoney(widget.booking.total)} trong tài khoản ngân hàng.'
                        : 'Ghi rõ lý do để khách kiểm tra và gửi lại ảnh.',
                  ),
                  TextFormField(
                    key: const Key('booking-payment-review-note'),
                    controller: note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú xử lý *',
                    ),
                    validator: (v) => (v?.trim().length ?? 0) < 5
                        ? 'Nhập ít nhất 5 ký tự'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              key: const Key('booking-payment-review-confirm'),
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(c, note.text.trim());
                }
              },
              child: Text(approve ? 'Đã nhận đủ tiền' : 'Gửi yêu cầu bổ sung'),
            ),
          ],
        ),
      );
      Future<void>.delayed(const Duration(milliseconds: 400), note.dispose);
      if (!mounted || !same || text == null) return;
      if (widget.booking.revision != decisionRevision) {
        setState(
          () => error = 'Minh chứng hoặc lịch đã thay đổi. Hãy xem lại thông tin trước khi xác nhận.',
        );
        return;
      }
      reviewInput = {
        'requestId': const Uuid().v4(),
        'revision': decisionRevision,
        'approve': approve,
        'note': text,
      };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.api.bookingReviewPayment(widget.booking.id, reviewInput!);
      if (!mounted || !same) return;
      setState(() => reviewInput = null);
      await sync.refresh();
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = paymentError(e);
          if (e is OnlineFailure && !e.uncertain) reviewInput = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking, p = b.payment;
    if (!same || !b.transfer || p == null) return const SizedBox.shrink();
    final bank = p['bankAccount'] as Map?;
    return bookingSection('Chuyển khoản & minh chứng', [
      if (bank != null) ...[
        bookingInfo(
          Icons.account_balance_outlined,
          'Ngân hàng',
          '${bank['bank']}',
        ),
        bookingInfo(Icons.person_outline, 'Chủ tài khoản', '${bank['holder']}'),
        bookingInfo(Icons.credit_card, 'Số tài khoản', '${bank['account']}'),
        SelectableText('Nội dung: ${p['reference']}'),
        TextButton.icon(
          onPressed: () =>
              Clipboard.setData(ClipboardData(text: '${p['reference']}')),
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Sao chép nội dung chuyển khoản'),
        ),
      ],
      Text(
        b.statusLabel,
        style: const TextStyle(
          color: AppColors.darkGreen,
          fontWeight: FontWeight.w700,
        ),
      ),
      if ((p['reviewNote'] as String? ?? '').isNotEmpty)
        Text('Ghi chú xử lý: ${p['reviewNote']}'),
      if (!b.paid && !b.cancelled)
        const Text(
          'Gửi ảnh không đồng nghĩa đã thanh toán. Chủ sân hoặc nhân viên có quyền sẽ kiểm tra giao dịch và xác nhận. Có thể gửi minh chứng trước khi kết thúc giờ đặt; yêu cầu hủy đang chờ xử lý sẽ tạm dừng thao tác thanh toán.',
        ),
      for (final raw in p['proofs'] as List? ?? [])
        TextButton.icon(
          onPressed: busy
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => BookingProofViewer(
                      session: widget.session,
                      id: raw['id'] as String,
                    ),
                  ),
                ),
          icon: const Icon(Icons.image_outlined),
          label: Text('Xem minh chứng: ${raw['fileName']}'),
        ),
      if (error != null)
        Text(error!, style: const TextStyle(color: Colors.red)),
      if (busy) const LinearProgressIndicator(),
      if (p['canUpload'] == true || file != null)
        FilledButton.icon(
          key: const Key('booking-upload-proof'),
          onPressed: busy ? null : upload,
          icon: const Icon(Icons.upload_file),
          label: Text(
            file != null
                ? 'Thử gửi lại cùng minh chứng'
                : b.paymentState == 'rejected'
                ? 'Gửi lại minh chứng'
                : 'Gửi minh chứng chuyển khoản',
          ),
        ),
      if (reviewInput != null)
        FilledButton(
          onPressed: busy
              ? null
              : () => review(reviewInput!['approve'] == true),
          child: const Text('Thử lại cùng quyết định'),
        )
      else if (p['canReview'] == true) ...[
        FilledButton(
          key: const Key('booking-approve-transfer'),
          onPressed: busy ? null : () => review(true),
          child: const Text('Xác nhận đã nhận chuyển khoản'),
        ),
        OutlinedButton(
          key: const Key('booking-reject-transfer'),
          onPressed: busy ? null : () => review(false),
          child: const Text('Yêu cầu bổ sung minh chứng'),
        ),
      ],
    ]);
  }
}

class BookingProofViewer extends StatefulWidget {
  const BookingProofViewer({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<BookingProofViewer> createState() => _ProofViewerState();
}

class _ProofViewerState extends State<BookingProofViewer> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  late final Future<Uint8List> image = sync.api.bookingReadProof(widget.id);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (c, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Minh chứng chuyển khoản'),
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
      ),
      body: sync.user?.id != actor || sync.sessionEpoch != epoch
          ? const Center(child: Text('Phiên tài khoản đã thay đổi.'))
          : FutureBuilder<Uint8List>(
              future: image,
              builder: (c, s) => s.hasData
                  ? InteractiveViewer(
                      child: Center(
                        child: Image.memory(
                          s.data!,
                          errorBuilder: (_, e, st) =>
                              const Text('Không đọc được ảnh.'),
                        ),
                      ),
                    )
                  : s.hasError
                  ? Center(child: Text(paymentError(s.error!)))
                  : const Center(child: CircularProgressIndicator()),
            ),
    ),
  );
}
