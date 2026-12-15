import 'package:flutter/material.dart';

import '../venues/venue_catalog.dart';
import '../widgets/design.dart';

const adminDirectoryRoles = {
  'customer': 'Khách hàng',
  'owner': 'Chủ sân',
  'employee': 'Nhân viên',
  'admin': 'Quản trị viên',
};

// This is a label in the submitted name, not authoritative test-account metadata.
bool adminNameHasTestLabel(Map<String, dynamic> row) =>
    RegExp(r'kiem thu|\bfixture\b|\bisolation\b|^\[test\]|^test[\s_-]')
        .hasMatch(venueSearchText('${row['name'] ?? ''}'));

bool adminDirectoryLocked(int kind, Map<String, dynamic> row) =>
    kind == 0 ? row['adminSuspended'] == true : row['active'] != true;

List<Map<String, dynamic>> filterAdminDirectory(
  List<Map<String, dynamic>> rows, {
  required int kind,
  required String query,
  required String state,
  required String role,
  required bool hideTestNames,
}) {
  final search = venueSearchText(query.trim());
  return rows.where((row) {
    final locked = adminDirectoryLocked(kind, row);
    return (state == 'all' || (state == 'locked' ? locked : !locked)) &&
        (role == 'all' || row['role'] == role) &&
        (!hideTestNames || !adminNameHasTestLabel(row)) &&
        venueSearchText(
          '${row['name'] ?? ''} ${row['address'] ?? ''} '
          '${row['identifier'] ?? ''} ${row['phone'] ?? ''} ${row['id'] ?? ''}',
        ).contains(search);
  }).toList();
}

class AdminDirectoryRecord extends StatelessWidget {
  const AdminDirectoryRecord({
    super.key,
    required this.row,
    required this.kind,
    required this.busy,
    required this.onStatus,
  });
  final Map<String, dynamic> row;
  final int kind;
  final bool busy;
  final VoidCallback onStatus;

  Widget field(String label, Object? raw) {
    final value = raw?.toString().trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(color: Colors.grey),
            ),
            TextSpan(text: value.isEmpty ? 'Chưa cung cấp' : value),
          ],
        ),
      ),
    );
  }

  Widget badge(String text, {bool warning = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: warning ? const Color(0xfffff3db) : const Color(0xffe6f6ed),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: warning ? const Color(0xff875610) : const Color(0xff007e43),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final venue = kind == 0;
    final locked = adminDirectoryLocked(kind, row);
    final role = adminDirectoryRoles[row['role']] ?? 'Chưa xác định vai trò';
    final name = '${row['name'] ?? ''}'.trim();
    return Card(
      key: ValueKey('admin-record-${row['id']}'),
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xffe6f6ed),
                  child: Icon(
                    venue ? Icons.sports_tennis : Icons.person_outline,
                    color: AppColors.green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        venue ? 'CƠ SỞ THỂ THAO' : role.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xff007e43),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        name.isEmpty ? 'Chưa có tên hồ sơ' : name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                badge(
                  locked
                      ? 'Đã tạm khóa'
                      : venue
                      ? 'Không bị Admin khóa'
                      : 'Đang hoạt động',
                  warning: locked,
                ),
                if (adminNameHasTestLabel(row))
                  badge('Tên có nhãn kiểm thử', warning: true),
              ],
            ),
            if (venue) ...[
              field('Địa chỉ', row['address']),
              field(
                'Hồ sơ',
                const {
                      'draft': 'Bản nháp',
                      'pending': 'Chờ duyệt',
                      'approved': 'Đã duyệt',
                      'supplement': 'Cần bổ sung',
                      'rejected': 'Từ chối',
                      'withdrawn': 'Đã rút',
                    }[row['reviewState']] ??
                    'Chưa có trạng thái',
              ),
              field(
                'Nhận đặt mới',
                locked
                    ? 'Ngừng do Admin tạm khóa'
                    : row['hasPublished'] == true && row['active'] == true
                    ? 'Đã công bố và chủ sân đang mở nhận đặt'
                    : 'Chưa mở nhận đặt',
              ),
            ] else ...[
              field('Tài khoản đăng nhập', row['identifier']),
              field('Số điện thoại', row['phone']),
            ],
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text(
                'Thông tin đối chiếu',
                style: TextStyle(fontSize: 13),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText('Mã hồ sơ: ${row['id']}'),
                ),
                if (adminNameHasTestLabel(row))
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Tên hồ sơ có chứa nhãn kiểm thử. Tên gốc được giữ để đối chiếu; nhãn này không thay thế trạng thái duyệt hay trạng thái khóa.',
                    ),
                  ),
              ],
            ),
            if (row['role'] != 'admin')
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onStatus,
                  icon: Icon(
                    locked ? Icons.lock_open : Icons.lock_outline,
                    size: 18,
                  ),
                  label: Text(
                    locked
                        ? 'Mở khóa'
                        : venue
                        ? 'Tạm khóa cơ sở'
                        : 'Tạm khóa tài khoản',
                  ),
                ),
              )
            else
              const Text(
                'Tài khoản quản trị được bảo vệ, không tạm khóa tại đây.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}
