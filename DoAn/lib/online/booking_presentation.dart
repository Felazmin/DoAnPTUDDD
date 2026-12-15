import 'package:flutter/material.dart';

import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'online_api.dart';

class ServerBookingCard extends StatelessWidget {
  const ServerBookingCard({
    super.key,
    required this.booking,
    required this.onTap,
    this.manager = false,
  });
  final OnlineBooking booking;
  final VoidCallback onTap;
  final bool manager;
  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 6,
                children: [
                  Text(
                    b.sport.toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: b.cancelled
                          ? const Color(0xFFFFF1EE)
                          : const Color(0xFFE6F6EC),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      b.statusLabel,
                      style: TextStyle(
                        color: b.cancelled
                            ? const Color(0xFFA34636)
                            : AppColors.darkGreen,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                b.venueName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              if (b.venueAddress.isNotEmpty)
                Text(
                  b.venueAddress,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              const Divider(height: 22),
              bookingInfo(
                Icons.calendar_month_outlined,
                'Ngày',
                bookingDate(b.date),
              ),
              bookingInfo(
                Icons.schedule_outlined,
                'Giờ',
                '${b.startHour.toString().padLeft(2, '0')}:00 – ${(b.startHour + b.hours).toString().padLeft(2, '0')}:00',
              ),
              bookingInfo(
                Icons.sports_tennis_outlined,
                'Sân',
                b.courtName.isEmpty ? 'Sân #${b.courtId}' : b.courtName,
              ),
              if (manager)
                bookingInfo(Icons.person_outline, 'Người đặt', b.name),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      bookingMoney(b.total),
                      style: const TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Flexible(
                    child: const Text(
                      'Xem chi tiết',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.green,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.green,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget bookingInfo(IconData icon, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: AppColors.green),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 3,
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  ),
);
Widget bookingSection(String title, List<Widget> children) => Card(
  elevation: 0,
  color: Colors.white,
  margin: const EdgeInsets.only(bottom: 12),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: const BorderSide(color: AppColors.border),
  ),
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  ),
);

List<Widget> serverBookingSections(OnlineBooking b) => [
  bookingSection('Thông tin lịch đặt', [
    Text(
      b.venueName,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
    if (b.venueAddress.isNotEmpty)
      Text(
        b.venueAddress,
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
    const Divider(),
    bookingInfo(Icons.confirmation_number_outlined, 'Mã lịch', b.id),
    bookingInfo(Icons.calendar_month_outlined, 'Ngày', bookingDate(b.date)),
    bookingInfo(
      Icons.schedule_outlined,
      'Giờ',
      '${b.startHour}:00 – ${b.startHour + b.hours}:00',
    ),
    bookingInfo(
      Icons.sports_tennis_outlined,
      'Sân',
      b.courtName.isEmpty ? 'Sân #${b.courtId}' : b.courtName,
    ),
    bookingInfo(Icons.timer_outlined, 'Thời lượng', '${b.hours} giờ'),
  ]),
  bookingSection('Thông tin người đặt', [
    bookingInfo(Icons.person_outline, 'Họ và tên', b.name),
    bookingInfo(Icons.phone_outlined, 'Số điện thoại', b.phone),
  ]),
  bookingSection('Thông tin thanh toán', [
    if (b.discount > 0) ...[
      bookingInfo(
        Icons.receipt_long_outlined,
        'Tiền sân',
        bookingMoney(b.subtotal),
      ),
      bookingInfo(
        Icons.local_offer_outlined,
        'Ưu đãi ${b.voucherCode ?? ''}',
        '-${bookingMoney(b.discount)}',
      ),
    ],
    bookingInfo(
      Icons.payments_outlined,
      'Tổng thanh toán',
      bookingMoney(b.total),
    ),
    bookingInfo(
      Icons.account_balance_wallet_outlined,
      'Phương thức',
      b.transfer ? 'Chuyển khoản ngân hàng' : 'Thanh toán tại sân',
    ),
    Text(
      b.statusLabel,
      style: const TextStyle(
        color: AppColors.darkGreen,
        fontWeight: FontWeight.w700,
      ),
    ),
    const SizedBox(height: 8),
    Text(
      'Điểm danh: ${const {'pending': 'Chưa nhận sân', 'checked_in': 'Đã nhận sân', 'completed': 'Hoàn tất', 'absent': 'Vắng mặt'}[b.attendance] ?? b.attendance}',
    ),
  ]),
  bookingSection('Chính sách và yêu cầu hủy', [
    Text('Chính sách khi đặt: ${b.cancellationPolicy.summary}'),
    if (b.cancellationStatus != 'none') ...[
      const Divider(),
      Text('Lý do hủy: ${b.cancellationReason}'),
      if (b.cancellationReviewNote.isNotEmpty)
        Text('Chủ sân phản hồi: ${b.cancellationReviewNote}'),
      Text(
        '${b.cancelled ? 'Tiền hoàn' : 'Hoàn dự kiến khi duyệt'}: ${bookingMoney(b.refundAmount)}',
      ),
      if (b.refundStatus == 'completed')
        Text(
          'Đã hoàn bằng ${b.refundMethod == 'cash' ? 'tiền mặt' : 'chuyển khoản thủ công'} · ${b.refundReference}',
        ),
    ],
  ]),
];
