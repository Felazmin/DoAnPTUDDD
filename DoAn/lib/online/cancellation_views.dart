import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'online_api.dart';

class ServerCancellationForm extends StatefulWidget {
  const ServerCancellationForm({
    super.key,
    required this.session,
    required this.booking,
    required this.action,
  });
  final DemoSession session;
  final OnlineBooking booking;
  final String action;
  @override
  State<ServerCancellationForm> createState() => _CancellationFormState();
}

class _CancellationFormState extends State<ServerCancellationForm> {
  final form = GlobalKey<FormState>();
  final note = TextEditingController();
  late final actor = widget.session.bookingSync!.user?.id;
  late final quotedRefund =
      widget.booking.estimatedRefundAmount ??
      (widget.booking.paid
          ? widget.booking.cancellationPolicy.refundAmount(
              widget.booking.total,
              widget.booking.startUtc,
              DateTime.now().toUtc(),
            )
          : 0);
  String method = 'cash';
  bool consent = false, busy = false, blocked = false;
  String? error;
  Map<String, Object?>? pending;
  bool get refund => widget.action == 'refund';
  bool get request => widget.action == 'request';
  String get title => refund
      ? 'Ghi nhận hoàn tiền'
      : request
      ? 'Yêu cầu hủy lịch'
      : widget.action == 'approve'
      ? 'Duyệt hủy lịch'
      : 'Từ chối hủy lịch';
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || blocked || !form.currentState!.validate()) return;
    if (!consent) {
      setState(() => error = 'Vui lòng xác nhận thông tin trước khi gửi.');
      return;
    }
    final sync = widget.session.bookingSync!;
    if (actor == null || actor != sync.user?.id) {
      setState(() => error = 'Tài khoản đã thay đổi. Vui lòng mở lại lịch.');
      return;
    }
    pending ??= {
      'requestId': const Uuid().v4(),
      'revision': widget.booking.revision,
      if (request) 'reason': note.text.trim(),
      if (request) 'expectedRefundAmount': quotedRefund,
      if (!request && !refund) ...{
        'approve': widget.action == 'approve',
        'note': note.text.trim(),
      },
      if (refund) ...{'method': method, 'reference': note.text.trim()},
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.cancellationAction(
        widget.booking.id,
        refund
            ? 'refund'
            : request
            ? 'cancellation'
            : 'cancellation/review',
        pending!,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is OnlineFailure
              ? e.message
              : 'Chưa nhận được kết quả. Thử lại giữ nguyên mã yêu cầu.';
          blocked =
              e is OnlineFailure && [401, 403, 404, 409].contains(e.status);
          if (e is OnlineFailure && !e.uncertain && !blocked) pending = null;
          if (blocked) {
            error = '$error Quay lại cập nhật lịch trước khi tiếp tục.';
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final amount = request ? quotedRefund : b.refundAmount;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title, maxLines: 2),
          toolbarHeight: MediaQuery.textScalerOf(context).scale(18) > 27
              ? 96
              : 64,
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  b.venueName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${bookingDate(b.date)} · ${b.startHour}:00–${b.startHour + b.hours}:00',
                ),
                const SizedBox(height: 16),
                Text(b.cancellationPolicy.summary),
                Text(
                  b.paid
                      ? 'Đã thu: ${bookingMoney(b.total)}'
                      : 'Đơn chưa thu tiền; không phát sinh hoàn tiền.',
                ),
                const SizedBox(height: 12),
                Text(
                  '${request ? 'Hoàn dự kiến' : 'Số tiền hoàn'}: ${bookingMoney(amount)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),
                if (request)
                  const Text(
                    'Máy chủ chốt số tiền theo thời điểm nhận yêu cầu. Sân vẫn được giữ cho tới khi chủ sân duyệt hủy.',
                  ),
                if (!request && !refund)
                  Text('Lý do khách gửi: ${b.cancellationReason}'),
                if (widget.action == 'approve')
                  const Text(
                    'Duyệt hủy sẽ trả chỗ. Nếu có tiền cần hoàn, bạn thực hiện hoàn tiền rồi ghi nhận riêng.',
                  ),
                if (widget.action == 'reject')
                  const Text(
                    'Từ chối giữ nguyên lịch và tiền đã thu. Khách sẽ thấy lý do xử lý.',
                  ),
                if (refund) ...[
                  const Text(
                    'Chỉ ghi nhận sau khi đã trả tiền cho khách. Thao tác này không tự chuyển tiền qua ngân hàng.',
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: method,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hình thức đã hoàn',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                      DropdownMenuItem(
                        value: 'transfer',
                        child: Text('Chuyển khoản thủ công'),
                      ),
                    ],
                    onChanged: busy || pending != null
                        ? null
                        : (v) => setState(() => method = v!),
                  ),
                ],
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('api-cancellation-note'),
                  controller: note,
                  enabled: !busy && pending == null,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: refund ? 100 : 300,
                  decoration: InputDecoration(
                    labelText: refund
                        ? 'Mã giao dịch / ghi chú đã trả tiền'
                        : request
                        ? 'Lý do hủy'
                        : 'Lý do / ghi chú xử lý',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) => (v?.trim().length ?? 0) < 5
                      ? 'Nhập ít nhất 5 ký tự'
                      : null,
                ),
                CheckboxListTile(
                  key: const Key('api-cancellation-consent'),
                  value: consent,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: busy || pending != null
                      ? null
                      : (v) => setState(() => consent = v ?? false),
                  title: Text(
                    refund
                        ? 'Tôi xác nhận đã hoàn ${bookingMoney(amount)} cho khách.'
                        : request
                        ? 'Tôi đã đọc chính sách và đồng ý gửi yêu cầu hủy.'
                        : 'Tôi xác nhận quyết định xử lý yêu cầu hủy.',
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (pending != null && !blocked)
                  const Text(
                    'Thử lại dùng cùng mã yêu cầu, không ghi nhận thêm một lần hoàn tiền.',
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('api-cancellation-submit'),
                  onPressed: busy || blocked ? null : save,
                  child: Text(
                    busy
                        ? 'Đang xử lý…'
                        : pending != null
                        ? 'Thử lại cùng yêu cầu'
                        : title,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ServerCancellationPolicyForm extends StatefulWidget {
  const ServerCancellationPolicyForm({
    super.key,
    required this.session,
    required this.venue,
  });
  final DemoSession session;
  final OnlineVenue venue;
  @override
  State<ServerCancellationPolicyForm> createState() => _PolicyFormState();
}

class _PolicyFormState extends State<ServerCancellationPolicyForm> {
  final form = GlobalKey<FormState>();
  late final threshold = TextEditingController(
    text: '${widget.venue.cancellationPolicy.thresholdHours}',
  );
  late final minimum = TextEditingController(
    text: '${widget.venue.cancellationPolicy.minimumHours}',
  );
  late final early = TextEditingController(
    text: '${widget.venue.cancellationPolicy.earlyPercent}',
  );
  late final latePercent = TextEditingController(
    text: '${widget.venue.cancellationPolicy.latePercent}',
  );
  bool busy = false;
  String? error;
  @override
  void dispose() {
    for (final c in [threshold, minimum, early, latePercent]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final t = int.parse(threshold.text),
        m = int.parse(minimum.text),
        e = int.parse(early.text),
        l = int.parse(latePercent.text);
    if (m > t || l > e) {
      setState(
        () => error = 'Thời hạn tối thiểu không được vượt mốc sớm; hoàn muộn không được lớn hơn hoàn sớm.',
      );
      return;
    }
    setState(() => busy = true);
    final sync = widget.session.bookingSync!;
    try {
      await sync.manage(
        () => sync.api.saveCancellationPolicy(widget.venue.id, {
          'revision': widget.venue.revision,
          'thresholdHours': t,
          'minimumHours': m,
          'earlyPercent': e,
          'latePercent': l,
        }),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is OnlineFailure
              ? e.message
              : 'Chưa rõ kết quả. Quay lại cập nhật cơ sở trước khi lưu tiếp.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String key,
    String label,
    TextEditingController c,
    int min,
    int max,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextFormField(
      key: Key(key),
      controller: c,
      enabled: !busy,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (v) {
        final n = int.tryParse(v ?? '');
        return n == null || n < min || n > max
            ? 'Nhập số nguyên từ $min đến $max'
            : null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Chính sách hủy'),
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.venue.name),
              const Text(
                'Chỉ áp dụng cho đơn mới. Đơn đã đặt giữ chính sách được chốt khi đặt sân.',
              ),
              field(
                'api-policy-threshold',
                'Mốc hủy sớm (giờ)',
                threshold,
                1,
                168,
              ),
              field(
                'api-policy-minimum',
                'Thời hạn tối thiểu trước giờ chơi (giờ)',
                minimum,
                0,
                168,
              ),
              field('api-policy-early', 'Hoàn khi hủy sớm (%)', early, 0, 100),
              field(
                'api-policy-late',
                'Hoàn khi hủy muộn (%)',
                latePercent,
                0,
                100,
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('api-policy-save'),
                onPressed: busy ? null : save,
                child: const Text('Lưu chính sách'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
